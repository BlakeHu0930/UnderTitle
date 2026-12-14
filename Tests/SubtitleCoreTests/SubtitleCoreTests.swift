import CoreGraphics
import Testing
@testable import SubtitleCore

@Suite struct WindowMatchingTests {
    let windows = [
        WindowInfo(id: 1, appName: "Finder", bundleID: "com.apple.finder", title: "Downloads", width: 800, height: 600),
        WindowInfo(id: 2, appName: "Prime Video", bundleID: "com.amazon.aiv.AIVApp", title: "", width: 30, height: 30),
        WindowInfo(id: 3, appName: "Prime Video", bundleID: "com.amazon.aiv.AIVApp", title: "Prime Video", width: 1440, height: 900),
        WindowInfo(id: 4, appName: "Safari", bundleID: "com.apple.Safari", title: "Watch Fallout | Prime Video", width: 1200, height: 800),
        WindowInfo(id: 5, appName: "Google Chrome", bundleID: "com.google.Chrome", title: "Netflix", width: 1600, height: 1000),
        WindowInfo(id: 6, appName: "VLC", bundleID: "org.videolan.vlc", title: "movie.mkv", width: 1000, height: 600),
    ]

    @Test func prefersNativePlayerAppOverBrowserTab() {
        let m = WindowMatcher.bestMatch(in: windows, query: nil)
        #expect(m?.window.id == 3)
        #expect(m?.source?.name == "Prime Video")
    }

    @Test func ignoresTinyWindows() {
        #expect(WindowMatcher.bestMatch(in: [windows[1]], query: nil) == nil)
    }

    @Test func detectsNetflixInABrowserByTabTitle() {
        let browsersOnly = windows.filter { $0.id == 1 || $0.id == 5 }
        let m = WindowMatcher.bestMatch(in: browsersOnly, query: nil)
        #expect(m?.window.id == 5)
        #expect(m?.source?.name == "Netflix")
    }

    @Test func queryCanNameAKnownService() {
        #expect(WindowMatcher.bestMatch(in: windows, query: "netflix")?.window.id == 5)
        #expect(WindowMatcher.bestMatch(in: windows, query: "Prime Video")?.window.id == 3)
        #expect(WindowMatcher.bestMatch(in: windows, query: "vlc")?.source?.name == "VLC")
    }

    @Test func queryFallsBackToAppNameOrTitleSubstring() {
        let m = WindowMatcher.bestMatch(in: windows, query: "movie.mkv")
        #expect(m?.window.id == 6)
        #expect(WindowMatcher.bestMatch(in: windows, query: "finder")?.source == nil)
    }

    @Test func unknownWindowsAreNotAutoDetected() {
        #expect(WindowMatcher.bestMatch(in: [windows[0]], query: nil) == nil)
    }

    @Test func prefersPictureInPictureWindowWhenVideoIsPoppedOut() {
        let pip = WindowInfo(id: 7, appName: "Picture in Picture", bundleID: "com.apple.PIPAgent", title: "Picture in Picture", width: 480, height: 270)
        let m = WindowMatcher.bestMatch(in: windows + [pip], query: nil)
        #expect(m?.window.id == 7)
        #expect(m?.source?.name == "Picture in Picture")
    }

    @Test func storePagesAboutAServiceAreNotPlayers() {
        let store = WindowInfo(id: 8, appName: "Microsoft Edge", bundleID: "com.microsoft.edgemac",
                               title: "Amazon Prime Video App - App Store", width: 1800, height: 900)
        #expect(WindowMatcher.bestMatch(in: [store], query: nil) == nil)
    }

    @Test func allSourcesHaveASensibleSubtitleRegion() {
        for s in VideoSource.known { #expect(s.subtitleFraction > 0.1 && s.subtitleFraction <= 0.5) }
    }
}

@Suite struct CropTests {
    @Test func bottomThirdOfImage() {
        let r = SubtitleRegion.bottomFraction(1.0 / 3.0, ofWidth: 1200, height: 900)
        #expect(r == CGRect(x: 0, y: 600, width: 1200, height: 300))
    }
}

@Suite struct BlackFrameTests {
    @Test func allZeroPixelsIsBlack() {
        let pixels = [UInt8](repeating: 0, count: 4 * 100)
        #expect(FrameStats(rgbaPixels: pixels).looksBlack)
    }

    @Test func flatGreyFrameCountsAsBlank() {
        // Seen live: Prime Video in PiP captures as flat dark grey (luma ~28-31) with only subtitles drawn.
        var pixels = [UInt8](repeating: 0, count: 4 * 100)
        for i in stride(from: 0, to: pixels.count, by: 4) { pixels[i] = 30; pixels[i + 1] = 30; pixels[i + 2] = 30; pixels[i + 3] = 255 }
        pixels[0] = 34
        pixels[4] = 0; pixels[5] = 0; pixels[6] = 0; pixels[7] = 0 // transparent rounded corner: ignored
        #expect(FrameStats(rgbaPixels: pixels).looksBlack)
    }

    @Test func brightPixelsAreNotBlack() {
        var pixels = [UInt8](repeating: 0, count: 4 * 100)
        for i in stride(from: 3, to: pixels.count, by: 4) { pixels[i] = 255 } // opaque black background
        for i in stride(from: 0, to: pixels.count, by: 4) where i % 40 == 0 {
            pixels[i] = 255; pixels[i + 1] = 255; pixels[i + 2] = 255; pixels[i + 3] = 255
        }
        let stats = FrameStats(rgbaPixels: pixels)
        #expect(!stats.looksBlack)
        #expect(stats.maxLuma == 255)
    }
}

@Suite struct ChangeDetectorTests {
    @Test func emitsOnlyWhenTextChanges() {
        var d = SubtitleChangeDetector()
        #expect(d.feed(["Hello there."]) == "Hello there.")
        #expect(d.feed(["Hello  there."]) == nil) // whitespace noise
        #expect(d.feed(["Hello there"]) == nil)   // trailing punctuation noise
        #expect(d.feed(["General Kenobi!"]) == "General Kenobi!")
    }

    @Test func joinsMultipleLinesAndIgnoresEmpty() {
        var d = SubtitleChangeDetector()
        #expect(d.feed([]) == nil)
        #expect(d.feed(["I'm not going", "anywhere."]) == "I'm not going\nanywhere.")
        #expect(d.feed([]) == nil) // subtitle cleared: nothing to print
        #expect(d.feed(["I'm not going", "anywhere."]) == "I'm not going\nanywhere.") // reappears after a gap
    }
}
