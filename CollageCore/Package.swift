// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CollageCore",
    platforms: [.macOS(.v26)],
    products: [.library(name: "CollageCore", targets: ["CollageCore"])],
    targets: [
        .target(name: "CollageCore"),
        .testTarget(name: "CollageCoreTests", dependencies: ["CollageCore"]),
    ]
)
