// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Moko",
    platforms: [
        .iOS(.v17),
        // RiveRuntime 6.31 needs macOS 13.1+ when SwiftPM builds on the Mac.
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "Moko",
            targets: ["Moko"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/airbnb/lottie-ios.git", from: "4.4.3"),
        // RiveRuntime powers the onboarding completion animation. Same package
        // that Xcode links, so SwiftPM builds match the app target.
        .package(url: "https://github.com/rive-app/rive-ios", from: "6.30.1"),
    ],
    targets: [
        .target(
            name: "Moko",
            dependencies: [
                .product(name: "Lottie", package: "lottie-ios"),
                .product(name: "RiveRuntime", package: "rive-ios")
            ],
            path: "Moko"
        )
    ]
)