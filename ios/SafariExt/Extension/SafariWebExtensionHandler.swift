import Foundation
import SafariServices
import Translation

/// Receives "translate this subtitle" messages from the extension's JavaScript and answers with
/// Apple's on-device translation (the language pack must be downloaded in the Undertitle Web app first).
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let text = message["text"] as? String ?? ""
        WebShared.appendLog("handler got \(message["type"] as? String ?? "?")")
        if message["type"] as? String == "log" {
            WebShared.appendLog(text)
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: ["ok": true]]
            context.completeRequest(returningItems: [response], completionHandler: nil)
            return
        }
        let target = (message["target"] as? String)
            ?? UserDefaults(suiteName: WebShared.appGroup)?.string(forKey: WebShared.targetKey) ?? "zh"
        Task {
            var reply: [String: Any]
            do {
                reply = ["translation": try await withTimeout(6) { try await WebTranslator.shared.translate(text, target: target) }]
            } catch {
                reply = ["error": "translation failed (\(target)): \(error.localizedDescription)"]
                WebShared.appendLog("translate error: \(error)")
            }
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: reply]
            context.completeRequest(returningItems: [response], completionHandler: nil)
        }
    }
}

actor WebTranslator {
    static let shared = WebTranslator()
    private var session: TranslationSession?
    private var sessionTarget = ""

    func translate(_ text: String, target: String) async throws -> String {
        if session == nil || sessionTarget != target {
            session = TranslationSession(installedSource: Locale.Language(identifier: "en"),
                                         target: Locale.Language(identifier: target))
            sessionTarget = target
        }
        return try await session!.translate(text).targetText
    }
}

struct TimeoutError: LocalizedError {
    var errorDescription: String? { "language not downloaded — open the Undertitle Web app, pick this language, tap Download" }
}

func withTimeout<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { g in
        g.addTask { try await work() }
        g.addTask { try await Task.sleep(for: .seconds(seconds)); throw TimeoutError() }
        let r = try await g.next()!
        g.cancelAll()
        return r
    }
}
