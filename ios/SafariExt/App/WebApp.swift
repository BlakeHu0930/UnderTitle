import SwiftUI
import Translation

@main
struct UndertitleWebApp: App {
    var body: some Scene { WindowGroup { SetupView() } }
}

private func name(_ code: String) -> String { Locale.current.localizedString(forIdentifier: code) ?? code }

private func sampleLine(_ lang: String) -> String {
    ["es": "¿A dónde vas esta noche?", "ja": "今夜はどこに行くの？", "ko": "오늘 밤 어디 가?", "fr": "Où vas-tu ce soir ?",
     "de": "Wohin gehst du heute Abend?", "zh": "你今晚去哪儿？"][lang] ?? "Where are you going tonight?"
}

/// Language packs: pick the subtitle language, see every target as downloaded (✓) or not (Download),
/// and download with one tap. Opened from the Safari extension's Download button via undertitle-web://download.
struct SetupView: View {
    @State private var source = "en"
    @State private var languages: [String] = []
    @State private var statuses: [String: LanguageAvailability.Status] = [:]
    @State private var downloading: String?
    @State private var message = ""
    @State private var config: TranslationSession.Configuration?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Subtitles in", selection: $source) {
                        ForEach(languages, id: \.self) { Text(name($0)).tag($0) }
                    }
                    if !message.isEmpty { Text(message).font(.footnote) }
                } header: { Text("Language packs") } footer: {
                    Text("Each pair downloads once and then works offline. In Safari, Undertitle finds the subtitle language by itself and uses any pair that's downloaded.")
                }
                Section("Translate \(name(source)) into") {
                    ForEach(languages.filter { $0 != source }, id: \.self) { code in
                        HStack {
                            Text(name(code))
                            Spacer()
                            switch statuses[code] {
                            case .installed?:
                                Label("Downloaded", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                            case .supported?:
                                if downloading == code { ProgressView() }
                                else { Button("Download") { download(code) }.buttonStyle(.bordered) }
                            case .unsupported?:
                                Text("Not available").foregroundStyle(.secondary).font(.callout)
                            default:
                                ProgressView()
                            }
                        }
                    }
                }
                Section("Turn on the extension") {
                    Text("Settings → Apps → Safari → Extensions → Undertitle → on, and allow it on the websites you watch. In Safari, the menu left of the address bar → Undertitle sets the languages and the color.")
                        .font(.callout)
                }
            }
            .navigationTitle("Undertitle Web")
            .task {
                let all = await LanguageAvailability().supportedLanguages.map(\.minimalIdentifier)
                languages = Array(Set(all)).sorted { name($0) < name($1) }
                await refresh()
            }
            .onChange(of: source) { Task { await refresh() } }
            .onOpenURL { url in
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let s = items.first(where: { $0.name == "source" })?.value, !s.isEmpty { source = s }
                if let t = items.first(where: { $0.name == "target" })?.value, !t.isEmpty { download(t) }
            }
            .translationTask(config) { session in
                let target = downloading ?? ""
                do {
                    try await session.prepareTranslation()
                    let r = try await session.translate(sampleLine(source))
                    await MainActor.run {
                        message = String(localized: "✓ \(name(source)) → \(name(target)) downloaded. You can go back to Safari.")
                            + "\n“\(sampleLine(source))” → \(r.targetText)"
                    }
                } catch {
                    await MainActor.run { message = String(localized: "Download didn't finish: \(error.localizedDescription)") }
                }
                await MainActor.run { downloading = nil }
                await refresh()
            }
        }
    }

    private func download(_ target: String) {
        downloading = target
        message = String(localized: "Downloading \(name(source)) → \(name(target))…")
        config = .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
        config?.invalidate()
    }

    private func refresh() async {
        let a = LanguageAvailability()
        var out: [String: LanguageAvailability.Status] = [:]
        for code in languages where code != source {
            out[code] = await a.status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: code))
        }
        await MainActor.run { statuses = out }
    }
}
