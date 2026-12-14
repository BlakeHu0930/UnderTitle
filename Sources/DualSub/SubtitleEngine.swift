import AppKit
import ScreenCaptureKit
import SubtitleCore
import Vision

/// The live loop: find the player window → capture → OCR the subtitle area → translate → show overlay.
@MainActor
final class SubtitleEngine {
    private let model: AppModel
    private let overlay = OverlayController()
    private var cache = TranslationCache(capacity: 1000)
    private var history: [String] = []
    private var task: Task<Void, Never>?

    private var window: SCWindow?
    private var match: WindowMatch?
    private var lastRefresh = Date.distantPast
    private var currentText = ""
    private var currentTranslation: String?
    private var emptyStreak = 0
    private var lastTextBox = CGRect.zero
    private var loggedLayoutFor = ""

    init(model: AppModel) { self.model = model }

    func start() {
        guard task == nil else { return }
        task = Task { await loop() }
    }

    func stop() {
        task?.cancel(); task = nil
        overlay.hide()
        window = nil; match = nil; currentText = ""; currentTranslation = nil
    }

    /// Languages changed: translate the current subtitle again.
    func reset() { currentText = ""; currentTranslation = nil }

    private var regionFraction: Double { match?.source?.subtitleFraction ?? 1.0 / 3.0 }

    private func loop() async {
        while !Task.isCancelled {
            let tick = Date()
            await step()
            let wait = model.interval - Date().timeIntervalSince(tick)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        }
    }

    private func step() async {
        if window == nil || Date().timeIntervalSince(lastRefresh) > 2 { await refreshWindow() }
        guard let window, let match else {
            model.status = "Looking for a video player…"
            overlay.hide()
            try? await Task.sleep(for: .seconds(1))
            return
        }
        model.status = "Watching \(match.source?.name ?? match.window.appName)"

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        config.width = Int(window.frame.width * scale)
        config.height = Int(window.frame.height * scale)
        config.showsCursor = false

        let image: CGImage
        do { image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) }
        catch { self.window = nil; return } // window went away (left full screen, PiP closed…): re-find next tick

        let fraction = regionFraction
        let ocrLanguage = model.ocrLanguage
        let pointScale = Double(image.height) / max(1, window.frame.height)
        let ocr = await Task.detached {
            Self.recognize(image, regionFraction: fraction, language: ocrLanguage, pointScale: pointScale)
        }.value
        let text = SubtitleCleaner.clean(ocr.lines, english: model.sourceLanguage.hasPrefix("en"),
                                         keepSoundCaptions: model.translateSoundCaptions)

        guard !text.isEmpty else {
            emptyStreak += 1
            if emptyStreak >= 2 { overlay.hide(); currentText = ""; currentTranslation = nil }
            return
        }
        emptyStreak = 0
        lastTextBox = ocr.box

        if text != currentText {
            currentText = text
            currentTranslation = nil
            model.lastOriginal = text
            translate(text)
        }
        render()
    }

    private func refreshWindow() async {
        lastRefresh = Date()
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false),
              let m = WindowMatcher.bestMatch(in: content.windows.map(Self.info), query: model.appQuery.isEmpty ? nil : model.appQuery),
              let w = content.windows.first(where: { $0.windowID == m.window.id }) else {
            window = nil; match = nil; return
        }
        window = w; match = m
    }

    private func render() {
        guard let window, let zh = currentTranslation, !currentText.isEmpty else { return }
        let fs = model.autoFontSize ? OverlayLayout.autoFontSize(windowHeight: window.frame.height) : model.fontSize
        let height = fs * 2.9 + (model.showOriginal ? fs * 0.9 : 0)
        let topLeft = OverlayLayout.frame(window: window.frame, regionFraction: regionFraction, textBox: lastTextBox, overlayHeight: height)
        let screenH = NSScreen.screens.first?.frame.height ?? 0
        if loggedLayoutFor != currentText {
            loggedLayoutFor = currentText
            Log.write("layout | window \(window.frame) | text box \(lastTextBox) | overlay(top-left) \(topLeft) | screens \(NSScreen.screens.map(\.frame))")
        }
        overlay.show(zh, english: model.showOriginal ? currentText : nil,
                     frame: OverlayLayout.appKitFrame(topLeft, primaryScreenHeight: screenH), fontSize: fs)
    }

    private func translate(_ text: String) {
        let cacheKey = TranslationCache.key(text, to: model.targetLanguage)
        if let hit = cache[cacheKey] { currentTranslation = hit; model.lastTranslation = hit; return }
        let context = Array(history.suffix(2))
        history.append(text)
        let translator: SubtitleTranslator
        do { translator = try model.makeTranslator() } catch { model.status = error.localizedDescription; return }
        let started = Date()
        Task {
            do {
                let zh = try await translator.translate(text, context: context)
                cache.insert(cacheKey, zh)
                Log.write("\(Int(Date().timeIntervalSince(started) * 1000)) ms | \(text) | \(zh)")
                guard text == currentText else { return } // subtitle already moved on
                currentTranslation = zh
                model.lastTranslation = zh
                render()
            } catch {
                model.status = "Translation failed: \(error.localizedDescription)"
                Log.write("ERROR | \(text) | \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Helpers

    nonisolated static func info(_ w: SCWindow) -> WindowInfo {
        WindowInfo(id: w.windowID, appName: w.owningApplication?.applicationName ?? "?",
                   bundleID: w.owningApplication?.bundleIdentifier ?? "?", title: w.title ?? "",
                   width: w.frame.width, height: w.frame.height)
    }

    /// OCR the bottom `regionFraction` of the frame. Returns lines top-to-bottom and their union box
    /// (normalized within the region, bottom-left origin).
    nonisolated static func recognize(_ image: CGImage, regionFraction: Double, language: String,
                                      pointScale: Double) -> (lines: [String], box: CGRect) {
        let rect = SubtitleRegion.bottomFraction(regionFraction, ofWidth: image.width, height: image.height)
        guard let crop = image.cropping(to: rect) else { return ([], .zero) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [language]
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: crop).perform([request])
        let raw = (request.results ?? [])
            .filter { ($0.topCandidates(1).first?.confidence ?? 0) > 0.3 }
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { o in o.topCandidates(1).first.map { OCRLine(text: $0.string, box: o.boundingBox) } }
        let lines = SubtitleFilter.subtitleLines(raw, regionFraction: regionFraction,
                                                 barY: progressBarY(crop, pointScale: pointScale))
        let box = lines.reduce(CGRect.null) { $0.union($1.box) }
        return (lines.map(\.text), box.isNull ? .zero : box)
    }
}

extension SubtitleEngine {
    /// Where the player's progress bar is in the OCR region (normalized, bottom-left origin), if it is showing.
    /// Rendered at 1 px per point in height so the bar's thickness is comparable across displays.
    nonisolated static func progressBarY(_ crop: CGImage, pointScale: Double) -> Double? {
        let w = 400, h = max(1, Int(Double(crop.height) / max(1, pointScale)))
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let ok = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok, let row = ProgressBarDetector.barRow(rgba: pixels, width: w, height: h) else { return nil }
        return 1 - (Double(row) + 0.5) / Double(h)
    }
}

/// Appends to ~/Library/Logs/DualSub.log (subtitle, translation, latency) for debugging.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DualSub.log")

    static func write(_ line: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        let data = Data("\(f.string(from: Date())) | \(line)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: url) }
    }
}
