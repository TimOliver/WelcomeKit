// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "WelcomeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v15)],
    products: [.library(name: "WelcomeKit", targets: ["WelcomeKit"])],
    dependencies: [
        // Local checkout until BlurUIKit 1.7.0 is tagged, which adds the blurEaseOut timing curve.
        // Before publishing, restore: .package(url: "https://github.com/TimOliver/BlurUIKit.git", from: "1.7.0")
        .package(path: "../BlurUIKit")
    ],
    targets: [
        .target(
            name: "WelcomeKit",
            dependencies: [.product(name: "BlurUIKit", package: "BlurUIKit")],
            path: "Sources",
            resources: [.process("Resources")]
        ),
        .testTarget(name: "WelcomeKitTests", dependencies: ["WelcomeKit"], path: "Tests")
    ],
    swiftLanguageVersions: [.v5]
)
