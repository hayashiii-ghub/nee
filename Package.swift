// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "nee",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .executable(name: "nee", targets: ["Nee"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .executableTarget(
            name: "Nee",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Nee"
        ),
        .testTarget(name: "NeeTests", dependencies: ["Nee"], path: "Tests/NeeTests")
    ]
)
