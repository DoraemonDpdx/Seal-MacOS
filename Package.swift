// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Seal",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "SealKit"),
        .executableTarget(name: "Seal", dependencies: ["SealKit"]),
        .executableTarget(name: "SealBridge", dependencies: ["SealKit"]),
        .testTarget(name: "SealKitTests", dependencies: ["SealKit"]),
    ]
)
