// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ClamAVGUI",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ClamAVGUI",
            path: "Sources/ClamAVGUI"
        )
    ]
)
