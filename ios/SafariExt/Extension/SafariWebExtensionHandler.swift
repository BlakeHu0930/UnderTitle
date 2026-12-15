import Foundation
import NaturalLanguage
import SafariServices
import Translation

/// Receives "translate this subtitle" messages from the extension's JavaScript and answers with
/// Apple's on-device translation. The subtitle's language comes from the video's track when the site
/// says it, otherwise it's detected from the surrounding lines. Language packs are downloaded in the app.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let text = message["text"] as? String ?? ""
        if message["type"] as? String == "log" {
            WebShared.appendLog(text)
            reply(context, ["ok": true])
            return
        }
        if message["type"] as? String == "statuses" {
            let src = message["source"] as? String ?? "en"
            let targets = message["targets"] as? [String] ?? []
            Task {
                var out: [String: String] = [:]
                let a = LanguageAvailability()
                for t in targets {
                    out[t] = PackStatus.name(await a.status(from: Locale.Language(identifier: src), to: Locale.Language(identifier: t)))
                }
                reply(context, ["statuses": out])
            }
            return
        }
        if message["type"] as? String == "status" {
            let src = message["source"] as? String ?? "en", tgt = message["target"] as? String ?? "zh"
            Task {
                let st = await LanguageAvailability().status(from: Locale.Language(identifier: src), to: Locale.Language(identifier: tgt))
                reply(context, ["status": PackStatus.name(st)])
            }
            return
        }
        let target = (message["target"] as? String)
            ?? UserDefaults(suiteName: WebShared.appGroup)?.string(forKey: WebShared.targetKey) ?? "zh"
        let given = message["source"] as? String ?? ""
        let source = given.isEmpty ? LanguageGuess.guess(text: text, context: message["context"] as? String ?? "") : given
        Task {
            if LanguageGuess.same(source, target) { reply(context, ["same": true, "source": source]); return }
            let st = await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
            if st != .installed {
                reply(context, ["missing": PackStatus.name(st), "source": source,
                                "error": "\(LanguageGuess.name(source)) → \(LanguageGuess.name(target)) not downloaded"])
                return
            }
            do {
                let out = try await withTimeout(6) { try await WebTranslator.shared.translate(text, source: source, target: target) }
                reply(context, ["translation": out, "source": source])
            } catch {
                reply(context, ["error": "\(LanguageGuess.name(source)) → \(LanguageGuess.name(target)): \(error.localizedDescription)"])
            }
        }
    }

    private func reply(_ context: NSExtensionContext, _ body: [String: Any]) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: body]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}

enum LanguageGuess {
    /// Detect the subtitle language; the surrounding lines make short lines ("OK.") reliable.
    static func guess(text: String, context: String) -> String {
        let r = NLLanguageRecognizer()
        r.processString(context.count > text.count ? context : text)
        switch r.dominantLanguage {
        case .simplifiedChinese?: return "zh"
        case .traditionalChinese?: return "zh-Hant"
        case let l?: return l.rawValue
        case nil: return "en"
        }
    }

    static func same(_ a: String, _ b: String) -> Bool { a.lowercased() == b.lowercased() }

    static func name(_ code: String) -> String { Locale.current.localizedString(forIdentifier: code) ?? code }
}

actor WebTranslator {
    static let shared = WebTranslator()
    private var session: TranslationSession?
    private var pair = ""

    func translate(_ text: String, source: String, target: String) async throws -> String {
        if session == nil || pair != "\(source)>\(target)" {
            session = TranslationSession(installedSource: Locale.Language(identifier: source),
                                         target: Locale.Language(identifier: target))
            pair = "\(source)>\(target)"
        }
        return try await session!.translate(text).targetText
    }
}

struct TimeoutError: LocalizedError {
    var errorDescription: String? { "language pack not downloaded — open the Undertitle Web app, choose these languages, tap Download" }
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

enum PackStatus {
    static func name(_ s: LanguageAvailability.Status) -> String {
        switch s {
        case .installed: return "installed"
        case .supported: return "supported"
        case .unsupported: return "unsupported"
        @unknown default: return "unknown"
        }
    }
}
