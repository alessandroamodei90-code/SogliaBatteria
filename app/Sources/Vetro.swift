import SwiftUI

// Liquid Glass (macOS 26). Sui sistemi precedenti si usano i materiali traslucidi normali.

/// Fondo traslucido della finestra: lascia intravedere la scrivania.
struct WindowGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

extension View {
    /// Vetro vero: per comandi e barre che stanno sopra il contenuto.
    @ViewBuilder func glass<S: Shape>(in shape: S) -> some View {
        if #available(macOS 26, *) { glassEffect(.regular, in: shape) } else { background(.regularMaterial, in: shape) }
    }
    @ViewBuilder func glassButton() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
    }
    @ViewBuilder func glassProminentButton() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glassProminent) } else { buttonStyle(.borderedProminent) }
    }
    /// Scheda di contenuto: un velo leggero sul vetro della finestra, così testi e grafici restano leggibili.
    func glassCard(_ radius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let veil = Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.07) : NSColor(white: 1, alpha: 0.55)
        })
        return background(veil, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.06)))
    }
    /// Riga che si sceglie: vetro che reagisce al clic, colorato quando è attiva.
    @ViewBuilder func glassChoice(_ on: Bool, radius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(on ? .regular.tint(.accentColor).interactive() : .regular.interactive(), in: shape)
        } else {
            background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary.opacity(0.6)), in: shape)
        }
    }
}
