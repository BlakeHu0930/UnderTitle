import AppKit
import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import SubtitleCore
import UniformTypeIdentifiers
import Vision

// subprobe — feasibility test: can we read subtitles of a video app from the screen?
// Works with any window; auto-detects known services (Prime Video, Netflix, Disney+,
// Apple TV, YouTube, VLC, IINA… see VideoSource.known), native app or browser tab.
//
//   subprobe --list                 list capturable windows (known players marked ▶)
//   subprobe [--app NAME|QUERY] [--region 0.33] [--interval 0.5] [--duration 60] [--out DIR]
//
// Captures the matched window every interval, crops the bottom part (--region), OCRs it
// (Vision, accurate, en-US) and prints each new subtitle with a timestamp.
// Saves the first full frame and its crop as PNGs and reports if the frame is black (DRM).

struct Options {
    var list = false
    var image: String?
    var app: String?
    var region: Double?
    var interval = 0.5
    var duration = 60.0
    var out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("probe-output")

    init(_ args: [String]) {
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--list": list = true
            case "--app": app = it.next()
            case "--image": image = it.next()
            case "--region": region = Double(it.next() ?? "")
            case "--interval": interval = Double(it.next() ?? "") ?? interval
            case "--duration": duration = Double(it.next() ?? "") ?? duration
            case "--out": out = URL(fileURLWithPath: it.next() ?? out.path)
            case "-h", "--help":
                print("usage: subprobe [--list] [--image PNG (OCR a saved frame, no capture)] [--app NAME|QUERY (e.g. netflix, prime, vlc, safari)] [--region FRACTION (bottom part to OCR, default 1/3)] [--interval SEC] [--duration SEC (0 = forever)] [--out DIR]")
                exit(0)
            default: fail("unknown argument \(a)")
            }
        }
    }
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(Data("error: \(msg)\n".utf8))
    exit(1)
}

func stamp() -> String {
    let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
    return f.string(from: Date())
}

func info(_ w: SCWindow) -> WindowInfo {
    WindowInfo(id: w.windowID,
               appName: w.owningApplication?.applicationName ?? "?",
               bundleID: w.owningApplication?.bundleIdentifier ?? "?",
               title: w.title ?? "",
               width: w.frame.width, height: w.frame.height)
}

func savePNG(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func stats(of image: CGImage) -> FrameStats {
    // Downsample to 160 px wide for speed.
    let w = 160, h = max(1, image.height * 160 / max(1, image.width))
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    let ok = pixels.withUnsafeMutableBytes { buf -> Bool in
        guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return ok ? FrameStats(rgbaPixels: pixels) : FrameStats(rgbaPixels: [])
}

func recognize(_ image: CGImage) throws -> [String] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["en-US"]
    request.usesLanguageCorrection = true
    try VNImageRequestHandler(cgImage: image).perform([request])
    let obs = (request.results ?? []).filter { ($0.topCandidates(1).first?.confidence ?? 0) > 0.3 }
    // Vision boxes have a bottom-left origin: sort top line first.
    return obs.sorted { $0.boundingBox.minY > $1.boundingBox.minY }
              .compactMap { $0.topCandidates(1).first?.string }
}

func capture(_ filter: SCContentFilter, _ config: SCStreamConfiguration) async throws -> CGImage {
    try await withCheckedThrowingContinuation { cont in
        SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
            if let image { cont.resume(returning: image) }
            else { cont.resume(throwing: error ?? NSError(domain: "subprobe", code: 1, userInfo: [NSLocalizedDescriptionKey: "no image"])) }
        }
    }
}

// MARK: - Run

let opts = Options(CommandLine.arguments)

if let path = opts.image {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("cannot read \(path)") }
    let s = stats(of: img)
    let crop = img.cropping(to: SubtitleRegion.bottomFraction(opts.region ?? 1.0 / 3.0, ofWidth: img.width, height: img.height)) ?? img
    let t = Date()
    let lines = try recognize(crop)
    do { // progress bar check (same detector Undertitle uses)
        let w = 400, h = crop.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        print("progress bar row in region:", ProgressBarDetector.barRow(rgba: px, width: w, height: h).map(String.init) ?? "none", "of", h)
    }
    print("\(img.width)x\(img.height), mean luma \(Int(s.meanLuma)), black: \(s.looksBlack), OCR \(Int(Date().timeIntervalSince(t) * 1000)) ms")
    print(lines.isEmpty ? "(no text in subtitle region)" : lines.joined(separator: "\n"))
    exit(0)
}

guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
    fail("""
    Screen Recording permission is not granted.
    Open System Settings → Privacy & Security → Screen & System Audio Recording,
    enable the app you ran this from (Terminal / iTerm / Claude), quit and reopen it, then run again.
    """)
}

let content: SCShareableContent
do {
    content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) // include full-screen apps on other Spaces
} catch {
    fail("could not list windows: \(error.localizedDescription)")
}

