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
    targets: [
        .executableTarget(name: "Nee", path: "Sources/Nee"),
        .testTarget(name: "NeeTests", dependencies: ["Nee"], path: "Tests/NeeTests")
    ]
)
