import CoreImage
import ReplayKit
import UIKit
import Vision

/// Screen-broadcast extension: receives the iPhone screen while broadcasting, OCRs the subtitle area twice a
/// second and records what it reads. Question to answer: does Prime Video's subtitle text reach us on iOS?
/// Memory limit for this extension is ~50 MB, so: no frame copies for OCR, small JPEG snapshots only.
final class SampleHandler: RPBroadcastSampleHandler {
    private let queue = DispatchQueue(label: "ocr")
    private var busy = false
    private var lastOCR = Date.distantPast
    private var lastSnapshot = Date.distantPast
    private var status = ProbeStatus()
    private var lastKey = ""

    override init() {
        super.init()
        Shared.append("extension loaded")
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        if let log = Shared.logURL { try? FileManager.default.removeItem(at: log) }
        status = ProbeStatus(running: true)
        Shared.append("broadcast started — app group \(Shared.folder == nil ? "MISSING" : "ok")")
        save()
    }

    override func broadcastFinished() {
        status.running = false
        Shared.append("broadcast finished: \(status.frames) frames, \(status.blankFrames) blank, \(status.subtitles) subtitles")
        save()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with type: RPSampleBufferType) {
        guard type == .video, !busy, Date().timeIntervalSince(lastOCR) >= 0.5,
              let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastOCR = Date()
        busy = true
        let orientation = Self.orientation(of: sampleBuffer)
        queue.async { [weak self] in
            autoreleasepool { self?.analyze(pixels, orientation: orientation) }
            self?.busy = false
        }
    }

    private func analyze(_ pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        let started = Date()
        status.frames += 1
        status.meanLuma = Self.meanLuma(pixels)
        if status.meanLuma < 8 { status.blankFrames += 1 }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = true
        request.regionOfInterest = CGRect(x: 0, y: 0, width: 1, height: 0.4) // bottom 40% of the upright picture
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation).perform([request])
        let lines = (request.results ?? [])
            .filter { ($0.topCandidates(1).first?.confidence ?? 0) > 0.3 && abs($0.boundingBox.midX - 0.5) < 0.2 }
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { $0.topCandidates(1).first?.string }
        status.lastOCRMillis = Int(Date().timeIntervalSince(started) * 1000)

        let text = lines.joined(separator: " ")
        let key = text.lowercased().filter { $0.isLetter }
        if !key.isEmpty && key != lastKey {
            status.subtitles += 1
            status.lastText = text
            Shared.append("(\(status.lastOCRMillis) ms) \(text)")
        }
        if !key.isEmpty { lastKey = key }

        if Date().timeIntervalSince(lastSnapshot) > 5 {
            lastSnapshot = Date()
            snapshot(pixels, orientation: orientation)
        }
        save()
    }

    private func save() {
        status.updated = Date()
        if let url = Shared.statusURL, let data = try? JSONEncoder().encode(status) { try? data.write(to: url) }
    }

    /// Small JPEG of the frame so the app can show what the broadcast actually sees (black video? subtitles?).
    private func snapshot(_ pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        let image = CIImage(cvPixelBuffer: pixels).oriented(orientation)
        let scale = 480 / max(image.extent.width, image.extent.height)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let ctx = CIContext(options: [.cacheIntermediates: false])
        if let url = Shared.frameURL,
           let data = ctx.jpegRepresentation(of: small, colorSpace: CGColorSpaceCreateDeviceRGB(), options: [:]) {
            try? data.write(to: url)
        }
    }

    /// Average brightness from the luma plane (broadcast frames are YUV), sampled sparsely.
    static func meanLuma(_ pb: CVPixelBuffer) -> Int {
        CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard CVPixelBufferIsPlanar(pb), let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return -1 }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let p = base.assumingMemoryBound(to: UInt8.self)
        var sum = 0, n = 0
        for y in stride(from: 0, to: h, by: 16) { for x in stride(from: 0, to: w, by: 16) { sum += Int(p[y * row + x]); n += 1 } }
        return n == 0 ? 0 : sum / n
    }

    static func orientation(of buffer: CMSampleBuffer) -> CGImagePropertyOrientation {
        guard let n = CMGetAttachment(buffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber,
              let o = CGImagePropertyOrientation(rawValue: n.uint32Value) else { return .up }
        return o
    }
}