let windows = content.windows
if opts.list {
    for w in windows.map(info).sorted(by: { $0.appName < $1.appName }) where w.width >= 100 {
        let src = VideoSource.detect(w).map { "▶ \($0.name)" } ?? ""
        print(String(format: "%6u  %-14@ %-22@ %5.0fx%-5.0f %@  [%@]", w.id, src as NSString, w.appName as NSString,
                     w.width, w.height, w.title as NSString, w.bundleID as NSString))
    }
    print("\nKnown services: " + VideoSource.known.map(\.name).joined(separator: ", ") + ". Any other window: --app <name or title text>.")
    exit(0)
}

guard let match = WindowMatcher.bestMatch(in: windows.map(info), query: opts.app),
      let window = windows.first(where: { $0.windowID == match.window.id }) else {
    fail("no matching window found\(opts.app.map { " for '\($0)'" } ?? " (no known video app or tab: \(VideoSource.known.map(\.name).joined(separator: ", ")))"). Try --list, then --app.")
}

let w = match.window
let regionFraction = opts.region ?? match.source?.subtitleFraction ?? 1.0 / 3.0
print("[\(stamp())] capturing \(match.source?.name ?? "window") — \(w.appName) \"\(w.title)\" #\(w.id) \(Int(w.width))x\(Int(w.height)), OCR bottom \(Int(regionFraction * 100))%")

let scale = NSScreen.main?.backingScaleFactor ?? 2
var filter = SCContentFilter(desktopIndependentWindow: window)
let config = SCStreamConfiguration()
config.width = Int(window.frame.width * scale)
config.height = Int(window.frame.height * scale)
var consecutiveErrors = 0

/// The player window can go away (leaving full screen, closing PiP): find the best one again.
@MainActor func refind() async {
    guard let c = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false),
          let m = WindowMatcher.bestMatch(in: c.windows.map(info), query: opts.app),
          let win = c.windows.first(where: { $0.windowID == m.window.id }) else { return }
    filter = SCContentFilter(desktopIndependentWindow: win)
    config.width = Int(win.frame.width * scale)
    config.height = Int(win.frame.height * scale)
    print("[\(stamp())] switched to \(m.source?.name ?? "window") — \(m.window.appName) #\(m.window.id) \(Int(m.window.width))x\(Int(m.window.height))")
}
config.showsCursor = false

try? FileManager.default.createDirectory(at: opts.out, withIntermediateDirectories: true)

var detector = SubtitleChangeDetector()
var frames = 0, blackFrames = 0, subtitles = 0, savedFirst = false
let start = Date()

while opts.duration == 0 || Date().timeIntervalSince(start) < opts.duration {
    let tick = Date()
    do {
        let frame = try await capture(filter, config)
        consecutiveErrors = 0
        frames += 1
        // Judge DRM blanking on the area above the subtitles, so subtitle text doesn't count as picture.
        let above = CGRect(x: 0, y: 0, width: frame.width, height: Int(Double(frame.height) * (1 - regionFraction)))
        let s = stats(of: frame.cropping(to: above) ?? frame)
        if s.looksBlack { blackFrames += 1 }

        let rect = SubtitleRegion.bottomFraction(regionFraction, ofWidth: frame.width, height: frame.height)
        guard let crop = frame.cropping(to: rect) else { continue }

        if !savedFirst {
            savedFirst = true
            savePNG(frame, to: opts.out.appendingPathComponent("frame.png"))
            savePNG(crop, to: opts.out.appendingPathComponent("frame-subtitle-region.png"))
            print("[\(stamp())] saved \(opts.out.path)/frame.png  (\(frame.width)x\(frame.height), picture luma mean \(Int(s.meanLuma)), min \(s.minLuma), max \(s.maxLuma))\(s.looksBlack ? "  ⚠️ VIDEO IS BLANK (black/flat) — DRM hides the picture; subtitles may still be visible" : "")")
        }

        if let text = detector.feed(try recognize(crop)) {
            subtitles += 1
            let ms = Int(Date().timeIntervalSince(tick) * 1000)
            print("[\(stamp())] (\(ms) ms) \(text.replacingOccurrences(of: "\n", with: " / "))")
        }
    } catch {
        print("[\(stamp())] capture error: \(error.localizedDescription)")
        consecutiveErrors += 1
        if consecutiveErrors >= 3 { consecutiveErrors = 0; await refind() }
    }
    let wait = opts.interval - Date().timeIntervalSince(tick)
    if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
}

print("""

summary: \(frames) frames, \(blackFrames) black, \(subtitles) distinct subtitle lines.
verdict: \(frames == 0 ? "NO FRAMES CAPTURED" : subtitles > 0 ? "WORKS — text was read from the subtitle region\(blackFrames == frames ? " even though the video itself is blanked by DRM" : ""). Check the lines above are subtitles, not app UI." : blackFrames == frames ? "NO TEXT — the video is blanked by DRM and no subtitles appeared. Is it paused, or are subtitles off? (Subtitles are drawn on top and usually still readable.)" : "Frames are visible but no text was read: check subtitles are on and inside the OCR region (try --region 0.5).")
""")
