import CoreGraphics
import Foundation
import Testing
@testable import SubtitleCore

@Suite struct SubtitleCleanerTests {
    // All inputs below are real OCR output from the live Prime Video test.
    @Test func fixesLowercaseLForCapitalI() {
        #expect(SubtitleCleaner.clean(["l've been", "scarlet nerded by you."]) == "I've been scarlet nerded by you.")
        #expect(SubtitleCleaner.clean(["And l am sure your"]) == "And I am sure your")
    }

    @Test func doesNotTouchRealWordsWithL() {
        #expect(SubtitleCleaner.clean(["Lydia, look at all the lilies."]) == "Lydia, look at all the lilies.")
    }

    @Test func dropsSoundCaptionsAndSpeakerLabels() {
        #expect(SubtitleCleaner.clean(["[GRUNTS]Ooh!"]) == "Ooh!")
        #expect(SubtitleCleaner.clean(["BOY: Yo, Jackson,", "let's go, bro."]) == "Yo, Jackson, let's go, bro.")
        #expect(SubtitleCleaner.clean(["I'm a nerd by association. [BELL RINGING])"]) == "I'm a nerd by association.")
    }

    @Test func captionOnlyBecomesEmpty() {
        #expect(SubtitleCleaner.clean(["[GROWLING]"]) == "")
        #expect(SubtitleCleaner.clean(["[GROWLING AND CRUNCHING][SCREAMING]"]) == "")
    }

    @Test func separatesMergedCues() {
        #expect(SubtitleCleaner.clean(["of this, you know.Uh-huh."]) == "of this, you know. Uh-huh.")
    }
}

@Suite struct TranslationCacheTests {
    @Test func storesAndEvictsOldest() {
        var c = TranslationCache(capacity: 2)
        c.insert("a", "A"); c.insert("b", "B")
        #expect(c["a"] == "A")          // touch a: b is now oldest
        c.insert("c", "C")
        #expect(c["b"] == nil)
        #expect(c["a"] == "A")
        #expect(c["c"] == "C")
    }

    @Test func keyIgnoresCaseAndSpacing() {
        var c = TranslationCache(capacity: 4)
        c.insert("Where'd you get it?", "你在哪儿买的？")
        #expect(c["where'd  you get it?"] == "你在哪儿买的？")
    }
}

@Suite struct ChatTranslatorRequestTests {
    let config = ChatAPIConfig(baseURL: URL(string: "https://api.deepseek.com")!, model: "deepseek-chat", apiKey: "sk-test")

    @Test func buildsOpenAICompatibleRequest() throws {
        let req = try ChatTranslationRequest.make(text: "Where'd you get it?", context: ["That jacket is absolutely killer."],
                                                  targetLanguage: "Simplified Chinese", config: config)
        #expect(req.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(req.httpMethod == "POST")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test")
        let body = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
        #expect(body["model"] as? String == "deepseek-chat")
        let messages = body["messages"] as! [[String: String]]
        #expect(messages.last?["role"] == "user")
        #expect(messages.last?["content"] == "Where'd you get it?")
        #expect(messages.first?["content"]?.contains("That jacket is absolutely killer.") == true)
    }

    @Test func baseURLWithV1PathIsKept() throws {
        let c = ChatAPIConfig(baseURL: URL(string: "https://api.openai.com/v1")!, model: "gpt-4o-mini", apiKey: "k")
        let req = try ChatTranslationRequest.make(text: "Hi", context: [], targetLanguage: "Simplified Chinese", config: c)
        #expect(req.url?.absoluteString == "https://api.openai.com/v1/chat/completions")
    }

    @Test func parsesReply() throws {
        let json = #"{"choices":[{"message":{"role":"assistant","content":" 你在哪儿买的？\n"}}]}"#
        #expect(try ChatTranslationRequest.parse(Data(json.utf8)) == "你在哪儿买的？")
    }

    @Test func surfacesAPIError() {
        let json = #"{"error":{"message":"Authentication Fails (no such user)"}}"#
        #expect(throws: ChatTranslationError.api("Authentication Fails (no such user)")) {
            try ChatTranslationRequest.parse(Data(json.utf8))
        }
    }
}

@Suite struct OverlayLayoutTests {
    // Window 1000x600 at (100, 50) in global top-left coords; OCR region = bottom 1/3 (200 px).
    let window = CGRect(x: 100, y: 50, width: 1000, height: 600)

