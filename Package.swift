// swift-tools-version:6.4
import PackageDescription

let package = Package(
    name: "ClamAVGUI",
    platforms: [.macOS(.v27)],
    targets: [
        .executableTarget(
            name: "ClamAVGUI",
            path: "Sources/ClamAVGUI"
        )
    ],
    // Pinned to Swift 5 language mode: keeps the upstream battle-tested capture
    // patterns (LineReader buffers, assumeIsolated bridges) compiling cleanly
    // while the deployment floor is raised to macOS 27 for the glass APIs.
    swiftLanguageVersions: [.v5]
)
