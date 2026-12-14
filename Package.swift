// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Bradford",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.1.0")
    ],
    targets: [
        .target(name: "BradfordCore"),
        .executableTarget(
            name: "Bradford",
            dependencies: ["BradfordCore", .product(name: "WhisperKit", package: "WhisperKit")]
        ),
        .testTarget(name: "BradfordCoreTests", dependencies: ["BradfordCore"]),
    ],
    swiftLanguageModes: [.v5]
)
