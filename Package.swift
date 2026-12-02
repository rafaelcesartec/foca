// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Foca",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Foca"),
        .testTarget(name: "FocaTests", dependencies: ["Foca"], exclude: ["AgenteFalso"]),
    ]
)
