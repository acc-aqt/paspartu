// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VideoSpike",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "VideoSpikeCore"),
        .executableTarget(name: "video-spike", dependencies: ["VideoSpikeCore"]),
        .testTarget(name: "VideoSpikeCoreTests", dependencies: ["VideoSpikeCore"]),
    ],
    swiftLanguageModes: [.v5]
)
