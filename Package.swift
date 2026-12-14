// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "PrimeSubtitles",
    platforms: [.macOS(.v15)],
    targets: [
        // Pure logic: window matching, cropping, change detection. No system frameworks beyond CoreGraphics.
        .target(name: "SubtitleCore"),
        // Feasibility probe: capture Prime Video window, OCR bottom third, print subtitles.
        .executableTarget(name: "subprobe", dependencies: ["SubtitleCore"]),
        .testTarget(name: "SubtitleCoreTests", dependencies: ["SubtitleCore"]),
    ]
)
