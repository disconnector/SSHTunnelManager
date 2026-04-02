// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SSHTunnelManager",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "SSHTunnelManager",
            path: "SSHTunnelManager",
            exclude: ["Info.plist"]
        )
    ]
)
