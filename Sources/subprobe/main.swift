import AppKit
import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import SubtitleCore
import UniformTypeIdentifiers
import Vision

// subprobe — feasibility test: can we read Prime Video subtitles from the screen?
//
//   subprobe --list                 list capturable windows
//   subprobe [--app QUERY] [--interval 0.5] [--duration 60] [--out DIR]
//
// Captures the matched window every interval, crops the bottom third, OCRs it
// (Vision, accurate, en-US) and prints each new subtitle with a timestamp.
// Saves the first full frame and its crop as PNGs and reports if the frame is black (DRM).

struct Options {
    var list = false
    var image: String?
    var app: String?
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
            case "--interval": interval = Double(it.next() ?? "") ?? interval
            case "--duration": duration = Double(it.next() ?? "") ?? duration
            case "--out": out = URL(fileURLWithPath: it.next() ?? out.path)
            case "-h", "--help":
                print("usage: subprobe [--list] [--image PNG (OCR a saved frame, no capture)] [--app QUERY] [--interval SEC] [--duration SEC (0 = forever)] [--out DIR]")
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
    let crop = img.cropping(to: SubtitleRegion.bottomFraction(1.0 / 3.0, ofWidth: img.width, height: img.height)) ?? img
    let t = Date()
    let lines = try recognize(crop)
    print("\(img.width)x\(img.height), mean luma \(Int(s.meanLuma)), black: \(s.looksBlack), OCR \(Int(Date().timeIntervalSince(t) * 1000)) ms")
    print(lines.isEmpty ? "(no text in bottom third)" : lines.joined(separator: "\n"))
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
    content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
} catch {
    fail("could not list windows: \(error.localizedDescription)")
}

let windows = content.windows
if opts.list {
    for w in windows.map(info).sorted(by: { $0.appName < $1.appName }) where w.width >= 100 {
        print(String(format: "%6u  %-24@ %5.0fx%-5.0f %@  [%@]", w.id, w.appName as NSString, w.width, w.height,
                     w.title as NSString, w.bundleID as NSString))
    }
    exit(0)
}

guard let match = WindowMatcher.bestMatch(in: windows.map(info), query: opts.app),
      let window = windows.first(where: { $0.windowID == match.id }) else {
    fail("no matching window found\(opts.app.map { " for '\($0)'" } ?? " (Prime Video app or a 'Prime Video' browser tab)"). Try --list.")
}

print("[\(stamp())] capturing window \(match.id): \(match.appName) — \"\(match.title)\" \(Int(match.width))x\(Int(match.height))")

let scale = NSScreen.main?.backingScaleFactor ?? 2
let filter = SCContentFilter(desktopIndependentWindow: window)
let config = SCStreamConfiguration()
config.width = Int(window.frame.width * scale)
config.height = Int(window.frame.height * scale)
config.showsCursor = false

try? FileManager.default.createDirectory(at: opts.out, withIntermediateDirectories: true)

var detector = SubtitleChangeDetector()
var frames = 0, blackFrames = 0, subtitles = 0, savedFirst = false
let start = Date()

while opts.duration == 0 || Date().timeIntervalSince(start) < opts.duration {
    let tick = Date()
    do {
        let frame = try await capture(filter, config)
        frames += 1
        let s = stats(of: frame)
        if s.looksBlack { blackFrames += 1 }

        let rect = SubtitleRegion.bottomFraction(1.0 / 3.0, ofWidth: frame.width, height: frame.height)
        guard let crop = frame.cropping(to: rect) else { continue }

        if !savedFirst {
            savedFirst = true
            savePNG(frame, to: opts.out.appendingPathComponent("frame.png"))
            savePNG(crop, to: opts.out.appendingPathComponent("frame-bottom-third.png"))
            print("[\(stamp())] saved \(opts.out.path)/frame.png  (\(frame.width)x\(frame.height), mean luma \(Int(s.meanLuma)), max \(s.maxLuma))\(s.looksBlack ? "  ⚠️ FRAME IS BLACK — likely DRM-protected" : "")")
        }

        if let text = detector.feed(try recognize(crop)) {
            subtitles += 1
            let ms = Int(Date().timeIntervalSince(tick) * 1000)
            print("[\(stamp())] (\(ms) ms) \(text.replacingOccurrences(of: "\n", with: " / "))")
        }
    } catch {
        print("[\(stamp())] capture error: \(error.localizedDescription)")
    }
    let wait = opts.interval - Date().timeIntervalSince(tick)
    if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
}

print("""

summary: \(frames) frames, \(blackFrames) black, \(subtitles) distinct subtitle lines.
verdict: \(frames == 0 ? "NO FRAMES CAPTURED" : blackFrames == frames ? "BLOCKED — every frame was black (DRM). Screen capture approach won't work as-is." : subtitles > 0 ? "WORKS — subtitles were read from the screen." : "Frames are visible but no text was read: check subtitles are on and in the bottom third.")
""")
