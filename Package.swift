// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "PrimeSubtitles",
    platforms: [.macOS(.v26)],
    targets: [
        // Pure logic: window matching, cropping, change detection. No system frameworks beyond CoreGraphics.
        .target(name: "SubtitleCore"),
        // Feasibility probe: capture Prime Video window, OCR bottom third, print subtitles.
        .executableTarget(name: "subprobe", dependencies: ["SubtitleCore"]),
        // The menu bar app: live overlay of translated subtitles.
        .executableTarget(name: "Undertitle", dependencies: ["SubtitleCore"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "SubtitleCoreTests", dependencies: ["SubtitleCore"]),
    ]
)
