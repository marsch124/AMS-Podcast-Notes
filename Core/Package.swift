// swift-tools-version: 5.9
// The rules of AMS Podcast Notes: what is stored, how two devices' copies merge, the kept half minute, the feed reader.
// No screens here, so `swift test --package-path Core` runs anywhere in seconds.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented shows, episodes and notes.
import PackageDescription

let package = Package(
    name: "PodcastCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "PodcastCore", targets: ["PodcastCore"])],
    targets: [
        .target(name: "PodcastCore"),
        .testTarget(name: "PodcastCoreTests", dependencies: ["PodcastCore"]),
    ]
)
