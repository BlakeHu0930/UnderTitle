import AVFoundation
import AVKit
import Speech
import SwiftUI
import UIKit

/// iPhone test 2: can our own Picture in Picture window stay on top while the Prime Video app plays,
/// and can the microphone hear the dialogue from the phone's speaker well enough to follow along?
/// The PiP window shows a clock (proves we're still alive) and the English the phone hears.
@main
struct PiPProbeApp: App {
    @State private var probe = Probe()
    var body: some Scene {
        WindowGroup { ContentView(probe: probe) }
    }
}

// MARK: - Probe

@MainActor
@Observable
final class Probe: NSObject {
    var running = false
    var pipState = "off"
    var heard = ""
    var wordsHeard = 0
    var lastHeardAt: Date?
    var interruptions = 0
    var onDevice = false
    var micLevel: Float = -160   // dBFS, latest
    nonisolated(unsafe) static var levelAccum: (sum: Float, n: Int, peak: Float) = (0, 0, -160)
    var log: [String] = []

    let displayLayer = AVSampleBufferDisplayLayer()
    private var pip: AVPictureInPictureController?
    private let playback = PlaybackDelegate()
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var segmentWords = 0
    private var frameTimer: Timer?
    private var restartTimer: Timer?
    private var startedAt = Date()

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(interrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        nc.addObserver(self, selector: #selector(routeChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        nc.addObserver(self, selector: #selector(appState(_:)), name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(appState(_:)), name: UIApplication.willEnterForegroundNotification, object: nil)
        enqueueFrame()
    }

    func note(_ s: String) {
        let t = Date().formatted(date: .omitted, time: .standard)
        log.insert("\(t)  \(s)", at: 0)
        if log.count > 200 { log.removeLast() }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("probe.log")
        let line = Data("\(t)  \(s)\n".utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
        else { try? line.write(to: url) }
    }

    // MARK: start / stop

    func start() async {
        guard !running else { return }
        let mic = await AVAudioApplication.requestRecordPermission()
        let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        note("permissions: microphone \(mic ? "yes" : "NO"), speech \(speech == .authorized ? "yes" : "NO")")
        guard mic, speech == .authorized else { return }

        let session = AVAudioSession.sharedInstance()
        do {
            // Mixable, so Prime Video starting its own audio doesn't stop us (that's what we're testing).
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch { note("audio session error: \(error.localizedDescription)"); return }

        running = true
        startedAt = Date()
        startListening()
        frameTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { self.enqueueFrame() }
        }
        // Speech recognition requests are limited to about a minute; restart regularly.
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { t in
            MainActor.assumeIsolated {
                guard self.running else { t.invalidate(); return }
                let a = Probe.levelAccum
                let s = AVAudioSession.sharedInstance()
                self.note(String(format: "mic level avg %.0f dB, peak %.0f dB | other audio playing: %@ | words %d",
                                 a.n > 0 ? a.sum / Float(a.n) : -160, a.peak, s.isOtherAudioPlaying ? "yes" : "no",
                                 self.wordsHeard + self.segmentWords))
                Probe.levelAccum = (0, 0, -160)
            }
        }
        restartTimer = Timer.scheduledTimer(withTimeInterval: 50, repeats: true) { _ in
            MainActor.assumeIsolated { self.restartRecognition(reason: "periodic") }
        }
        setUpPiP()
        note("started")
    }

    func stop() {
        frameTimer?.invalidate(); restartTimer?.invalidate()
        task?.cancel(); request?.endAudio()
        engine.inputNode.removeTap(onBus: 0); engine.stop()
        pip?.stopPictureInPicture()
        running = false
        note("stopped. words heard: \(wordsHeard)")
    }

    // MARK: listening

    private func startListening() {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: input.outputFormat(forBus: 0)) { [weak self] buf, _ in
            self?.request?.append(buf)
            // Loudness of what the mic hears (RMS in dBFS).
            if let ch = buf.floatChannelData?[0], buf.frameLength > 0 {
                var sum: Float = 0
                for i in 0..<Int(buf.frameLength) { sum += ch[i] * ch[i] }
                let db = 10 * log10(max(sum / Float(buf.frameLength), 1e-16))
                DispatchQueue.main.async {
                    Probe.levelAccum.sum += db; Probe.levelAccum.n += 1
                    Probe.levelAccum.peak = max(Probe.levelAccum.peak, db)
                    self?.micLevel = db
                }
            }
        }
        do { engine.prepare(); try engine.start() } catch { note("mic start error: \(error.localizedDescription)") }
        restartRecognition(reason: "start")
    }

    private func restartRecognition(reason: String) {
        task?.cancel()
        request?.endAudio()
        wordsHeard += segmentWords
        segmentWords = 0
        guard let recognizer, recognizer.isAvailable else { note("speech recognizer unavailable"); return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        onDevice = recognizer.supportsOnDeviceRecognition
        req.requiresOnDeviceRecognition = onDevice
        request = req
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let count = result?.bestTranscription.segments.count ?? 0
            let final = result?.isFinal ?? false
            let err = error?.localizedDescription
            Task { @MainActor in
                guard let self else { return }
                if let text, !text.isEmpty {
                    if count > self.segmentWords { self.lastHeardAt = Date() }
                    self.segmentWords = count
                    self.heard = String(text.suffix(90))
                }
                if final || err != nil {
                    if let err, !err.lowercased().contains("cancel") { self.note("recognizer: \(err)") }
                    if self.running, req === self.request { self.restartRecognition(reason: "ended") }
                }
            }
        }
    }

    // MARK: PiP

    private func setUpPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { note("PiP not supported"); return }
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: playback)
        let c = AVPictureInPictureController(contentSource: source)
        c.delegate = self
        c.canStartPictureInPictureAutomaticallyFromInline = true
        c.requiresLinearPlayback = true
        pip = c
        // Give it a moment to become possible, then start.
        Task {
            for _ in 0..<20 {
                if c.isPictureInPicturePossible { c.startPictureInPicture(); return }
                try? await Task.sleep(for: .milliseconds(200))
            }
            note("PiP never became possible")
        }
    }

    func startPiP() { pip?.startPictureInPicture() }

    // MARK: frames

    func enqueueFrame() {
        let alive = running ? Int(Date().timeIntervalSince(startedAt)) : 0
        let ago = lastHeardAt.map { Int(Date().timeIntervalSince($0)) }
        let status = running
            ? "⏱ \(alive)s  🔊 \(Int(micLevel)) dB  🎙 \(ago.map { "heard \($0)s ago" } ?? "listening…")   words \(wordsHeard + segmentWords)"
            : "Undertitle test: not started"
        guard let pb = Frame.render(status: status, text: heard.isEmpty ? "(nothing heard yet)" : heard),
              let sb = Frame.sampleBuffer(pb) else { return }
        let r = displayLayer.sampleBufferRenderer
        if r.status == .failed { r.flush() }
        r.enqueue(sb)
    }

    // MARK: notifications

    @objc nonisolated private func interrupted(_ n: Notification) {
        let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) ?? .began
        MainActor.assumeIsolated {
            interruptions += 1
            note(type == .began ? "⚠️ audio INTERRUPTED (another app took the audio)" : "audio interruption ended")
            if type == .ended, running {
                try? AVAudioSession.sharedInstance().setActive(true)
                if !engine.isRunning { startListening() }
            }
        }
    }

    @objc nonisolated private func routeChanged(_ n: Notification) {
        let route = AVAudioSession.sharedInstance().currentRoute
        let out = route.outputs.map(\.portType.rawValue).joined(separator: ",")
        let inp = route.inputs.map(\.portType.rawValue).joined(separator: ",")
        MainActor.assumeIsolated { note("audio route: in \(inp) / out \(out)") }
    }

    @objc nonisolated private func appState(_ n: Notification) {
        let bg = n.name == UIApplication.didEnterBackgroundNotification
        MainActor.assumeIsolated { note(bg ? "app went to background" : "app came back") }
    }
}

