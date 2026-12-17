import Foundation
import DigUpKit
import COpenVINO

public enum OpenVINOModels {
    public static func locate() throws -> URL {
        let folder = ProcessInfo.processInfo.environment["DIGUP_MODELS"].map { URL(fileURLWithPath: $0) }
            ?? ModelFiles.installed
        guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("bpe.bin").path) else {
            throw WorkerError.notFound("Missing Gemma tokenizer in \(folder.path)")
        }
        return folder
    }
    public static var complete: Bool {
        guard let folder = try? locate() else { return false }
        return ModelFiles.missing(in: folder).isEmpty
    }
}

public final class OpenVINOEmbedder: Embedder {
    public static let buildTag = "2026.4.1"
    public static let vectorVersion = 2
    public static let modelInfo = WorkerInfo(model: "google/embeddinggemma-2", revision: ModelFiles.revision,
        runtime: "OpenVINO-v2", dtype: "int8-cw+vision70+audio250", dim: 768, textOnly: false, loadSeconds: nil)
    public let info: WorkerInfo
    private let models: URL
    private let cache: String
    private let cpu: Bool
    private var handle: UnsafeMutableRawPointer?
    private var error = [CChar](repeating: 0, count: 2048)
    private func failure() -> WorkerError {
        error.withUnsafeBufferPointer { WorkerError.failed(String(cString: $0.baseAddress!)) }
    }
    public init(models: URL, textOnly: Bool, log: URL? = nil) throws {
        let start = Date()
        let env = ProcessInfo.processInfo.environment
        self.models = models
        cache = env["DIGUP_CACHE"] ?? AppPaths.applicationSupport.appendingPathComponent("cache").path
        cpu = env["DIGUP_DEVICE"] == "cpu"
        handle = du_open(models.path, cache, cpu ? 1 : 0, &error)
        let spec = Self.modelInfo
        info = WorkerInfo(model: spec.model, revision: spec.revision, runtime: spec.runtime,
                          dtype: spec.dtype, dim: spec.dim, textOnly: textOnly, loadSeconds: Date().timeIntervalSince(start))
        guard handle != nil else { throw failure() }
    }
    public func close() {
        if let handle { du_close(handle) }
        handle = nil
    }
    deinit { close() }

    // A reset invalidates every request owned by this Core. Recreate them
    // once on the same device and replay only the interrupted operation.
    private func withDevice(_ operation: (UnsafeMutableRawPointer) -> Int32) throws {
        guard let current = handle else { throw WorkerError.died("OpenVINO closed") }
        if operation(current) == 1 { return }
        let reason = failure()
        guard !cpu, reason.description.contains("DEVICE_LOST") else { throw reason }
        close()
        Thread.sleep(forTimeInterval: 1)
        handle = du_open(models.path, cache, 0, &error)
        guard let fresh = handle, operation(fresh) == 1 else { throw failure() }
    }

    private func run(_ value: String, kind: Int32) throws -> [Float] {
        var row = [Float](repeating: 0, count: 768)
        try withDevice { du_embed($0, kind, value, &row, &error) }
        return row
    }
    public func embedTexts(_ texts: [String]) throws -> [[Float]] {
        var rows = [[Float]]()
        for i in stride(from: 0, to: texts.count, by: 2) {
            if i+1 == texts.count {
                rows.append(try run(texts[i], kind: 0))
            } else {
                var pair = [Float](repeating: 0, count: 1536)
                try withDevice { du_pair($0, texts[i], texts[i+1], &pair, &error) }
                rows.append(Array(pair.prefix(768)))
                rows.append(Array(pair.suffix(768)))
            }
        }
        return rows
    }
    private func media(_ paths: [String], kind: Int32) throws -> [Embedding] {
        guard !info.textOnly || paths.isEmpty else { throw WorkerError.failed("Text-only worker") }
        return try paths.map { path in
            do { return Embedding(vector: try run(path, kind: kind), error: nil) }
            catch {
                if String(describing: error).contains("Invalid media") {
                    return Embedding(vector: nil, error: String(describing: error))
                }
                throw error
            }
        }
    }
    public func embedImages(_ paths: [String], budget: Int) throws -> [Embedding] { try media(paths, kind: 1) }
    public func embedAudio(_ paths: [String]) throws -> [Embedding] { try media(paths, kind: 2) }
}
