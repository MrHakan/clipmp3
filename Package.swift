// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipMP3",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ClipMP3Core"),
        .executableTarget(name: "ClipMP3", dependencies: ["ClipMP3Core"]),
        .testTarget(name: "ClipMP3CoreTests", dependencies: ["ClipMP3Core"]),
    ]
)
