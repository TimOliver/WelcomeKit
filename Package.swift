// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "WelcomeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v15)],
    products: [.library(name: "WelcomeKit", targets: ["WelcomeKit"])],
    targets: [
        .target(
            name: "WelcomeKit",
            path: "Sources",
            resources: [.process("Resources")]
        ),
        .testTarget(name: "WelcomeKitTests", dependencies: ["WelcomeKit"], path: "Tests")
    ],
    swiftLanguageVersions: [.v5]
)
