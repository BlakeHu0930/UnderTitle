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

struct SetupView: View {
    @AppStorage(WebShared.targetKey, store: UserDefaults(suiteName: WebShared.appGroup)) private var target = "zh"
    @State private var source = "en"
    @State private var languages: [Locale.Language] = []
    @State private var status = ""
    @State private var config: TranslationSession.Configuration?
    @State private var sample = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Subtitles in", selection: $source) {
                        ForEach(languages, id: \.minimalIdentifier) { l in
                            Text(name(l.minimalIdentifier)).tag(l.minimalIdentifier)
                        }
                    }
                    Picker("Translate into", selection: $target) {
                        ForEach(languages, id: \.minimalIdentifier) { l in
                            Text(name(l.minimalIdentifier)).tag(l.minimalIdentifier)
                        }
                    }
                    Button("Download languages & test") {
                        status = "Preparing…"; sample = ""
                        config = .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                        config?.invalidate()
                    }
                    if !status.isEmpty { Text(status).font(.footnote) }
                    if !sample.isEmpty { Text(sample).font(.callout) }
                } header: { Text("1. Download languages") } footer: {
                    Text("Download once for each pair you watch, e.g. English → Chinese, Spanish → Chinese, Japanese → Chinese. In Safari, the extension detects the subtitle language by itself; choose the language to translate into from Safari's extension menu → Undertitle.")
                }
                Section("2. Turn on the extension") {
                    Text("Settings → Apps → Safari → Extensions → Undertitle → turn on, and set “primevideo.com” (or All Websites) to Allow.\nOr in Safari: tap the page menu (left of the address) → Manage Extensions → Undertitle.")
                        .font(.callout)
                }
                Section("3. Watch") {
                    Text("Open primevideo.com in Safari, play an English show with English subtitles on. The translation appears under each subtitle. A small blue Undertitle label at the top-left shows what the extension found; if something is wrong, screenshot it.")
                        .font(.callout)
                }
            }
            .navigationTitle("Undertitle Web")
            // Opened from the extension menu's "Download this language pair": start that download right away.
            .onOpenURL { url in
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let s = items.first(where: { $0.name == "source" })?.value, !s.isEmpty { source = s }
                if let t = items.first(where: { $0.name == "target" })?.value, !t.isEmpty { target = t }
                status = "Preparing…"; sample = ""
                config = .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: target))
                config?.invalidate()
            }
            .task {
                let all = await LanguageAvailability().supportedLanguages
                languages = all.sorted { name($0.minimalIdentifier) < name($1.minimalIdentifier) }
            }
            .translationTask(config) { session in
                do {
                    try await session.prepareTranslation()
                    let r = try await session.translate(sampleLine(source))
                    await MainActor.run { sample = "“\(sampleLine(source))” → \(r.targetText)"; status = "Ready ✓ \(name(source)) → \(name(target)). You can go back to Safari." }
                } catch {
                    await MainActor.run { status = "Error: \(error.localizedDescription)" }
                }
            }
        }
    }
}
