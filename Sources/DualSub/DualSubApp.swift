import AppKit
import SubtitleCore
import SwiftUI
import Translation
import Vision

@main
struct DualSubApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.isRunning ? "captions.bubble.fill" : "captions.bubble")
        }
        Settings { SettingsView(model: model) }
    }
}

enum Provider: String, CaseIterable, Identifiable {
    case apple, chatAPI
    var id: String { rawValue }
    var title: String { self == .apple ? "Apple Translation (free, on-device)" : "DeepSeek / OpenAI-compatible API" }
}

@MainActor @Observable
final class AppModel {
    var isRunning = false
    var status = "Stopped"
    var lastOriginal = ""
    var lastTranslation = ""
    var appleLanguageStatus: LanguageAvailability.Status?
    /// Languages Apple Translation supports, and the subset Vision can also read (possible subtitle languages).
    var targetOptions: [Locale.Language] = []
    var sourceOptions: [Locale.Language] = []

    // Settings, persisted in UserDefaults (the API key goes to the Keychain instead).
    var provider: Provider { didSet { save() } }
    var apiBaseURL: String { didSet { save() } }
    var apiModel: String { didSet { save() } }
    var fontSize: Double { didSet { save() } }
    var showOriginal: Bool { didSet { save() } }
    var sourceLanguage: String { didSet { save(); languagesChanged() } }
    var targetLanguage: String { didSet { save(); languagesChanged() } }
    @ObservationIgnored var ocrLanguage = "en-US"
    var appQuery: String { didSet { save() } }
    var translateSoundCaptions: Bool { didSet { save() } }
    /// Font follows the video size unless the user picks a fixed size.
    var autoFontSize: Bool { didSet { save() } }
    let interval = 0.4

    var apiKey: String {
        get { Keychain.read("api-key") ?? "" }
        set { Keychain.write("api-key", newValue) }
    }