extension Probe: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        MainActor.assumeIsolated { pipState = "floating"; note("✅ PiP window started") }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        MainActor.assumeIsolated { pipState = "failed"; note("❌ PiP failed: \(error.localizedDescription)") }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        MainActor.assumeIsolated { pipState = "closed"; note("PiP window closed") }
    }
}

/// Live content: no timeline, never paused.
final class PlaybackDelegate: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}
    func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }
    func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
    func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval skipInterval: CMTime) async {}
}

// MARK: - Frame rendering

enum Frame {
    static let width = 960, height = 300

    static func render(status: String, text: String) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        let attrs = [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true,
                     kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attrs, &pb) == kCVReturnSuccess, let pb else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height)); ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        UIColor.black.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: width, height: height))
        let small: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedDigitSystemFont(ofSize: 30, weight: .medium),
                                                    .foregroundColor: UIColor(white: 0.65, alpha: 1)]
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingHead
        let big: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 52, weight: .semibold),
                                                  .foregroundColor: UIColor(red: 1, green: 0.93, blue: 0.55, alpha: 1),
                                                  .paragraphStyle: para]
        (status as NSString).draw(in: CGRect(x: 24, y: 16, width: width - 48, height: 40), withAttributes: small)
        (text as NSString).draw(with: CGRect(x: 24, y: 80, width: width - 48, height: 200),
                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: big, context: nil)
        UIGraphicsPopContext()
        return pb
    }

    static func sampleBuffer(_ pb: CVPixelBuffer) -> CMSampleBuffer? {
        var fmt: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pb, formatDescriptionOut: &fmt)
        guard let fmt else { return nil }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sb: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pb, formatDescription: fmt,
                                                 sampleTiming: &timing, sampleBufferOut: &sb)
        if let sb, let arr = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(arr) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(arr, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sb
    }
}

