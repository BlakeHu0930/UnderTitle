import Foundation

/// Shared between the iPhone app and its screen-broadcast extension (through an App Group folder).
enum Shared {
    static let appGroup = "group.app.undertitle.probe.mga42"
    static let extensionBundleID = "app.undertitle.probe.mga42.broadcast"

    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) }
    static var logURL: URL? { folder?.appendingPathComponent("probe.log") }
    static var frameURL: URL? { folder?.appendingPathComponent("frame.jpg") }
    static var statusURL: URL? { folder?.appendingPathComponent("status.json") }

    static func append(_ line: String) {
        guard let url = logURL else { return }
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let data = Data("\(f.string(from: Date())) \(line)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: url) }
    }
}

struct ProbeStatus: Codable {
    var running = false
    var frames = 0
    var blankFrames = 0
    var subtitles = 0
    var lastText = ""
    var lastOCRMillis = 0
    var meanLuma = 0
    var updated = Date()
}
