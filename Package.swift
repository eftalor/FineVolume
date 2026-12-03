// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FineVolume",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "FineVolume", path: "Sources/FineVolume")]
)
