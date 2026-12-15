import Foundation

enum WebShared {
    static let appGroup = "group.app.undertitle.web.mga42"
    static let targetKey = "targetLanguage"

    /// Diagnostics from the extension, kept small, in the shared folder (readable from the Mac with devicectl).
    static func appendLog(_ line: String) {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return }
        let url = dir.appendingPathComponent("web.log")
        let stamp = ISO8601DateFormatter().string(from: Date())
        let data = Data("\(stamp) \(line)\n".utf8)
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           (attrs[.size] as? Int ?? 0) > 400_000 { try? FileManager.default.removeItem(at: url) }
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: url) }
    }
}
