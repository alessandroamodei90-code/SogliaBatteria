import AppKit

/// Menu bar icon: a battery holding the preset's symbol, or the number for a custom limit.
enum BarIcon {
    static func label(_ stop: Int?) -> String {
        guard let stop else { return "Soglia batteria: limite non disponibile" }
        let name = Preset.all.first { $0.stop == stop }?.name ?? "Personalizzato"
        return "Soglia batteria: \(name), \(stop)%"
    }

    static func image(_ stop: Int?) -> NSImage {
        let img = NSImage(size: NSSize(width: 29, height: 16), flipped: false) { _ in
            NSColor.black.set()
            let shell = NSRect(x: 0.75, y: 1.25, width: 24.5, height: 13.5)
            let outline = NSBezierPath(roundedRect: shell, xRadius: 4.2, yRadius: 4.2)
            outline.lineWidth = 1.3
            outline.stroke()
            NSBezierPath(roundedRect: NSRect(x: 26.6, y: 5.6, width: 1.8, height: 4.8), xRadius: 0.9, yRadius: 0.9).fill()
            let c = NSPoint(x: shell.midX, y: shell.midY)
            if let stop, !Preset.all.contains(where: { $0.stop == stop }) {
                let a: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .bold)]
                let t = "\(stop)" as NSString, s = t.size(withAttributes: a)
                t.draw(at: NSPoint(x: c.x - s.width / 2, y: c.y - s.height / 2), withAttributes: a)
            } else {
                let symbol = Preset.all.first { $0.stop == stop }.map { $0.symbol + ".fill" } ?? "questionmark"
                let conf = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
                if let s = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(conf) {
                    s.draw(in: NSRect(x: c.x - s.size.width / 2, y: c.y - s.size.height / 2, width: s.size.width, height: s.size.height))
                }
            }
            return true
        }
        img.isTemplate = true     // the system tints it for light and dark menu bars
        img.accessibilityDescription = label(stop)
        return img
    }
}
