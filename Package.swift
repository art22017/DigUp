// swift-tools-version: 6.2
import PackageDescription

let vendor = "\(Context.packageDirectory)/Vendor"
let engineDependencies: [Target.Dependency] = ["CHalf", "CSQLite", "CStb", "CMiniz", "CPDFium"]
let testDependencies: [Target.Dependency] = ["CMiniz"]   // the portable readers' tests write zips with it
let engineLink: [LinkerSetting] = [.unsafeFlags(["-L\(vendor)/pdfium/lib"])]
let portableTargets: [Target] = [
    .target(name: "CHalf", cSettings: [.unsafeFlags(["-mf16c"])]),
    // SQLite with FTS5 (Windows has no system SQLite, Linux's may lack FTS5 or its headers).
    .target(name: "CSQLite", path: "Vendor/sqlite", cSettings: [
        .define("SQLITE_ENABLE_FTS5"), .define("SQLITE_THREADSAFE", to: "1"), .define("SQLITE_DQS", to: "0"),
        .define("SQLITE_OMIT_LOAD_EXTENSION"), .unsafeFlags(["-w"]),
    ]),
    // Image decoding, resizing and PNG/JPEG writing (stb_image, stb_image_resize2, stb_image_write). On Windows its file
    // names are UTF-8, opened through the wide-character calls (else a Bengali or Arabic name won't open).
    .target(name: "CStb", path: "Vendor/stb", cSettings: [
        .define("STBI_WINDOWS_UTF8", .when(platforms: [.windows])),
        .define("STBIW_WINDOWS_UTF8", .when(platforms: [.windows])), .unsafeFlags(["-w"]),
    ]),
    // Zip reading, for docx and odt (spreadsheets and presentations too: OfficeText).
    .target(name: "CMiniz", path: "Vendor/miniz", cSettings: [.unsafeFlags(["-w"])]),
    // PDF text and page rendering (Chromium's PDFium, prebuilt).
    .systemLibrary(name: "CPDFium", path: "Sources/CPDFium"),
]
let package = Package(name: "DigUp", products: [
    .executable(name: "digup", targets: ["digup"]),
    .library(name: "DigUpKit", targets: ["DigUpKit"])
], targets: portableTargets + [
    .target(name: "DigUpKit", dependencies: engineDependencies, linkerSettings: engineLink),
    .systemLibrary(name: "COpenVINO"),
    .target(name: "OpenVINORuntime", dependencies: ["COpenVINO", "DigUpKit"],
            linkerSettings: [.unsafeFlags(["-L\(vendor)"])]),
    .executableTarget(name: "digup", dependencies: ["DigUpKit", "OpenVINORuntime"]),
    .testTarget(name: "DigUpKitTests", dependencies: ["DigUpKit"] + testDependencies, exclude: ["Pictures", "Videos"])
])
