// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "WelcomeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v15)],
    products: [.library(name: "WelcomeKit", targets: ["WelcomeKit"])],
    dependencies: [
        .package(url: "https://github.com/TimOliver/BlurUIKit.git", from: "1.7.0"),
        .package(url: "https://github.com/TimOliver/TORoundedButton.git", from: "2.1.1")
    ],
    targets: [
        .target(
            name: "WelcomeKit",
            dependencies: [
                .product(name: "BlurUIKit", package: "BlurUIKit"),
                .product(name: "TORoundedButton", package: "TORoundedButton")
            ],
            path: "Sources",
            resources: [.process("Resources")]
        ),
        .testTarget(name: "WelcomeKitTests", dependencies: ["WelcomeKit"], path: "Tests")
    ],
    swiftLanguageVersions: [.v5]
)
