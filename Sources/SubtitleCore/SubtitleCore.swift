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

/// A video service or player app we know how to find on screen.
public struct VideoSource: Equatable, Sendable {
    public var name: String
    /// Bundle IDs of native Mac apps for this source.
    public var bundleIDs: Set<String>
    /// Substrings of a browser tab / window title that identify this source.
    public var titleKeywords: [String]
    /// Fraction of the window height, from the bottom, where subtitles appear.
    public var subtitleFraction: Double
    /// Auto-detect rank of a native match: higher wins over larger windows of lower rank.
    public var priority: Int

    public init(name: String, bundleIDs: Set<String> = [], titleKeywords: [String] = [],
                subtitleFraction: Double = 1.0 / 3.0, priority: Int = 2) {
        self.name = name; self.bundleIDs = bundleIDs
        self.titleKeywords = titleKeywords; self.subtitleFraction = subtitleFraction; self.priority = priority
    }

    /// Native app windows match by bundle ID; browser windows by title.
    public func nativeMatch(_ w: WindowInfo) -> Bool { bundleIDs.contains(w.bundleID) }
    public func titleMatch(_ w: WindowInfo) -> Bool {
        let t = w.title.lowercased()
        if Self.nonPlayerTitles.contains(where: { t.contains($0) }) { return false }
        return titleKeywords.contains { t.contains($0.lowercased()) }
    }

    /// Pages that mention a service but don't play it (seen live: an App Store tab in Edge).
    static let nonPlayerTitles = ["app store", "download", "help center", "sign in"]

    public static let known: [VideoSource] = [
        // macOS system PiP window: when a video is popped out, the app's own window no longer shows it.
        VideoSource(name: "Picture in Picture", bundleIDs: ["com.apple.PIPAgent"], priority: 3),
        VideoSource(name: "Prime Video", bundleIDs: ["com.amazon.aiv.AIVApp"], titleKeywords: ["Prime Video"]),
        VideoSource(name: "Netflix", titleKeywords: ["Netflix"]),
        VideoSource(name: "Disney+", bundleIDs: ["com.disney.disneyplus"], titleKeywords: ["Disney+"]),
        VideoSource(name: "Apple TV", bundleIDs: ["com.apple.TV"], titleKeywords: ["Apple TV+"]),
        VideoSource(name: "HBO Max", titleKeywords: ["HBO Max", "| Max"]),
        VideoSource(name: "Hulu", titleKeywords: ["Hulu"]),
        VideoSource(name: "YouTube", titleKeywords: ["- YouTube"]),
        VideoSource(name: "VLC", bundleIDs: ["org.videolan.vlc"]),
        VideoSource(name: "IINA", bundleIDs: ["com.colliderli.iina"]),
        VideoSource(name: "Infuse", bundleIDs: ["com.firecore.infuse"]),
        VideoSource(name: "QuickTime Player", bundleIDs: ["com.apple.QuickTimePlayerX"]),
    ]

    /// The known source a window belongs to, if any (native app match wins).
    public static func detect(_ w: WindowInfo) -> VideoSource? {
        known.first { $0.nativeMatch(w) } ?? known.first { $0.titleMatch(w) }
    }
}

public struct WindowMatch: Equatable, Sendable {
    public var window: WindowInfo
    public var source: VideoSource?
}

public enum WindowMatcher {
    static let minimumSide: Double = 200

    /// Picks the window to capture.
    /// - No query: the largest window of any known video source, native apps before browser tabs.
    /// - Query naming a known source ("netflix"): that source's windows.
    /// - Any other query: windows whose app name, bundle ID or title contains it.
    public static func bestMatch(in windows: [WindowInfo], query: String?) -> WindowMatch? {
        let usable = windows.filter { $0.width >= minimumSide && $0.height >= minimumSide }
        let q = query?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""

        let sources: [VideoSource]
        if q.isEmpty {
            sources = VideoSource.known
        } else if let named = VideoSource.known.first(where: { $0.name.lowercased() == q || $0.name.lowercased().hasPrefix(q) }) {
            sources = [named]
        } else {
            let hits = usable.filter {
                $0.appName.lowercased().contains(q) || $0.title.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
            }
            return hits.max { $0.area < $1.area }.map { WindowMatch(window: $0, source: VideoSource.detect($0)) }
        }

        // Rank: PiP (3) beats native app match (2) beats browser title match (1); then larger window.
        func rank(_ w: WindowInfo) -> (Int, VideoSource)? {
            if let s = sources.first(where: { $0.nativeMatch(w) }) { return (s.priority, s) }
            if let s = sources.first(where: { $0.titleMatch(w) }) { return (1, s) }
            return nil
        }
        let ranked = usable.compactMap { w in rank(w).map { (w, $0.0, $0.1) } }
        guard let best = ranked.max(by: { ($0.1, $0.0.area) < ($1.1, $1.0.area) }) else { return nil }
        return WindowMatch(window: best.0, source: best.2)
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
    public var minLuma: UInt8

    public init(rgbaPixels p: [UInt8]) {
        var sum = 0.0, maxL: UInt8 = 0, minL: UInt8 = 255, n = 0
        var i = 0
        while i + 3 < p.count {
            if p[i + 3] < 128 { i += 4; continue } // skip transparent pixels (window corners)
            let l = 0.299 * Double(p[i]) + 0.587 * Double(p[i + 1]) + 0.114 * Double(p[i + 2])
            let b = UInt8(min(255, l.rounded()))
            sum += l; maxL = max(maxL, b); minL = min(minL, b); n += 1
            i += 4
        }
        meanLuma = n == 0 ? 0 : sum / Double(n)
        maxLuma = maxL
        minLuma = n == 0 ? 0 : minL
    }

    /// True if the frame is (near) black or one flat colour — what DRM-protected video captures as.
    public var looksBlack: Bool { maxLuma < 16 || Double(maxLuma) - meanLuma < 12 }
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
