import Foundation

public enum ModelFiles {
    public static let revision = "1e53edbfc9581825c13a0e057e098418dbab5196"
    public struct File: Sendable, Equatable {
        public let name: String
        public let bytes: Int64
        public let sha256: String
        public let url: URL
    }
    public static let all = [
        File(name: "model.onnx_data", bytes: 273296384, sha256: "5fa7999279f92b8e97dd74dee5478b58b58c2c28bfdcfd343c7e4e4cb4103dd7",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/onnx/model.onnx_data")!),
        File(name: "model_audio_250.onnx", bytes: 713476, sha256: "fe1196496d5e8db24d2621a2fdd090856a19984398e2d032ec46a38e2c6effb6",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/onnx/model_audio_250.onnx")!),
        File(name: "model_image_70.onnx", bytes: 713473, sha256: "ace0ab08bc0a520a470999f1a2afee21e04e4661133d74554337f97737d6d1af",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/onnx/model_image_70.onnx")!),
        File(name: "model_text_d256.onnx", bytes: 713467, sha256: "65e91c59827cfa791f090dab4b9091ff5a37e5393adb1fd77d6289ef89985049",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/onnx/model_text_d256.onnx")!),
        File(name: "model_text_q32.onnx", bytes: 713465, sha256: "8ecbd32473fce1d7805ab4ef8ab9be69d12b3b95639231001cd30054096245bc",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/onnx/model_text_q32.onnx")!),
        File(name: "tokenizer.json", bytes: 32170510, sha256: "4d777ef5bdc1aa36227abdfb77c3e49e7b9c892d16e1b6bda41c393504828be4",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-text-int8-cw-onnx/resolve/1e53edbfc9581825c13a0e057e098418dbab5196/tokenizer.json")!),
        File(name: "vision_encoder.onnx_data", bytes: 671026176, sha256: "ca8d28c99feb8129618f141978a27adae25090e0dadb68a30c235e191c01e37e",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-vision-static-onnx/resolve/16414206c27ee4bc435a7c03467155063fee1d9f/onnx/vision_encoder.onnx_data")!),
        File(name: "vision_encoder_static_70.onnx", bytes: 121269, sha256: "6e346989829cb7623878d90f84820be5ec974be391ddf15a0de5782cc925e397",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-vision-static-onnx/resolve/16414206c27ee4bc435a7c03467155063fee1d9f/onnx/vision_encoder_static_70.onnx")!),
        File(name: "audio_encoder_static_10s_int8.onnx", bytes: 240579, sha256: "859067ce6112f3c56240cfb7e6d2db6031954ae5f342a3d1869ea5a06bed1e03",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-audio-static-onnx/resolve/c6d60dee133087e72c58a9ac802ad7ef430e30cf/onnx/audio_encoder_static_10s_int8.onnx")!),
        File(name: "audio_encoder_static_10s_int8.onnx_data", bytes: 295154176, sha256: "b70b84ac5b467e84e265cc44e0a117d623cdd7f6310e141aa580d03dcccd492e",
             url: URL(string: "https://huggingface.co/arankays/embeddinggemma-2-audio-static-onnx/resolve/c6d60dee133087e72c58a9ac802ad7ef430e30cf/onnx/audio_encoder_static_10s_int8.onnx_data")!),
    ]
    public static let totalBytes = all.reduce(0) { $0 + $1.bytes }
    public static let installed = Bundle.main.bundleURL.appendingPathComponent("models")
    public static func cachedCopy(of file: File) -> URL? {
        let path = installed.appendingPathComponent(file.name)
        return FileManager.default.fileExists(atPath: path.path) ? path : nil
    }

    /// The files that aren't in `folder` yet. Only verified files get their final name, so being there is enough.
    public static func missing(in folder: URL) -> [File] {
        all.filter { !FileManager.default.fileExists(atPath: folder.appendingPathComponent($0.name).path) }
    }

    /// The SHA-256 of a file as lowercase hex, read in 8 MB pieces (a 555 MB file takes about half a second).
    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let done = try autoreleasepool { () -> Bool in
                guard let data = try handle.read(upToCount: 8 << 20), !data.isEmpty else { return true }
                hasher.update(data: data)
                return false
            }
            if done { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
