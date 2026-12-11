// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BrewpdateKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "BrewpdateKit", targets: ["BrewpdateKit"]),
    ],
    targets: [
        .target(
            name: "BrewpdateKit",
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .testTarget(
            name: "BrewpdateKitTests",
            dependencies: ["BrewpdateKit"]
        ),
    ]
)
