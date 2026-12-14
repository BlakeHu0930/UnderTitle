import CoreGraphics
import Testing
@testable import SubtitleCore

@Suite struct WindowMatchingTests {
    let windows = [
        WindowInfo(id: 1, appName: "Finder", bundleID: "com.apple.finder", title: "Downloads", width: 800, height: 600),
        WindowInfo(id: 2, appName: "Prime Video", bundleID: "com.amazon.aiv.AIVApp", title: "", width: 30, height: 30),
        WindowInfo(id: 3, appName: "Prime Video", bundleID: "com.amazon.aiv.AIVApp", title: "Prime Video", width: 1440, height: 900),
        WindowInfo(id: 4, appName: "Safari", bundleID: "com.apple.Safari", title: "Watch Fallout | Prime Video", width: 1200, height: 800),
    ]

    @Test func picksLargestPrimeVideoAppWindowByDefault() {
        #expect(WindowMatcher.bestMatch(in: windows, query: nil)?.id == 3)
    }

    @Test func ignoresTinyWindows() {
        let onlyTiny = [windows[1]]
        #expect(WindowMatcher.bestMatch(in: onlyTiny, query: nil) == nil)
    }

    @Test func queryMatchesAppNameOrTitleCaseInsensitively() {
        #expect(WindowMatcher.bestMatch(in: windows, query: "safari")?.id == 4)
        #expect(WindowMatcher.bestMatch(in: windows, query: "fallout")?.id == 4)
    }

    @Test func fallsBackToBrowserTabTitledPrimeVideo() {
        let noApp = windows.filter { $0.bundleID != "com.amazon.aiv.AIVApp" }
        #expect(WindowMatcher.bestMatch(in: noApp, query: nil)?.id == 4)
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

    @Test func brightPixelsAreNotBlack() {
        var pixels = [UInt8](repeating: 0, count: 4 * 100)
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
