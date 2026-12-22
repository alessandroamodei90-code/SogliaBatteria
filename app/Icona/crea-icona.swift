// Soglia Batteria icon for macOS 26: opaque, full-square green background (the system adds the rounded
// shape), white battery charged up to the limit mark.
// Usage: swift crea-icona.swift <folder>  ->  SogliaBatteria.iconset, anteprima.png
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = out.appendingPathComponent("SogliaBatteria.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}
func isolated(_ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState(); body(); NSGraphicsContext.restoreGraphicsState()
}
func shadow(_ alpha: CGFloat, _ blur: CGFloat, _ dy: CGFloat, _ scale: CGFloat) {
    let s = NSShadow(); s.shadowColor = NSColor.black.withAlphaComponent(alpha)
    s.shadowBlurRadius = blur * scale; s.shadowOffset = NSSize(width: 0, height: dy * scale); s.set()
}

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let s = CGFloat(px) / 1024, small = px <= 64      // smallest sizes: thicker strokes, no shadows
    ctx.cgContext.scaleBy(x: s, y: s)

    let page = NSRect(x: 0, y: 0, width: 1024, height: 1024)
    NSGradient(colorsAndLocations: (rgb(92, 222, 112), 0), (rgb(40, 180, 84), 0.5), (rgb(10, 112, 62), 1))!
        .draw(in: page, angle: -80)
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.16), NSColor.white.withAlphaComponent(0)])!
        .draw(fromCenter: NSPoint(x: 400, y: 1010), radius: 0, toCenter: NSPoint(x: 400, y: 1010), radius: 640, options: [])

    // battery body: white outline and terminal on the right
    let line: CGFloat = small ? 62 : 44
    let shell = NSRect(x: 166, y: 332, width: 636, height: 360)
    let outline = NSBezierPath(roundedRect: shell, xRadius: 112, yRadius: 112)
    let pole = NSBezierPath(roundedRect: NSRect(x: 838, y: 440, width: 50, height: 144), xRadius: 25, yRadius: 25)
    isolated { rgb(4, 70, 40, 0.30).setFill(); outline.fill() }
    isolated {
        if !small { shadow(0.28, 26, -12, s) }
        outline.lineWidth = line
        NSColor.white.setStroke(); outline.stroke()
        NSColor.white.setFill(); pole.fill()
    }

    // charge: reaches the limit and stops
    let gap: CGFloat = small ? 58 : 54
    let inner = shell.insetBy(dx: gap, dy: gap), level = inner.width * 0.68
    let charge = NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: level, height: inner.height), xRadius: 62, yRadius: 62)
    isolated {
        charge.addClip()
        (small ? NSGradient(colors: [.white, .white])! : NSGradient(colors: [.white, rgb(206, 250, 214)])!).draw(in: inner, angle: -90)
    }

    // limit mark: crosses the battery from top to bottom
    let x = inner.minX + level + (small ? 48 : 40), w: CGFloat = small ? 60 : 36
    let mark = NSBezierPath(roundedRect: NSRect(x: x - w / 2, y: 236, width: w, height: 552), xRadius: w / 2, yRadius: w / 2)
    isolated {
        if !small { shadow(0.35, 18, -6, s) }
        rgb(255, 214, 10).setFill(); mark.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    for k in [1, 2] {
        try! draw(base * k).write(to: iconset.appendingPathComponent(k == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"))
    }
}
try! draw(1024).write(to: out.appendingPathComponent("anteprima.png"))
