// Icon concepts for the new name (1024×1024). Usage: swiftc -parse-as-library make-icon-v2.swift -o /tmp/mk && /tmp/mk A out.png
// A "Interlinear": graphite tile, white line, a thin gloss caret, glowing yellow line below.
// B "Equals":      two bold stacked bars (white over amber gradient) on deep indigo with a light sweep.
// C "Screen":      thin cyan screen outline, two lines inside, the lower one glowing yellow.
import AppKit

@main
struct MakeIcon {
    static let S: CGFloat = 1024
    static let yellow = NSColor(srgbRed: 1.0, green: 0.86, blue: 0.36, alpha: 1)
    static let amber = NSColor(srgbRed: 1.0, green: 0.64, blue: 0.18, alpha: 1)
    static let cyan = NSColor(srgbRed: 0.35, green: 0.85, blue: 1.0, alpha: 1)

    static func main() {
        let concept = CommandLine.arguments[1], out = CommandLine.arguments[2]
        let img = NSImage(size: NSSize(width: S, height: S))
        img.lockFocus()
        let ctx = NSGraphicsContext.current!.cgContext
        let body = CGRect(x: 100, y: 100, width: 824, height: 824)
        let tile = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.addPath(tile); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState(); ctx.addPath(tile); ctx.clip()
        switch concept {
        case "A": interlinear(ctx)
        case "B": equals(ctx)
        default: screen(ctx)
        }
        ctx.restoreGState()
        img.unlockFocus()
        let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    }

    static func gradient(_ ctx: CGContext, _ top: NSColor, _ bottom: NSColor) {
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    }

    static func bar(_ ctx: CGContext, _ r: CGRect, _ color: NSColor, glow: CGFloat = 0) {
        ctx.saveGState()
        if glow > 0 { ctx.setShadow(offset: .zero, blur: glow, color: color.withAlphaComponent(0.75).cgColor) }
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2, transform: nil))
        ctx.setFillColor(color.cgColor); ctx.fillPath()
        ctx.restoreGState()
    }

    static func interlinear(_ ctx: CGContext) {
        gradient(ctx, NSColor(srgbRed: 0.17, green: 0.18, blue: 0.21, alpha: 1), NSColor(srgbRed: 0.06, green: 0.065, blue: 0.08, alpha: 1))
        // faint scanlines
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.025).cgColor)
        for y in stride(from: 100, to: 924, by: 16) { ctx.fill(CGRect(x: 100, y: CGFloat(y), width: 824, height: 2)) }
        bar(ctx, CGRect(x: 232, y: 560, width: 560, height: 64), NSColor(white: 0.96, alpha: 1))
        // gloss caret: thin cyan stroke from the white line down to the yellow one
        ctx.saveGState()
        ctx.setStrokeColor(cyan.withAlphaComponent(0.9).cgColor); ctx.setLineWidth(10); ctx.setLineCap(.round)
        ctx.setShadow(offset: .zero, blur: 14, color: cyan.withAlphaComponent(0.8).cgColor)
        ctx.move(to: CGPoint(x: 300, y: 540)); ctx.addLine(to: CGPoint(x: 300, y: 470)); ctx.addLine(to: CGPoint(x: 340, y: 470))
        ctx.strokePath()
        ctx.restoreGState()
        bar(ctx, CGRect(x: 360, y: 430, width: 432, height: 80), yellow, glow: 40)
    }

    static func equals(_ ctx: CGContext) {
        gradient(ctx, NSColor(srgbRed: 0.20, green: 0.17, blue: 0.48, alpha: 1), NSColor(srgbRed: 0.04, green: 0.04, blue: 0.14, alpha: 1))
        // light sweep
        let sweep = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            NSColor.white.withAlphaComponent(0.16).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(sweep, startCenter: CGPoint(x: 300, y: 860), startRadius: 0, endCenter: CGPoint(x: 300, y: 860), endRadius: 620, options: [])
        bar(ctx, CGRect(x: 222, y: 560, width: 580, height: 118), NSColor(white: 0.97, alpha: 1))
        // amber gradient bar with glow
        let r = CGRect(x: 222, y: 380, width: 580, height: 118)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 50, color: amber.withAlphaComponent(0.7).cgColor)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 59, cornerHeight: 59, transform: nil)); ctx.setFillColor(amber.cgColor); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 59, cornerHeight: 59, transform: nil)); ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [yellow.cgColor, amber.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.midY), end: CGPoint(x: r.maxX, y: r.midY), options: [])
        ctx.restoreGState()
    }

    static func screen(_ ctx: CGContext) {
        gradient(ctx, NSColor(srgbRed: 0.05, green: 0.13, blue: 0.20, alpha: 1), NSColor(srgbRed: 0.01, green: 0.03, blue: 0.06, alpha: 1))
        let frame = CGRect(x: 200, y: 290, width: 624, height: 444)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 24, color: cyan.withAlphaComponent(0.7).cgColor)
        ctx.addPath(CGPath(roundedRect: frame, cornerWidth: 56, cornerHeight: 56, transform: nil))
        ctx.setStrokeColor(cyan.cgColor); ctx.setLineWidth(14); ctx.strokePath()
        ctx.restoreGState()
        bar(ctx, CGRect(x: 300, y: 470, width: 424, height: 46), NSColor(white: 0.96, alpha: 1))
        bar(ctx, CGRect(x: 340, y: 380, width: 344, height: 58), yellow, glow: 34)
        // stand
        bar(ctx, CGRect(x: 432, y: 218, width: 160, height: 20), cyan.withAlphaComponent(0.8))
    }
}