    @Test func placesOverlayJustBelowSubtitles() {
        // Subtitle box in the middle of the region: normalized y 0.4...0.6 (bottom-left origin) → window y 480...520.
        let r = OverlayLayout.frame(window: window, regionFraction: 1.0 / 3.0,
                                    textBox: CGRect(x: 0.3, y: 0.4, width: 0.4, height: 0.2), overlayHeight: 60, gap: 4)
        #expect(r == CGRect(x: 100, y: 50 + 524, width: 1000, height: 60))
    }

    @Test func goesAboveWhenNoRoomBelow() {
        // Subtitle at the very bottom: y 0.05...0.25 → window y 550...590; below would overflow.
        let r = OverlayLayout.frame(window: window, regionFraction: 1.0 / 3.0,
                                    textBox: CGRect(x: 0.3, y: 0.05, width: 0.4, height: 0.2), overlayHeight: 60, gap: 4)
        #expect(r == CGRect(x: 100, y: 50 + 550 - 4 - 60, width: 1000, height: 60))
    }

    @Test func convertsToAppKitScreenCoordinates() {
        let topLeft = CGRect(x: 100, y: 574, width: 1000, height: 60)
        #expect(OverlayLayout.appKitFrame(topLeft, primaryScreenHeight: 1440) == CGRect(x: 100, y: 1440 - 634, width: 1000, height: 60))
    }
}

@Suite struct LanguageTests {
    @Test func nonEnglishSubtitlesKeepTheirLetterL() {
        // French "l'homme" must not become "I'homme".
        #expect(SubtitleCleaner.clean(["l'homme est là"], english: false) == "l'homme est là")
        #expect(SubtitleCleaner.clean(["[MUSIQUE] Bonjour."], english: false) == "Bonjour.")
    }

    @Test func picksTheMatchingOCRLanguage() {
        let vision = [LangID("en-US", code: "en", script: "Latn"), LangID("zh-Hans", code: "zh", script: "Hans"),
                      LangID("zh-Hant", code: "zh", script: "Hant"), LangID("fr-FR", code: "fr", script: "Latn")]
        #expect(LanguageMatching.ocrIdentifier(for: LangID("en", code: "en", script: "Latn"), among: vision) == "en-US")
        #expect(LanguageMatching.ocrIdentifier(for: LangID("zh-Hant", code: "zh", script: "Hant"), among: vision) == "zh-Hant")
        #expect(LanguageMatching.ocrIdentifier(for: LangID("th", code: "th", script: "Thai"), among: vision) == nil)
    }

    @Test func cacheKeyIncludesTargetLanguage() {
        var c = TranslationCache(capacity: 4)
        c.insert(TranslationCache.key("Hello", to: "zh-Hans"), "你好")
        #expect(c[TranslationCache.key("Hello", to: "ja")] == nil)
        #expect(c[TranslationCache.key("hello", to: "zh-Hans")] == "你好")
    }
}

@Suite struct PlayerUIFilterTests {
    // Real OCR from the live test: Prime Video's controls appeared in the bottom third when the mouse moved.
    func line(_ t: String, x: Double, w: Double) -> OCRLine { OCRLine(text: t, box: CGRect(x: x, y: 0.5, width: w, height: 0.1)) }

    @Test func keepsCenteredSubtitles() {
        let lines = [line("This is private property.", x: 0.35, w: 0.3)]
        #expect(SubtitleFilter.subtitleLines(lines).map(\.text) == ["This is private property."])
    }

    @Test func dropsTimecodesAndOffCenterPanels() {
        let lines = [
            line("Huh?", x: 0.46, w: 0.08),
            line("-25:13", x: 0.9, w: 0.06),
            line("16:03", x: 0.02, w: 0.05),
            line("X-Ray", x: 0.03, w: 0.06),
            line("Tyler Hoechlin - Derek Hale", x: 0.03, w: 0.25),
        ]
        #expect(SubtitleFilter.subtitleLines(lines).map(\.text) == ["Huh?"])
    }

    @Test func dropsCenteredTimecodeOnly() {
        #expect(SubtitleFilter.subtitleLines([line("16:04 / 41:20", x: 0.45, w: 0.1)]).isEmpty)
    }

