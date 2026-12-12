// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NorthVisuals",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NorthVisuals",
            path: "Sources/NorthVisuals"
        )
    ]
)
