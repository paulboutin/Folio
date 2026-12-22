// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "FolioCore", platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.9.0")],
    targets: [
        .binaryTarget(name: "FolioProof", path: "Proofreading/FolioProof.xcframework"),
        .target(name: "FolioCore", dependencies: ["FolioProof", .product(name: "Markdown", package: "swift-markdown")],
                path: "Folio", exclude: ["Assets.xcassets", "Info.plist", "Controls.swift", "Appearance.swift"]),
        .testTarget(name: "FolioTests", dependencies: ["FolioCore"], path: "Tests")
    ], swiftLanguageModes: [.v5])
