// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PRRadar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PRRadar", targets: ["PRRadar"])
    ],
    targets: [
        .executableTarget(
            name: "PRRadar",
            path: "Sources/PRRadar"
        )
    ]
)
