// Draws the installer window: an engineering grid in a gradient frame, after the style of Apple's
// design tool images. Run: swift Scripts/make-dmg-background.swift <version> <out.png>
import AppKit

let version = CommandLine.arguments[1]
let out = URL(filePath: CommandLine.arguments[2])
let size = NSSize(width: 705, height: 504)

let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1410, pixelsHigh: 1008, bitsPerSample: 8,
                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.size = size  // 144 dpi, so Finder shows it sharp at 705 × 504 points
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}
/// Coordinates are measured from the top left, like Finder's.
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
    NSRect(x: x, y: size.height - y - h, width: w, height: h)
}
func fill(_ r: NSRect, _ c: NSColor) { c.setFill(); r.fill(using: .sourceOver) }

fill(NSRect(origin: .zero, size: size), .white)
let frame = NSBezierPath(roundedRect: rect(46.5, 46, 612, 412), xRadius: 30, yRadius: 30)

NSGraphicsContext.saveGraphicsState()
frame.addClip()
for x in stride(from: CGFloat(48), to: 660, by: 8) { fill(rect(x, 46, 0.5, 412), color(120, 150, 240, 0.10)) }
for y in stride(from: CGFloat(48), to: 458, by: 8) { fill(rect(46, y, 612, 0.5), color(120, 150, 240, 0.10)) }
for x in stride(from: CGFloat(80), to: 650, by: 32) {
    for y in stride(from: CGFloat(80), through: 336, by: 32) {
        fill(rect(x - 2.5, y, 5.5, 0.5), color(140, 180, 235))
        fill(rect(x, y - 2.5, 0.5, 5.5), color(140, 180, 235))
    }
}
NSGraphicsContext.restoreGraphicsState()

let ends = (color(142, 204, 246), color(164, 178, 250))
let gradient = NSGradient(starting: ends.0, ending: ends.1)!
let ring = frame.cgPath.copy(strokingWithWidth: 4, lineCap: .round, lineJoin: .round, miterLimit: 10)
NSGraphicsContext.saveGraphicsState()
NSBezierPath(cgPath: ring).addClip()
gradient.draw(in: rect(44, 44, 617, 416), angle: -35)
NSGraphicsContext.restoreGraphicsState()
gradient.draw(in: rect(48, 366, 609, 2.5), angle: 0)
gradient.draw(in: rect(48, 415.5, 609, 0.5), angle: 0)

// The arrow from the app to Applications, which Finder places over this picture.
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 316, y: size.height - 208))
arrow.line(to: NSPoint(x: 386, y: size.height - 208))
arrow.move(to: NSPoint(x: 374, y: size.height - 196))
arrow.line(to: NSPoint(x: 387, y: size.height - 208))
arrow.line(to: NSPoint(x: 374, y: size.height - 220))
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
color(142, 186, 244).setStroke()
arrow.stroke()

let blue = color(38, 116, 218)
func text(_ string: String, size points: CGFloat, weight: NSFont.Weight, x: CGFloat, y: CGFloat, right: Bool = false) {
    let line = NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: points, weight: weight), .foregroundColor: blue])
    let bounds = line.size()
    line.draw(at: NSPoint(x: right ? x - bounds.width : x, y: size.height - y - bounds.height / 2))
}
text("Seal \(version)", size: 23, weight: .medium, x: 78, y: 392)
text("Drag Seal to Applications", size: 12, weight: .regular, x: 626, y: 392, right: true)
text("SEAL FOR MACOS", size: 11.5, weight: .semibold, x: 79, y: 436)
text("INSPIRED BY SEAL BY JUNKFOOD02 · BUILT BY AYUSH & CLAUDE", size: 11.5, weight: .semibold, x: 626, y: 436, right: true)

NSGraphicsContext.current?.flushGraphics()
try bitmap.representation(using: .png, properties: [:])!.write(to: out)
