import Foundation
import Testing
@testable import DigUpKit

/// Pictures in the formats stb doesn't read, and a JPEG (Pictures/, from scripts/testbed/make_test_pictures.swift): a
/// 400×240 pattern of four colored quadrants (red, green above blue, yellow) with a DateTimeOriginal, stored turned
/// (orientation 6) except the AVIF. ImageIO reads them on macOS, stb or ffmpeg elsewhere: each must hand the model the
/// picture as it's shown, and the date.
@Suite struct ImageTests {
    static let pictures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Pictures")
    let folder: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DigUpTests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    @Test(arguments: ["pattern-o6.jpg", "pattern-o6.heic", "pattern-o6.webp", "pattern-o6.tiff", "pattern.avif"])
    func preparedAsShown(_ name: String) throws {
        let prepared = try ImageExtractor.prepare(Self.pictures.appendingPathComponent(name), maxPixel: 1024,
                                                  minSide: 256, to: folder, png: true)
        #expect(Set([prepared.width, prepared.height]) == [400, 240])
        #expect(prepared.taken == "2024:05:17 10:30:00")
        let shown = try Self.decode(prepared.path)
        if name.contains("-o6") {   // turned 90° clockwise: blue and red on top, yellow and green below
            #expect(shown.width == 240 && shown.height == 400)
            #expect(shown.quadrants == ["B", "R", "Y", "G"])
        } else {
            #expect(shown.width == 400 && shown.height == 240)
            #expect(shown.quadrants == ["R", "G", "B", "Y"])
        }
    }

    @Test(arguments: ["pattern-o6.jpg", "pattern-o6.heic", "pattern-o6.webp"])
    func smallPicturesAreSkipped(_ name: String) {
        #expect(throws: ExtractError.self) {
            try ImageExtractor.prepare(Self.pictures.appendingPathComponent(name), maxPixel: 1024, minSide: 401,
                                       to: folder, png: true)
        }
    }

    @Test func malformedHeifExtentsAreIgnored() throws {
        func bigEndian(_ value: UInt64, width: Int) -> [UInt8] {
            (0..<width).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
        }
        func box(_ type: String, _ body: [UInt8]) -> [UInt8] {
            bigEndian(UInt64(body.count + 8), width: 4) + Array(type.utf8) + body
        }
        let infe = box("infe", [2, 0, 0, 0] + bigEndian(1, width: 2) + [0, 0] + Array("Exif".utf8) + [0])
        let iinf = box("iinf", [0, 0, 0, 0] + bigEndian(1, width: 2) + infe)
        let ftyp = box("ftyp", Array("heic".utf8) + [0, 0, 0, 0])

        let extents: [(UInt64, UInt64, UInt64)] = [(UInt64(Int.max), 1, 4), (12, 0, UInt64(Int.max))]
        for (base, offset, length) in extents {
            let iloc = box("iloc", [0, 0, 0, 0, 0x88, 0x80] + bigEndian(1, width: 2)
                + bigEndian(1, width: 2) + [0, 0] + bigEndian(base, width: 8)
                + bigEndian(1, width: 2) + bigEndian(offset, width: 8) + bigEndian(length, width: 8))
            let file = folder.appendingPathComponent("bad-extent-\(base).heic")
            try Data(ftyp + box("meta", [0, 0, 0, 0] + iinf + iloc)).write(to: file)
            #expect(EXIF.read(file)?.orientation == nil)
        }
    }


    /// A picture's size and the color in the middle of each quadrant (top left, top right, bottom left, bottom right),
    /// as R, G, B or Y.
    static func decode(_ path: String) throws -> (width: Int, height: Int, quadrants: [String]) {
        let (width, height, rgb) = try pixels(path)
        let quadrants = [(1, 1), (3, 1), (1, 3), (3, 3)].map { (qx, qy) -> String in
            let i = ((qy * height / 4) * width + qx * width / 4) * 3
            let high = (rgb[i] > 128, rgb[i + 1] > 128, rgb[i + 2] > 128)
            switch high {
            case (true, false, false): return "R"
            case (false, true, false): return "G"
            case (false, false, true): return "B"
            case (true, true, false): return "Y"
            default: return "(\(rgb[i]),\(rgb[i + 1]),\(rgb[i + 2]))"
            }
        }
        return (width, height, quadrants)
    }

    /// Packed 8-bit RGB, decoded by the system's own reader.
    static func pixels(_ path: String) throws -> (Int, Int, [UInt8]) {
        guard let image = RGBImage.load(path) else { throw ExtractError.unreadable(path) }
        return (image.width, image.height, image.pixels)
    }
}
