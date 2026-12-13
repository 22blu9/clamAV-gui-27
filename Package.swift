// swift-tools-version:6.4
import PackageDescription

let package = Package(
    name: "ClamAVGUI",
    platforms: [
        // Deployment FLOOR is 15: the universal binary runs on macOS 15 through
        // 27, with availability-gated glass rendering (see LiquidGlass.swift).
        .macOS(.v15)
    ],
    targets: [
        .executableTarget(
            name: "ClamAVGUI",
            path: "Sources/ClamAVGUI"
        )
    ],
    swiftLanguageVersions: [.v5]
)
