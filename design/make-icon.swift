// Renders the Undertitle app icon (1024×1024) to the path given as the first argument.
// Concept: a dark video screen; a white subtitle line, and right under it a warm yellow translated line.
import AppKit

let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824×824 squircle-ish rounded rect centered, with a soft drop shadow.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
ctx.addPath(bodyPath); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
ctx.restoreGState()

// Background: deep night-blue gradient.
ctx.saveGState()
ctx.addPath(bodyPath); ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
    NSColor(srgbRed: 0.16, green: 0.20, blue: 0.36, alpha: 1).cgColor,
    NSColor(srgbRed: 0.05, green: 0.06, blue: 0.13, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

// Soft screen glow behind the top half, with a faint play triangle.
let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
    NSColor(srgbRed: 0.45, green: 0.55, blue: 0.95, alpha: 0.35).cgColor,
    NSColor(srgbRed: 0.45, green: 0.55, blue: 0.95, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 640), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 640), endRadius: 360, options: [])
let tri = CGMutablePath()
tri.move(to: CGPoint(x: 462, y: 720)); tri.addLine(to: CGPoint(x: 462, y: 560)); tri.addLine(to: CGPoint(x: 596, y: 640)); tri.closeSubpath()
ctx.addPath(tri); ctx.setFillColor(NSColor.white.withAlphaComponent(0.22).cgColor); ctx.fillPath()

// Subtitle "words": rounded bars.
func bars(_ y: CGFloat, height h: CGFloat, widths: [CGFloat], gap: CGFloat, color: NSColor, glow: Bool) {
    let total = widths.reduce(0, +) + gap * CGFloat(widths.count - 1)
    var x = 512 - total / 2
    ctx.saveGState()
    if glow { ctx.setShadow(offset: .zero, blur: 30, color: color.withAlphaComponent(0.6).cgColor) }
    for w in widths {
        ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2, transform: nil))
        x += w + gap
    }
    ctx.setFillColor(color.cgColor); ctx.fillPath()
    ctx.restoreGState()
}
bars(360, height: 54, widths: [150, 250, 110], gap: 30, color: NSColor(white: 0.97, alpha: 1), glow: false)          // original line
bars(250, height: 70, widths: [230, 300], gap: 34, color: NSColor(srgbRed: 1, green: 0.84, blue: 0.30, alpha: 1), glow: true) // translation under it
ctx.restoreGState()

img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
