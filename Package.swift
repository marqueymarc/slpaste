// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "slpaste",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "SLPasteCore", targets: ["SLPasteCore"]),
        .executable(name: "slpaste", targets: ["slpaste"])
    ],
    targets: [
        .target(
            name: "SLPasteCore",
            path: "Sources/SLPasteCore"
        ),
        .executableTarget(
            name: "slpaste",
            dependencies: ["SLPasteCore"],
            path: "Sources/slpaste"
        ),
        .testTarget(
            name: "SLPasteTests",
            dependencies: ["SLPasteCore"],
            path: "Tests/SLPasteTests"
        )
    ]
)
