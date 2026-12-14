import CoreGraphics
import Foundation

/// A capturable window, reduced to what matching needs (decoupled from ScreenCaptureKit for testing).
public struct WindowInfo: Equatable, Sendable {
    public var id: UInt32
    public var appName: String
    public var bundleID: String
    public var title: String
    public var width: Double
    public var height: Double

    public init(id: UInt32, appName: String, bundleID: String, title: String, width: Double, height: Double) {
        self.id = id; self.appName = appName; self.bundleID = bundleID
        self.title = title; self.width = width; self.height = height
    }

    var area: Double { width * height }
}

public enum WindowMatcher {
    /// Known bundle IDs of the native Prime Video app on macOS.
    public static let primeVideoBundleIDs: Set<String> = ["com.amazon.aiv.AIVApp"]
    static let minimumSide: Double = 200

    /// Picks the largest window matching `query` (app name or title, case-insensitive),
    /// or, with no query, the native Prime Video app, else any window titled "Prime Video".
    public static func bestMatch(in windows: [WindowInfo], query: String?) -> WindowInfo? {
        let usable = windows.filter { $0.width >= minimumSide && $0.height >= minimumSide }
        let candidates: [WindowInfo]
        if let q = query?.lowercased(), !q.isEmpty {
            candidates = usable.filter {
                $0.appName.lowercased().contains(q) || $0.title.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
            }
        } else {
            let native = usable.filter {
                primeVideoBundleIDs.contains($0.bundleID) || $0.appName.lowercased() == "prime video"
            }
            candidates = native.isEmpty ? usable.filter { $0.title.lowercased().contains("prime video") } : native
        }
        return candidates.max { $0.area < $1.area }
    }
}

public enum SubtitleRegion {
    /// Rect (top-left origin, as in CGImage cropping) covering the bottom `fraction` of an image.
    public static func bottomFraction(_ fraction: Double, ofWidth width: Int, height: Int) -> CGRect {
        let h = (Double(height) * fraction).rounded()
        return CGRect(x: 0, y: Double(height) - h, width: Double(width), height: h)
    }
}

/// Brightness summary of a frame, used to detect DRM-blacked-out captures.
public struct FrameStats: Equatable, Sendable {
    public var meanLuma: Double
    public var maxLuma: UInt8

    public init(rgbaPixels p: [UInt8]) {
        var sum = 0.0, maxL: UInt8 = 0, n = 0
        var i = 0
        while i + 2 < p.count {
            let l = 0.299 * Double(p[i]) + 0.587 * Double(p[i + 1]) + 0.114 * Double(p[i + 2])
            sum += l; maxL = max(maxL, UInt8(min(255, l.rounded()))); n += 1
            i += 4
        }
        meanLuma = n == 0 ? 0 : sum / Double(n)
        maxLuma = maxL
    }

    /// True if essentially every pixel is (near) black.
    public var looksBlack: Bool { maxLuma < 16 }
}

/// Turns a stream of OCR results into "new subtitle" events, ignoring OCR jitter.
public struct SubtitleChangeDetector: Sendable {
    private var lastKey: String?

    public init() {}

    /// Returns the subtitle text if it differs from the previous one, else nil.
    public mutating func feed(_ lines: [String]) -> String? {
        let cleaned = lines
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { lastKey = nil; return nil }
        let key = Self.normalize(cleaned.joined(separator: " "))
        guard key != lastKey else { return nil }
        lastKey = key
        return cleaned.joined(separator: "\n")
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }
    }
}
