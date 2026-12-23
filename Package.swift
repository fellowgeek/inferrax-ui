// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InferraxUI",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "InferraxApp"),
        .testTarget(name: "InferraxTests", dependencies: ["InferraxApp"])
    ]
)
