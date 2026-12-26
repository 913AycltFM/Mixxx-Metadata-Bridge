// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MixxxMetadataBridge",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MixxxMetadataBridge", targets: ["MixxxMetadataBridge"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1")
    ],
    targets: [
        .executableTarget(
            name: "MixxxMetadataBridge",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle")
            ]
        ),
        .testTarget(
            name: "MixxxMetadataBridgeTests",
            dependencies: ["MixxxMetadataBridge"]
        )
    ]
)
