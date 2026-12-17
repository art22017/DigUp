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
    private var mode: Int32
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
        mode = env["DIGUP_DEVICE"] == "bulk" ? 2 : env["DIGUP_DEVICE"] == "cpu" ? 1 : 0
        handle = du_open(models.path, cache, mode, &error)
        let device = ["NPU", "CPU", "GPU (text, vision) + CPU (audio)"][Int(mode)]
        try? FileHandle.standardError.write(contentsOf: Data("OpenVINO: \(device)\n".utf8))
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

    public static func transient(_ error: Error) -> Bool {
        let message = String(describing: error)
        return ["DEVICE_LOST", "ZE_RESULT_ERROR_OUT_OF_HOST_MEMORY", "ZE_RESULT_ERROR_OUT_OF_DEVICE_MEMORY",
                "ZE_RESULT_ERROR_NOT_AVAILABLE", "ZE_RESULT_ERROR_DEVICE_REQUIRES_RESET"].contains { message.contains($0) }
    }

    // A reset invalidates every request owned by this Core. Recreate them
    // once on the same device and replay only the interrupted operation.
    private func withDevice(_ operation: (UnsafeMutableRawPointer) -> Int32) throws {
        guard let current = handle else { throw WorkerError.died("OpenVINO closed") }
        if operation(current) == 1 { return }
        let reason = failure()
        if mode == 2 && !reason.description.contains("Invalid media") {
            let note = "OpenVINO bulk: retrying on CPU: " + reason.description + "\n"
            try? FileHandle.standardError.write(contentsOf: Data(note.utf8))
            close()
            mode = 1
            handle = du_open(models.path, cache, mode, &error)
            guard let cpu = handle, operation(cpu) == 1 else { throw failure() }
            return
        }
        guard mode == 0, Self.transient(reason) else { throw reason }
        let note = "OpenVINO NPU retry at " + String(describing: Date()) + ": " + reason.description + "\n"
        try? FileHandle.standardError.write(contentsOf: Data(note.utf8))
        close()
        Thread.sleep(forTimeInterval: 3)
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
    public func embedImages(_ paths: [String], budget: Int) throws -> [Embedding] {
        guard mode == 2, !info.textOnly else { return try media(paths, kind: 1) }
        var rows = [Embedding]()
        for i in stride(from: 0, to: paths.count, by: 2) {
            if i + 1 == paths.count {
                rows += try media([paths[i]], kind: 1)
                break
            }
            var pair = [Float](repeating: 0, count: 1536)
            do {
                try withDevice { du_images($0, paths[i], paths[i+1], &pair, &error) }
                rows.append(Embedding(vector: Array(pair.prefix(768)), error: nil))
                rows.append(Embedding(vector: Array(pair.suffix(768)), error: nil))
            } catch where String(describing: error).contains("Invalid media") {
                rows += try media([paths[i], paths[i+1]], kind: 1)
            }
        }
        return rows
    }
    public func embedAudio(_ paths: [String]) throws -> [Embedding] { try media(paths, kind: 2) }
}
