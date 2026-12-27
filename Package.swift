// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Pawnter",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Pawnter", path: "Sources/Pawnter")]
)
