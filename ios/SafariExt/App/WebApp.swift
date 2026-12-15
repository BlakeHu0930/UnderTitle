import SwiftUI
import Translation

@main
struct UndertitleWebApp: App {
    var body: some Scene { WindowGroup { SetupView() } }
}

struct SetupView: View {
    @AppStorage(WebShared.targetKey, store: UserDefaults(suiteName: WebShared.appGroup)) private var target = "zh"
    @State private var languages: [Locale.Language] = []
    @State private var status = ""
    @State private var config: TranslationSession.Configuration?
    @State private var sample = ""

    var body: some View {
        NavigationStack {
            List {
                Section("1. Language") {
                    Picker("Translate into", selection: $target) {
                        ForEach(languages, id: \.minimalIdentifier) { l in
                            Text(Locale.current.localizedString(forIdentifier: l.minimalIdentifier) ?? l.minimalIdentifier)
                                .tag(l.minimalIdentifier)
                        }
                    }
                    Button("Download language & test") {
                        status = "Preparing…"
                        config = .init(source: Locale.Language(identifier: "en"), target: Locale.Language(identifier: target))
                        config?.invalidate()
                    }
                    if !status.isEmpty { Text(status).font(.footnote) }
                    if !sample.isEmpty { Text("“Where are you going tonight?” → \(sample)").font(.callout) }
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
            .task {
                let all = await LanguageAvailability().supportedLanguages
                languages = all.filter { $0.minimalIdentifier != "en" }
                    .sorted { $0.minimalIdentifier < $1.minimalIdentifier }
            }
            .translationTask(config) { session in
                do {
                    try await session.prepareTranslation()
                    let r = try await session.translate("Where are you going tonight?")
                    await MainActor.run { sample = r.targetText; status = "Ready ✓ (language installed)" }
                } catch {
                    await MainActor.run { status = "Error: \(error.localizedDescription)" }
                }
            }
        }
    }
}
