// Builds icon/AppIcon.icns: a white speaker and a staircase of small steps (fine volume steps) on an indigo tile.
// Run: swift icon/make-icon.swift   (from the project folder; also writes docs/icon.png)
import AppKit

let out = "icon/AppIcon.iconset"
try? FileManager.default.removeItem(atPath: out)
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    // macOS icon grid: the tile is 824/1024 of the canvas, centered, with a soft shadow.
    let inset = s * 100 / 1024
    let tile = NSRect(x: inset, y: inset * 1.1, width: s - 2 * inset, height: s - 2 * inset)
    let radius = tile.width * 0.225
    let shape = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = s * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: NSColor(srgbRed: 0.42, green: 0.50, blue: 1.00, alpha: 1),
               ending: NSColor(srgbRed: 0.20, green: 0.18, blue: 0.62, alpha: 1))!
        .draw(in: shape, angle: -90)
    NSColor(white: 1, alpha: 0.18).setStroke()
    let edge = NSBezierPath(roundedRect: tile.insetBy(dx: s * 0.003, dy: s * 0.003), xRadius: radius, yRadius: radius)
    edge.lineWidth = max(0.5, s * 0.004)
    edge.stroke()

    // Everything below is laid out in tile units (0...1 from the tile's bottom-left).
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
        NSPoint(x: tile.minX + x * tile.width, y: tile.minY + y * tile.height)
    }
    let glyphShadow = NSShadow()
    glyphShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    glyphShadow.shadowBlurRadius = s * 0.012
    glyphShadow.shadowOffset = NSSize(width: 0, height: -s * 0.008)

    // Staircase: small even steps rising to the right, fading in from left to right.
    let steps = px <= 32 ? 4 : 7
    let x0: CGFloat = 0.42, x1: CGFloat = 0.88, y0: CGFloat = 0.22, top: CGFloat = 0.78
    let w = (x1 - x0) / CGFloat(steps), h = (top - y0) / CGFloat(steps)
    let stairs = NSBezierPath()
    stairs.move(to: p(x0, y0))
    for i in 0..<steps {
        let x = x0 + CGFloat(i) * w, y = y0 + CGFloat(i + 1) * h
        stairs.line(to: p(x, y))
        stairs.line(to: p(x + w, y))
    }
    stairs.line(to: p(x1, y0))
    stairs.close()
    NSGraphicsContext.saveGraphicsState()
    glyphShadow.set()
    NSColor.white.withAlphaComponent(0.25).setFill()  // gives the shadow a body to cast from
    stairs.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor.white.withAlphaComponent(0.45), ending: NSColor.white)!.draw(in: stairs, angle: 0)

    // Speaker, standing on the left, beside the foot of the staircase.
    let cfg = NSImage.SymbolConfiguration(pointSize: tile.width * 0.33, weight: .bold)
    if let sym = NSImage(systemSymbolName: "speaker.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(cfg) {
        let sz = sym.size
        let origin = p(0.08, 0.40)
        let r = NSRect(x: origin.x, y: origin.y - sz.height / 2, width: sz.width, height: sz.height)
        let white = NSImage(size: sz, flipped: false) { b in
            NSColor.white.setFill()
            b.fill()
            sym.draw(in: b, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
        NSGraphicsContext.saveGraphicsState()
        glyphShadow.set()
        white.draw(in: r)
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
                   ("128x128", 128), ("128x128@2x", 256), ("256x256", 256),
                   ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
try! render(1024).write(to: URL(fileURLWithPath: "docs/icon.png"))
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", out, "-o", "icon/AppIcon.icns"]
try! iconutil.run()
iconutil.waitUntilExit()
print("wrote icon/AppIcon.icns and docs/icon.png")
