// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Haul",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "HaulCore"),
        .executableTarget(name: "Haul", dependencies: ["HaulCore"]),
        .testTarget(name: "HaulCoreTests", dependencies: ["HaulCore"]),
    ]
)
