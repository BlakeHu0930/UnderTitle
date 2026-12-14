import AppKit
import SubtitleCore
import SwiftUI
import Translation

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
    var lastEnglish = ""
    var lastChinese = ""
    var appleLanguageStatus: LanguageAvailability.Status?

    // Settings, persisted in UserDefaults (the API key goes to the Keychain instead).
    var provider: Provider { didSet { save() } }
    var apiBaseURL: String { didSet { save() } }
    var apiModel: String { didSet { save() } }
    var fontSize: Double { didSet { save() } }
    var showEnglish: Bool { didSet { save() } }
    var appQuery: String { didSet { save() } }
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
        fontSize = defaults.object(forKey: "fontSize") as? Double ?? 28
        showEnglish = defaults.bool(forKey: "showEnglish")
        appQuery = defaults.string(forKey: "appQuery") ?? ""
        Task { await refreshAppleStatus() }
        if CommandLine.arguments.contains("--start") { Task { self.start() } }
    }

    private func save() {
        defaults.set(provider.rawValue, forKey: "provider")
        defaults.set(apiBaseURL, forKey: "apiBaseURL")
        defaults.set(apiModel, forKey: "apiModel")
        defaults.set(fontSize, forKey: "fontSize")
        defaults.set(showEnglish, forKey: "showEnglish")
        defaults.set(appQuery, forKey: "appQuery")
    }

    func refreshAppleStatus() async { appleLanguageStatus = await AppleTranslator.status() }

    func makeTranslator() throws -> SubtitleTranslator {
        switch provider {
        case .apple:
            return appleTranslator
        case .chatAPI:
            guard !apiKey.isEmpty else { throw TranslatorError.missingAPIKey }
            guard let url = URL(string: apiBaseURL) else { throw ChatTranslationError.api("Invalid API URL") }
            return ChatAPITranslator(config: ChatAPIConfig(baseURL: url, model: apiModel, apiKey: apiKey))
        }
    }
    @ObservationIgnored private let appleTranslator = AppleTranslator()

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
        if !model.lastEnglish.isEmpty {
            Text("EN: " + model.lastEnglish.prefix(60))
            if !model.lastChinese.isEmpty { Text("中: " + model.lastChinese.prefix(40)) }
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
            Section("Translation") {
                Picker("Translate with", selection: $model.provider) {
                    ForEach(Provider.allCases) { Text($0.title).tag($0) }
                }
                if model.provider == .apple {
                    LabeledContent("Chinese language") {
                        switch model.appleLanguageStatus {
                        case .installed?: Text("Downloaded ✓")
                        case .supported?:
                            Button("Download…") {
                                downloadConfig = .init(source: AppleTranslator.source, target: AppleTranslator.target)
                            }
                        case .unsupported?: Text("Not supported on this Mac")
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
                Slider(value: $model.fontSize, in: 16...56, step: 2) { Text("Font size \(Int(model.fontSize))") }
                Toggle("Also repeat the English line in the overlay", isOn: $model.showEnglish)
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
