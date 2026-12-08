// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Foca",
    platforms: [.macOS(.v15)],
    // Só as duas: relatório de falha e travamento (Sentry) e dados de uso (PostHog), que só ligam com o aceite da pessoa.
    dependencies: [
        .package(url: "https://github.com/getsentry/sentry-cocoa", from: "9.36.1"),
        // Sem os extras do PostHog (replay, crash, pesquisas): o Foca só manda eventos, e quem cuida de crash é o Sentry.
        .package(url: "https://github.com/PostHog/posthog-ios", from: "4.2.9", traits: []),
    ],
    targets: [
        .executableTarget(name: "Foca", dependencies: [
            .product(name: "Sentry", package: "sentry-cocoa"),
            .product(name: "PostHog", package: "posthog-ios"),
        ]),
        .testTarget(name: "FocaTests", dependencies: ["Foca"], exclude: ["AgenteFalso"]),
    ]
)
