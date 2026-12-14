import Foundation
import Security
import SubtitleCore
import Translation

protocol SubtitleTranslator {
    func translate(_ text: String, context: [String]) async throws -> String
}

/// Apple's on-device Translation framework: free, offline, any pair Apple supports
/// (the language packs must be downloaded once).
final class AppleTranslator: SubtitleTranslator {
    let source: Locale.Language
    let target: Locale.Language
    private var session: TranslationSession?

    init(source: Locale.Language, target: Locale.Language) { self.source = source; self.target = target }

    static func status(_ source: Locale.Language, _ target: Locale.Language) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: source, to: target)
    }

    func translate(_ text: String, context: [String]) async throws -> String {
        if session == nil {
            guard await Self.status(source, target) == .installed else { throw TranslatorError.languageNotInstalled }
            session = TranslationSession(installedSource: source, target: target)
        }
        return try await session!.translate(text).targetText
    }
}

/// Any OpenAI-compatible chat API: DeepSeek by default, or OpenAI, Qwen, Moonshot, a local server…
final class ChatAPITranslator: SubtitleTranslator {
    let config: ChatAPIConfig
    let targetName: String
    init(config: ChatAPIConfig, targetName: String) { self.config = config; self.targetName = targetName }

    func translate(_ text: String, context: [String]) async throws -> String {
        let req = try ChatTranslationRequest.make(text: text, context: context, targetLanguage: targetName, config: config)
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400,
           (try? ChatTranslationRequest.parse(data)) == nil {
            throw ChatTranslationError.api("HTTP \(http.statusCode)")
        }
        return try ChatTranslationRequest.parse(data)
    }
}

enum TranslatorError: LocalizedError {
    case languageNotInstalled
    case missingAPIKey

    var errorDescription: String? {
        switch self {
        case .languageNotInstalled: return "The languages aren't downloaded for Apple Translation yet. Open Settings → Download."
        case .missingAPIKey: return "Add your API key in Settings."
        }
    }
}

/// Stores the API key in the macOS Keychain (never in UserDefaults or on disk in plain text).
enum Keychain {
    static let service = "Undertitle"

    static func read(_ account: String, service: String = Keychain.service) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func write(_ account: String, _ value: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        guard !value.isEmpty else { return }
        var add = q; add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}