// MARK: - UI

struct LayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer
    func makeUIView(context: Context) -> UIView { Host(layer) }
    func updateUIView(_ v: UIView, context: Context) {}
    final class Host: UIView {
        let l: CALayer
        init(_ l: CALayer) { self.l = l; super.init(frame: .zero); layer.addSublayer(l) }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews(); l.frame = bounds }
    }
}

struct ContentView: View {
    let probe: Probe
    var body: some View {
        NavigationStack {
            List {
                Section("How to test") {
                    Text("1. Tap Start and allow Microphone and Speech Recognition.\n2. A small floating window appears (if not, tap “Float window” or swipe to the Home Screen).\n3. Open Prime Video, play an English show full screen, sound from the iPhone speaker (no headphones), for 1–2 minutes.\n4. Watch the floating window: does it stay, does the clock keep counting, does it show what the actors say?\n5. Come back here and send a screenshot of this page.")
                        .font(.callout)
                    LayerView(layer: probe.displayLayer)
                        .aspectRatio(CGFloat(Frame.width) / CGFloat(Frame.height), contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                    if probe.running {
                        Button("Float window") { probe.startPiP() }
                        Button("Stop", role: .destructive) { probe.stop() }
                    } else {
                        Button("Start") { Task { await probe.start() } }.font(.headline)
                    }
                }
                Section("Result") {
                    LabeledContent("Floating window", value: probe.pipState)
                    LabeledContent("Words heard", value: "\(probe.wordsHeard)")
                    LabeledContent("Audio interruptions", value: "\(probe.interruptions)")
                    LabeledContent("Speech recognition", value: probe.onDevice ? "on iPhone" : "Apple server")
                }
                Section("Log") {
                    ForEach(Array(probe.log.prefix(40).enumerated()), id: \.offset) { Text($0.element).font(.caption.monospaced()) }
                }
            }
            .navigationTitle("Undertitle Float Test")
        }
    }
}
