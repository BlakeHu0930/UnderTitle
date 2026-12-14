import Combine
import ReplayKit
import SwiftUI

@main
struct ProbeApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

/// Feasibility test UI: start a screen broadcast, play Prime Video, come back and see what was read.
struct ContentView: View {
    @State private var status = ProbeStatus()
    @State private var log = ""
    @State private var frame: UIImage?
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                Section("1. Start") {
                    Text("Tap the button, choose “Undertitle Probe”, then Start Broadcast. Open Prime Video, play a show with English subtitles for a minute, then come back here.")
                        .font(.callout)
                    HStack(spacing: 16) {
                        BroadcastButton().frame(width: 70, height: 70)
                            .background(Circle().fill(Color.red.opacity(0.9)))
                        Text("← Tap the red button to start or stop the broadcast.\nWhile it runs, iOS shows a red recording indicator at the top of the screen.")
                            .font(.footnote)
                    }
                    Text(groupCheck).font(.caption).foregroundStyle(.secondary)
                }
                Section("2. Result") {
                    LabeledContent("Broadcast", value: status.running ? "running" : "stopped")
                    LabeledContent("Frames checked", value: "\(status.frames)")
                    LabeledContent("Black frames", value: "\(status.blankFrames)  (brightness \(status.meanLuma))")
                    LabeledContent("Subtitle lines read", value: "\(status.subtitles)")
                    LabeledContent("Reading time", value: "\(status.lastOCRMillis) ms")
                    Text(verdict).bold()
                }
                if let frame {
                    Section("What the broadcast sees (latest frame)") {
                        Image(uiImage: frame).resizable().scaledToFit()
                    }
                }
                Section("Log") {
                    Text(log.isEmpty ? "—" : log).font(.caption.monospaced()).textSelection(.enabled)
                }
            }
            .navigationTitle("Undertitle Probe")
        }
        .onReceive(timer) { _ in reload() }
        .onAppear(perform: reload)
    }

    /// Proves the shared folder works from the app side, so an empty result means the extension never ran.
    private var groupCheck: String {
        guard let folder = Shared.folder else { return "Shared folder: unavailable ❌" }
        let ok = (try? Data("ok".utf8).write(to: folder.appendingPathComponent("app-check.txt"))) != nil
        return ok ? "Shared folder: ok ✓" : "Shared folder: not writable ❌"
    }

    private var verdict: String {
        if status.frames == 0 {
            return log.contains("extension") ? "The broadcast started but no video frames arrived yet." : "Not tested yet: the broadcast hasn't run."
        }
        if status.subtitles > 0 { return "WORKS — subtitles were read from the screen ✅" }
        if status.blankFrames == status.frames { return "Every frame was black and no text was read ❌ (DRM?)" }
        return "Frames visible, but no subtitles read yet. Are subtitles on?"
    }

    private func reload() {
        if let url = Shared.statusURL, let d = try? Data(contentsOf: url),
           let s = try? JSONDecoder().decode(ProbeStatus.self, from: d) { status = s }
        if let url = Shared.logURL, let s = try? String(contentsOf: url, encoding: .utf8) {
            log = s.split(separator: "\n").suffix(40).joined(separator: "\n")
        }
        if let url = Shared.frameURL, let d = try? Data(contentsOf: url) { frame = UIImage(data: d) }
    }
}

/// The system "start broadcast" button, preset to our extension.
struct BroadcastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        v.preferredExtension = Shared.extensionBundleID
        v.showsMicrophoneButton = false
        // The system button is black by default, invisible on a dark background: make it white.
        for case let button as UIButton in v.subviews {
            button.imageView?.tintColor = .white
            button.tintColor = .white
        }
        return v
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