    @Test func wideSubtitleSlightlyOffCenterIsKept() {
        let lines = [line("Dragging me down to your nerd depths, Scott.", x: 0.18, w: 0.6)]
        #expect(SubtitleFilter.subtitleLines(lines).count == 1)
    }
}

@Suite struct FeedbackRound1Tests {
    @Test func dropsSmallCenteredCastNames() {
        // Owner's screenshot: "Tyler Posey - Scott McCall" shown centered under the progress bar, in small UI text.
        // Region = bottom third; subtitle line ≈ 3.5% of window height, cast line ≈ 1%.
        let subtitle = OCRLine(text: "[DOG WHIMPERING]", box: CGRect(x: 0.38, y: 0.2, width: 0.24, height: 0.105))
        let cast = OCRLine(text: "Tyler Posey - Scott McCall", box: CGRect(x: 0.44, y: 0.02, width: 0.12, height: 0.03))
        #expect(SubtitleFilter.subtitleLines([subtitle, cast], regionFraction: 1.0 / 3.0).map(\.text) == ["[DOG WHIMPERING]"])
    }

    @Test func soundCaptionsCanBeKept() {
        #expect(SubtitleCleaner.clean(["[DOG WHIMPERING]"], keepSoundCaptions: true) == "[DOG WHIMPERING]")
        #expect(SubtitleCleaner.clean(["[GRUNTS]Ooh!"], keepSoundCaptions: true) == "[GRUNTS] Ooh!")
        #expect(SubtitleCleaner.clean(["[GRUNTS]Ooh!"], keepSoundCaptions: false) == "Ooh!")
    }
}

@Suite struct FeedbackRound2Tests {
    /// A black RGBA frame with optional horizontal bands of a given luma.
    func frame(width: Int, height: Int, bands: [(rows: Range<Int>, from: Int, to: Int, value: UInt8)]) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 3, to: p.count, by: 4) { p[i] = 255 }
        for b in bands {
            for y in b.rows { for x in b.from..<b.to {
                let i = (y * width + x) * 4
                p[i] = b.value; p[i + 1] = b.value; p[i + 2] = b.value
            } }
        }
        return p
    }

    @Test func findsTwoToneProgressBar() {
        // Played part light grey, rest dark grey, 3 px thick, across the full width (owner's screenshot).
        let p = frame(width: 200, height: 100, bands: [(70..<73, 0, 90, 170), (70..<73, 90, 200, 60)])
        #expect(ProgressBarDetector.barRow(rgba: p, width: 200, height: 100) == 71)
    }

    @Test func subtitleTextIsNotABar() {
        // A wide but partial row of text-like pixels (60% of width) is not a bar.
        let p = frame(width: 200, height: 100, bands: [(40..<44, 40, 160, 250)])
        #expect(ProgressBarDetector.barRow(rgba: p, width: 200, height: 100) == nil)
    }

    @Test func thickBrightAreaIsNotABar() {
        let p = frame(width: 200, height: 100, bands: [(10..<60, 0, 200, 200)])
        #expect(ProgressBarDetector.barRow(rgba: p, width: 200, height: 100) == nil)
    }

    @Test func linesBelowTheBarAreDropped() {
        let subtitle = OCRLine(text: "Definitely yes!", box: CGRect(x: 0.4, y: 0.5, width: 0.2, height: 0.12))
        let song = OCRLine(text: "People Like You - Weinland", box: CGRect(x: 0.37, y: 0.03, width: 0.2, height: 0.12))
        // Bar at row 71 of 100 (top-left) → normalized y ≈ 0.285 (bottom-left).
        let kept = SubtitleFilter.subtitleLines([subtitle, song], regionFraction: 1.0 / 3.0, barY: 0.285)
        #expect(kept.map(\.text) == ["Definitely yes!"])
    }

    @Test func autoFontFollowsWindowHeight() {
        #expect(OverlayLayout.autoFontSize(windowHeight: 1440) == 36)  // full screen: owner says 36 is good
        #expect(OverlayLayout.autoFontSize(windowHeight: 769) < 24)    // normal window: smaller
        #expect(OverlayLayout.autoFontSize(windowHeight: 300) == 16)   // never unreadably small
        #expect(OverlayLayout.autoFontSize(windowHeight: 4000) == 72)  // never huge
    }
}
