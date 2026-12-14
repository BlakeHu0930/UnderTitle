import CoreGraphics
import Foundation

// MARK: - OCR cleanup

/// Turns raw OCR lines of one subtitle into a clean sentence for translation.
public enum SubtitleCleaner {
    /// `english`: apply English-only OCR fixes (lowercase l read for capital I).
    /// `keepSoundCaptions`: keep "[DOG WHIMPERING]"-style captions (so they get translated) instead of dropping them.
    public static func clean(_ lines: [String], english: Bool = true, keepSoundCaptions: Bool = false) -> String {
        var s = lines.map { line in
            // Speaker labels at line start: "BOY:", "MR. ARGENT:".
            line.replacingOccurrences(of: #"^\s*[A-Z][A-Z .'’-]*[A-Z]:\s*"#, with: "", options: .regularExpression)
        }.joined(separator: " ")

        // Sound captions: "[GRUNTS]", "(LAUGHS)", plus a stray bracket OCR sometimes adds.
        if keepSoundCaptions {
            s = s.replacingOccurrences(of: #"(\[[^\]]*\])[)\]]?"#, with: " $1 ", options: .regularExpression)
        } else {
            s = s.replacingOccurrences(of: #"\[[^\]]*\][)\]]?"#, with: " ", options: .regularExpression)
            s = s.replacingOccurrences(of: #"\([A-Z][A-Z ,'’-]*\)"#, with: " ", options: .regularExpression)
        }

        // OCR reads capital I as lowercase l: "l've", "l am".
        if english {
            s = s.replacingOccurrences(of: #"(?<![A-Za-z])l(?=['’](ve|m|ll|d)\b)"#, with: "I", options: .regularExpression)
            s = s.replacingOccurrences(of: #"(?<![A-Za-z'’])l(?![A-Za-z'’])"#, with: "I", options: .regularExpression)
        }

        // Two cues merged without a space: "you know.Uh-huh."
        s = s.replacingOccurrences(of: #"([a-z][.!?])([A-Z])"#, with: "$1 $2", options: .regularExpression)

        return s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

// MARK: - Cache

/// Small LRU cache of translations, keyed by normalized source text.
public struct TranslationCache: Sendable {
    private var store: [String: String] = [:]
    private var order: [String] = []
    public let capacity: Int

    public init(capacity: Int = 500) { self.capacity = capacity }

    /// Key for a translation of `text` into `target`, so switching languages never shows a stale translation.
    public static func key(_ text: String, to target: String) -> String { "\(target)|\(text)" }

    static func key(_ s: String) -> String {
        s.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public subscript(_ text: String) -> String? {
        mutating get {
            let k = Self.key(text)
            guard let v = store[k] else { return nil }
            order.removeAll { $0 == k }; order.append(k)
            return v
        }
    }

    public mutating func insert(_ text: String, _ translation: String) {
        let k = Self.key(text)
        if store[k] == nil, store.count >= capacity, let oldest = order.first {
            store[oldest] = nil; order.removeFirst()
        }
        store[k] = translation
        order.removeAll { $0 == k }; order.append(k)
    }
}

// MARK: - OpenAI-compatible chat API (DeepSeek, OpenAI, Qwen, Moonshot, local servers…)

public struct ChatAPIConfig: Equatable, Sendable {
    public var baseURL: URL
    public var model: String
    public var apiKey: String

    public init(baseURL: URL, model: String, apiKey: String) {
        self.baseURL = baseURL; self.model = model; self.apiKey = apiKey
    }

    public static let deepSeek = (baseURL: URL(string: "https://api.deepseek.com")!, model: "deepseek-chat")
}

public enum ChatTranslationError: Error, Equatable, LocalizedError {
    case api(String)
    case badResponse

    public var errorDescription: String? {
        switch self {
        case .api(let m): return m
        case .badResponse: return "Unexpected reply from the translation API"
        }
    }
}

public enum ChatTranslationRequest {
    public static func make(text: String, context: [String], targetLanguage: String, config: ChatAPIConfig) throws -> URLRequest {
        var system = """
        You translate TV and movie subtitles into natural, colloquial \(targetLanguage). \
        Keep it short enough to read at a glance. Reply with the translation only, no notes or quotes.
        """
        if !context.isEmpty {
            system += "\nPrevious subtitles, for context only (do not translate them):\n" + context.map { "- \($0)" }.joined(separator: "\n")
        }
        let body: [String: Any] = [
            "model": config.model,
            "messages": [["role": "system", "content": system], ["role": "user", "content": text]],
            "temperature": 1.3,
            "stream": false,
        ]
        var req = URLRequest(url: config.baseURL.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }

    public static func parse(_ data: Data) throws -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ChatTranslationError.badResponse }
        if let err = obj["error"] as? [String: Any] {
            throw ChatTranslationError.api(err["message"] as? String ?? "API error")
        }
        guard let choices = obj["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any],
              let content = msg["content"] as? String else { throw ChatTranslationError.badResponse }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Overlay placement

public enum OverlayLayout {
    /// Where to put the translation band, in global top-left screen coordinates.
    /// - window: player window frame (top-left origin, as ScreenCaptureKit reports it).
    /// - textBox: union of the OCR boxes, normalized within the OCR region, bottom-left origin (Vision's convention).
    /// Goes just below the subtitles, or just above them if it would leave the window.
    public static func frame(window: CGRect, regionFraction: Double, textBox: CGRect,
                             overlayHeight: Double, gap: Double = 6) -> CGRect {
        let regionHeight = window.height * regionFraction
        let regionTop = window.height - regionHeight
        let textTop = regionTop + (1 - textBox.maxY) * regionHeight
        let textBottom = regionTop + (1 - textBox.minY) * regionHeight
        var y = textBottom + gap
        if y + overlayHeight > window.height { y = textTop - gap - overlayHeight }
        return CGRect(x: window.minX, y: window.minY + y, width: window.width, height: overlayHeight)
    }

    /// Font size that follows the video: 36 pt on a 1440 pt-tall full screen, smaller in a small window.
    public static func autoFontSize(windowHeight: Double) -> Double {
        min(72, max(16, (windowHeight * 0.025).rounded()))
    }

    /// Converts a global top-left rect to AppKit's bottom-left screen coordinates.
    public static func appKitFrame(_ r: CGRect, primaryScreenHeight: Double) -> CGRect {
        CGRect(x: r.minX, y: primaryScreenHeight - r.maxY, width: r.width, height: r.height)
    }
}

// MARK: - Languages

/// A language as both Vision (OCR) and Translation describe it, reduced to what matching needs.
public struct LangID: Equatable, Sendable {
    public var identifier: String
    public var code: String
    public var script: String?
    public init(_ identifier: String, code: String, script: String?) {
        self.identifier = identifier; self.code = code; self.script = script
    }
}

public enum LanguageMatching {
    /// The Vision recognition language to use for subtitles in `lang`, or nil if Vision can't read it.
    public static func ocrIdentifier(for lang: LangID, among vision: [LangID]) -> String? {
        vision.first { $0.code == lang.code && ($0.script == nil || lang.script == nil || $0.script == lang.script) }?.identifier
    }
}

// MARK: - Player UI filter

/// One OCR'd line and its box (normalized, bottom-left origin, as Vision reports it).
public struct OCRLine: Equatable, Sendable {
    public var text: String
    public var box: CGRect
    public init(text: String, box: CGRect) { self.text = text; self.box = box }
}

/// Separates subtitles from player controls that show up in the same area when the mouse moves
/// (timecodes, X-Ray panels, titles at the edges). Subtitles are centered; controls are not.
public enum SubtitleFilter {
    static let maxCenterOffset = 0.15
    /// Subtitle text is at least ~2% of the window height; player UI text (cast names, menus) is smaller.
    static let minLineHeightOfWindow = 0.018

    /// `regionFraction`: how much of the window the OCR region covers (boxes are relative to that region).
    /// `barY`: the player's progress bar, if visible (normalized, bottom-left origin). Anything below it is
    /// player UI (song titles, cast names, time), never subtitles.
    public static func subtitleLines(_ lines: [OCRLine], regionFraction: Double = 1.0 / 3.0, barY: Double? = nil) -> [OCRLine] {
        lines.filter { l in
            (barY.map { l.box.minY > $0 } ?? true)
                && abs(l.box.midX - 0.5) <= maxCenterOffset
                && l.box.height * regionFraction >= minLineHeightOfWindow
                && !isOnlyTimecodes(l.text)
        }
    }

    static func isOnlyTimecodes(_ s: String) -> Bool {
        let stripped = s.replacingOccurrences(of: #"[-~]?\d{1,2}:\d{2}(:\d{2})?"#, with: "", options: .regularExpression)
        return stripped.trimmingCharacters(in: CharacterSet(charactersIn: " /|-~")).isEmpty
    }
}

// MARK: - Progress bar

/// Finds the player's progress bar: a thin (≤ 8 px) horizontal band of non-black pixels spanning almost the
/// whole width. Works because DRM-protected video captures as black, so the controls stand out.
public enum ProgressBarDetector {
    static let minCoverage = 0.85
    static let minLuma = 35
    static let maxThickness = 8

    /// Row index (top-left origin) of the middle of the topmost bar, or nil.
    public static func barRow(rgba p: [UInt8], width: Int, height: Int) -> Int? {
        guard width > 0, height > 0, p.count >= width * height * 4 else { return nil }
        func isBarRow(_ y: Int) -> Bool {
            var lit = 0
            var x = 0
            while x < width {
                let i = (y * width + x) * 4
                let l = (299 * Int(p[i]) + 587 * Int(p[i + 1]) + 114 * Int(p[i + 2])) / 1000
                if l >= minLuma { lit += 1 }
                x += 1
            }
            return Double(lit) >= Double(width) * minCoverage
        }
        // Topmost bar wins: everything below the progress bar is player UI.
        var y = 0
        while y < height {
            if isBarRow(y) {
                var bottom = y
                while bottom + 1 < height && isBarRow(bottom + 1) { bottom += 1 }
                if bottom - y + 1 <= maxThickness { return (y + bottom) / 2 }
                y = bottom + 1
            } else {
                y += 1
            }
        }
        return nil
    }
}
