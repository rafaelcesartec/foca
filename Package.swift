// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Foca",
    platforms: [.macOS(.v15)],
    // Sentry e PostHog só ligam com o aceite da pessoa.
    dependencies: [
        .package(url: "https://github.com/getsentry/sentry-cocoa", from: "9.36.1"),
        // Sem os extras do PostHog (replay, crash, pesquisas): o Foca só manda eventos, e quem cuida de crash é o Sentry.
        .package(url: "https://github.com/PostHog/posthog-ios", from: "4.2.9", traits: []),
    ],
    targets: [
        // O ImageIO lê JPEG XL, mas não grava. A versão estática inclui Apple Silicon e Intel.
        .binaryTarget(name: "jxl",
                      url: "https://github.com/TimOliver/libjxl-cocoa/releases/download/0.13.0/libjxl-v0.13.0-xcframework-macos-static.zip",
                      checksum: "9c210add7b23fc5003b6ca04670a749cce6864460af155ee59c942dcece0d00e"),
        .executableTarget(name: "Foca", dependencies: [
            "jxl",
            .product(name: "Sentry", package: "sentry-cocoa"),
            .product(name: "PostHog", package: "posthog-ios"),
        ], linkerSettings: [.linkedLibrary("c++")]),
        .testTarget(name: "FocaTests", dependencies: ["Foca", "jxl"], exclude: ["AgenteFalso"]),
    ]
)
