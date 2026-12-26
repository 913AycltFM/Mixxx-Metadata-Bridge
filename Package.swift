// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MixxxMetadataBridge",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MixxxMetadataBridge", targets: ["MixxxMetadataBridge"])
    ],
    targets: [
        .executableTarget(name: "MixxxMetadataBridge"),
        .testTarget(
            name: "MixxxMetadataBridgeTests",
            dependencies: ["MixxxMetadataBridge"]
        )
    ]
)
