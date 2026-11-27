// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AudioRoute",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AudioRoute", targets: ["AudioRoute"]),
        .library(name: "AudioRouteCore", targets: ["AudioRouteCore"]),
    ],
    targets: [
        .target(name: "AudioRouteCore"),
        .executableTarget(name: "AudioRoute", dependencies: ["AudioRouteCore"]),
        .testTarget(name: "AudioRouteCoreTests", dependencies: ["AudioRouteCore"]),
    ]
)