    @ObservationIgnored private lazy var engine = SubtitleEngine(model: self)
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        provider = Provider(rawValue: defaults.string(forKey: "provider") ?? "") ?? .apple
        apiBaseURL = defaults.string(forKey: "apiBaseURL") ?? ChatAPIConfig.deepSeek.baseURL.absoluteString
        apiModel = defaults.string(forKey: "apiModel") ?? ChatAPIConfig.deepSeek.model
        fontSize = defaults.object(forKey: "overlayFontSize") as? Double ?? 36
        translateSoundCaptions = defaults.object(forKey: "translateSoundCaptions") as? Bool ?? true
        autoFontSize = defaults.object(forKey: "autoFontSize") as? Bool ?? true
        showOriginal = defaults.bool(forKey: "showOriginal")
        sourceLanguage = defaults.string(forKey: "sourceLanguage") ?? "en"
        targetLanguage = defaults.string(forKey: "targetLanguage") ?? "zh"
        appQuery = defaults.string(forKey: "appQuery") ?? ""
        Task { await loadLanguages(); await refreshAppleStatus() }
        if CommandLine.arguments.contains("--start") { Task { self.start() } }
    }

    private func save() {
        defaults.set(provider.rawValue, forKey: "provider")
        defaults.set(apiBaseURL, forKey: "apiBaseURL")
        defaults.set(apiModel, forKey: "apiModel")
        defaults.set(fontSize, forKey: "overlayFontSize")
        defaults.set(translateSoundCaptions, forKey: "translateSoundCaptions")
        defaults.set(autoFontSize, forKey: "autoFontSize")
        defaults.set(showOriginal, forKey: "showOriginal")
        defaults.set(sourceLanguage, forKey: "sourceLanguage")
        defaults.set(targetLanguage, forKey: "targetLanguage")
        defaults.set(appQuery, forKey: "appQuery")
    }

    var source: Locale.Language { Locale.Language(identifier: sourceLanguage) }
    var target: Locale.Language { Locale.Language(identifier: targetLanguage) }

    func refreshAppleStatus() async { appleLanguageStatus = await AppleTranslator.status(source, target) }

    /// Name of a language in the user's own language, e.g. "Chinese, Simplified" / "中文（简体）".
    static func displayName(_ lang: Locale.Language) -> String {
        Locale.current.localizedString(forIdentifier: lang.maximalIdentifier) ?? lang.minimalIdentifier
    }

    static func langID(_ l: Locale.Language, id: String? = nil) -> LangID {
        LangID(id ?? l.minimalIdentifier, code: l.languageCode?.identifier ?? "", script: l.script?.identifier)
    }

    func loadLanguages() async {
        let all = await LanguageAvailability().supportedLanguages
        let vision = ((try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? ["en-US"])
            .map { Self.langID(Locale.Language(identifier: $0), id: $0) }
        let sorted = all.sorted { Self.displayName($0) < Self.displayName($1) }
        targetOptions = sorted
        sourceOptions = sorted.filter { LanguageMatching.ocrIdentifier(for: Self.langID($0), among: vision) != nil }
        updateOCRLanguage(vision: vision)
    }

    private func updateOCRLanguage(vision: [LangID]? = nil) {
        let v = vision ?? ((try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? ["en-US"])
            .map { Self.langID(Locale.Language(identifier: $0), id: $0) }
        ocrLanguage = LanguageMatching.ocrIdentifier(for: Self.langID(source), among: v) ?? "en-US"
    }

    private func languagesChanged() {
        appleTranslator = nil
        updateOCRLanguage()
        engine.reset()
        Task { await refreshAppleStatus() }
    }

    func makeTranslator() throws -> SubtitleTranslator {
        switch provider {
        case .apple:
            if let t = appleTranslator { return t }
            let t = AppleTranslator(source: source, target: target)
            appleTranslator = t
            return t
        case .chatAPI:
            guard !apiKey.isEmpty else { throw TranslatorError.missingAPIKey }
            guard let url = URL(string: apiBaseURL) else { throw ChatTranslationError.api("Invalid API URL") }
            let name = Locale(identifier: "en").localizedString(forIdentifier: target.maximalIdentifier) ?? targetLanguage
            return ChatAPITranslator(config: ChatAPIConfig(baseURL: url, model: apiModel, apiKey: apiKey), targetName: name)
        }
    }
    @ObservationIgnored private var appleTranslator: AppleTranslator?

    var hasScreenRecording: Bool { CGPreflightScreenCaptureAccess() }

    func start() {
        guard hasScreenRecording || CGRequestScreenCaptureAccess() else {
            status = "Allow Screen Recording for DualSub, then quit and reopen it"
            return
        }
        isRunning = true
        status = "Starting…"
        engine.start()
    }

    func stop() {
        engine.stop()
        isRunning = false
        status = "Stopped"
    }
}

struct MenuContent: View {
    @Bindable var model: AppModel

    var body: some View {
        Text(model.status)
        if !model.lastOriginal.isEmpty {
            Text("› " + model.lastOriginal.prefix(60))
            if !model.lastTranslation.isEmpty { Text("» " + model.lastTranslation.prefix(50)) }
        }
        Divider()
        Button(model.isRunning ? "Stop" : "Start") { model.isRunning ? model.stop() : model.start() }
            .keyboardShortcut("s")
        if !model.hasScreenRecording {
            Button("Open Screen Recording Settings…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
        }
        SettingsLink { Text("Settings…") }.keyboardShortcut(",")
        Divider()
        Button("Quit DualSub") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var key = ""
    @State private var downloadConfig: TranslationSession.Configuration?

    var body: some View {
        Form {
            Section("Languages") {
                Picker("Subtitles are in", selection: $model.sourceLanguage) {
                    ForEach(model.sourceOptions, id: \.minimalIdentifier) { Text(AppModel.displayName($0)).tag($0.minimalIdentifier) }
                }
                Picker("Translate to", selection: $model.targetLanguage) {
                    ForEach(model.targetOptions.filter { $0.minimalIdentifier != model.sourceLanguage }, id: \.minimalIdentifier) {
                        Text(AppModel.displayName($0)).tag($0.minimalIdentifier)
                    }
                }
            }
            Section("Translation") {
                Picker("Translate with", selection: $model.provider) {
                    ForEach(Provider.allCases) { Text($0.title).tag($0) }
                }
                if model.provider == .apple {
                    LabeledContent("Language packs") {
                        switch model.appleLanguageStatus {
                        case .installed?: Text("Downloaded ✓")
                        case .supported?:
                            Button("Download…") {
                                downloadConfig = .init(source: model.source, target: model.target)
                            }
                        case .unsupported?: Text("This pair isn't supported")
                        case nil: ProgressView().controlSize(.small)
                        @unknown default: Text("Unknown")
                        }
                    }
                } else {
                    TextField("API base URL", text: $model.apiBaseURL)
                    TextField("Model", text: $model.apiModel)
                    SecureField("API key (stored in Keychain)", text: $key)
                        .onSubmit { model.apiKey = key }
                    HStack {
                        Button("Save key") { model.apiKey = key }
                        Text("DeepSeek: https://api.deepseek.com · deepseek-chat").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Display") {
                Toggle("Automatic text size (follows the video size)", isOn: $model.autoFontSize)
                if !model.autoFontSize {
                    Slider(value: $model.fontSize, in: 16...72, step: 2) { Text("Fixed size \(Int(model.fontSize))") }
                }
                Toggle("Also repeat the original line in the overlay", isOn: $model.showOriginal)
                Toggle("Translate sound captions like [DOG WHIMPERING]", isOn: $model.translateSoundCaptions)
            }
            Section("Player") {
                TextField("Only watch this app or window (empty = auto)", text: $model.appQuery)
                Text("Auto-detects Prime Video, Netflix, Disney+, Apple TV, YouTube, VLC, IINA… in apps, browser tabs and Picture in Picture.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear { key = model.apiKey; Task { await model.refreshAppleStatus() } }
        .translationTask(downloadConfig) { session in
            // Shows Apple's download prompt for the language pack.
            try? await session.prepareTranslation()
            await model.refreshAppleStatus()
        }
    }
}
