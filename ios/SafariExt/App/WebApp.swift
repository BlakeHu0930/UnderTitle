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

/// Two rows like the original design: "Subtitles in" and "Translate into". Tapping "Translate into" opens the
/// language list, where every language shows whether its pack is downloaded, and tapping one downloads it
/// with an App Store–style ring. Opened from the Safari extension's Download button via undertitle-web://download.
struct SetupView: View {
    @State private var source = "en"
    @State private var target = UserDefaults(suiteName: WebShared.appGroup)?.string(forKey: WebShared.targetKey) ?? "zh"
    @State private var languages: [String] = []
    @State private var statuses: [String: LanguageAvailability.Status] = [:]
    @State private var downloading: String?
    @State private var justDone: String?
    @State private var message = ""
    @State private var config: TranslationSession.Configuration?
    @State private var showList = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Subtitles in", selection: $source) {
                        ForEach(languages, id: \.self) { Text(name($0)).tag($0) }
                    }
                    NavigationLink(value: "targets") {
                        HStack {
                            Text("Translate into")
                            Spacer()
                            Text(name(target)).foregroundStyle(.secondary)
                            StatusIcon(status: statuses[target], busy: downloading == target, done: justDone == target)
                        }
                    }
                    if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                } header: { Text("Language packs") } footer: {
                    Text("Each pair downloads once and then works offline. In Safari, Undertitle finds the subtitle language by itself and uses any pair that's downloaded.")
                }
                Section("Turn on the extension") {
                    Text("Settings → Apps → Safari → Extensions → Undertitle → on, and allow it on the websites you watch. In Safari, the menu left of the address bar → Undertitle sets the languages and the color.")
                        .font(.callout)
                }
            }
            .navigationTitle("Undertitle Web")
            .navigationDestination(for: String.self) { _ in targetList }
            .task {
                let all = await LanguageAvailability().supportedLanguages.map(\.minimalIdentifier)
                languages = Array(Set(all)).sorted { name($0) < name($1) }
                await refresh()
            }
            .onChange(of: source) { Task { await refresh() } }
            .onChange(of: target) { UserDefaults(suiteName: WebShared.appGroup)?.set(target, forKey: WebShared.targetKey) }
            .onOpenURL { url in
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let s = items.first(where: { $0.name == "source" })?.value, !s.isEmpty { source = s }
                if let t = items.first(where: { $0.name == "target" })?.value, !t.isEmpty { target = t; download(t) }
            }
            .translationTask(config) { session in
                let code = downloading ?? ""
                do {
                    try await session.prepareTranslation()
                    let r = try await session.translate(sampleLine(source))
                    await MainActor.run {
                        message = String(localized: "✓ \(name(source)) → \(name(code)) downloaded. You can go back to Safari.")
                            + "\n“\(sampleLine(source))” → \(r.targetText)"
                        withAnimation(.spring(duration: 0.4)) { justDone = code }
                    }
                } catch {
                    await MainActor.run { message = String(localized: "Download didn't finish: \(error.localizedDescription)") }
                }
                await MainActor.run { withAnimation { downloading = nil } }
                await refresh()
            }
        }
    }

    /// The selection list: one row per language, ✓ downloaded / ↓ tap to download / not available.
    private var targetList: some View {
        List {
            Section {
                ForEach(languages.filter { $0 != source }, id: \.self) { code in
                    Button {
                        if statuses[code] == .unsupported { return }
                        target = code
                        if statuses[code] == .supported, downloading == nil { download(code) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint)
                                .opacity(target == code ? 1 : 0)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name(code)).foregroundStyle(statuses[code] == .unsupported ? .secondary : .primary)
                                Text(statusText(code)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            StatusIcon(status: statuses[code], busy: downloading == code, done: justDone == code)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: { Text("Translate \(name(source)) into") } footer: {
                Text("Tap a language to use it. If it isn't downloaded yet, it downloads once.")
            }
        }
        .navigationTitle("Translate into")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func statusText(_ code: String) -> String {
        if downloading == code { return String(localized: "Downloading…") }
        switch statuses[code] {
        case .installed?: return String(localized: "Downloaded")
        case .supported?: return String(localized: "Not downloaded · tap to download")
        case .unsupported?: return String(localized: "Not available")
        default: return ""
        }
    }

    private func download(_ code: String) {
        downloading = code
        justDone = nil
        message = String(localized: "Downloading \(name(source)) → \(name(code))…")
        config = .init(source: Locale.Language(identifier: source), target: Locale.Language(identifier: code))
        config?.invalidate()
    }

    private func refresh() async {
        let a = LanguageAvailability()
        var out: [String: LanguageAvailability.Status] = [:]
        for code in languages where code != source {
            out[code] = await a.status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: code))
        }
        await MainActor.run { withAnimation { statuses = out } }
    }
}

/// App Store–style status: download arrow in a circle, a spinning ring while downloading, then a green check.
struct StatusIcon: View {
    let status: LanguageAvailability.Status?
    let busy: Bool
    let done: Bool
    @State private var spin = false

    var body: some View {
        Group {
            if busy {
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 2.5)
                    Circle().trim(from: 0, to: 0.28).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.accentColor).frame(width: 7, height: 7)
                }
                .frame(width: 24, height: 24)
                .onAppear { spin = true }
                .transition(.scale.combined(with: .opacity))
            } else {
                switch status {
                case .installed?:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        .symbolEffect(.bounce, value: done)
                case .supported?:
                    Image(systemName: "arrow.down.circle").foregroundStyle(.tint)
                case .unsupported?:
                    Image(systemName: "minus.circle").foregroundStyle(.tertiary)
                default:
                    ProgressView().controlSize(.small)
                }
            }
        }
        .font(.title3)
        .frame(width: 28)
        .contentTransition(.symbolEffect(.replace))
    }
}
