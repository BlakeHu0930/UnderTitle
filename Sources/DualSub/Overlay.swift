import AppKit
import SwiftUI

/// A borderless, transparent, click-through panel that floats above any window,
/// including full-screen video, and is hidden from screen capture so we never OCR our own text.
@MainActor
final class OverlayController {
    private let panel: NSPanel
    private let model: OverlayText

    init() {
        model = OverlayText()
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // Left visible to screenshots: DualSub captures only the player's own window, so it never reads this overlay.
        panel.contentView = NSHostingView(rootView: OverlayView(model: model))
    }

    /// `frame` is in AppKit screen coordinates.
    func show(_ text: String, english: String?, frame: CGRect, fontSize: Double) {
        model.text = text
        model.english = english
        model.fontSize = fontSize
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        model.text = ""
        model.english = nil
        panel.orderOut(nil)
    }
}

@MainActor @Observable
final class OverlayText {
    var text = ""
    var english: String?
    var fontSize = 28.0
}

struct OverlayView: View {
    let model: OverlayText

    var body: some View {
        VStack(spacing: 2) {
            if let en = model.english {
                Text(en).font(.system(size: model.fontSize * 0.7, weight: .medium))
            }
            Text(model.text).font(.system(size: model.fontSize, weight: .semibold))
        }
        .foregroundStyle(Color(red: 1, green: 0.93, blue: 0.55))
        .shadow(color: .black, radius: 2)
        .shadow(color: .black, radius: 4)
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(.black.opacity(model.text.isEmpty ? 0 : 0.45), in: RoundedRectangle(cornerRadius: 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
