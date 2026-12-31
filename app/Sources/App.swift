import SwiftUI
import ServiceManagement
import WidgetKit

struct Panel: View {
    @ObservedObject var model: Soglia
    @State private var custom = 80.0
    @State private var login = SMAppService.mainApp.status == .enabled

    private var status: String {
        let state = model.charging ? "in carica" : model.plugged ? "collegata, non in carica" : "a batteria"
        return "Carica reale \(model.charge.map { "\($0)%" } ?? "–"), \(state)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.stop.map { "Limite di carica: \($0)%" } ?? "Limite di carica: –").font(.headline)
                Text(status).font(.subheadline).foregroundStyle(.secondary)
                if !model.plugged {
                    Text("Durata stimata: \(model.minutesLeft.map { "circa " + Soglia.duration($0) } ?? "calcolo in corso…")")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if let s = model.start, let e = model.stop, e > s {
                    Text("Riparte sotto il \(s)%").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 8) { ForEach(Preset.all) { row($0) } }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Personalizzato")
                    Spacer()
                    Text("\(Int(custom))%").monospacedDigit()
                    Button("Applica") { model.apply(stop: Int(custom)) }.glassButton().disabled(Int(custom) == model.stop)
                }
                Slider(value: $custom, in: 50...100, step: 5).accessibilityLabel("Limite personalizzato")
            }
            .padding(12).glass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .disabled(!model.kext || model.busy)
            controls
            if let e = model.error {
                Label(e, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Toggle("Apri al login", isOn: $login).toggleStyle(.checkbox)
                    .onChange(of: login) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { login = SMAppService.mainApp.status == .enabled }
                    }
                Spacer()
                Button("Esci") { NSApp.terminate(nil) }.glassButton()
            }
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { model.refresh() }
        .onChange(of: model.stop, initial: true) { _, v in if let v, v >= 50 { custom = Double(v) } }
        .task { while !Task.isCancelled { model.readBattery(); await model.readControls(); try? await Task.sleep(for: .seconds(5)) } }
    }

    /// Each control is shown only if the laptop's controller answers for it.
    @ViewBuilder private var controls: some View {
        if model.performance != nil || model.fnLock != nil {
            VStack(alignment: .leading, spacing: 10) {
                if let on = model.performance {
                    VStack(alignment: .leading, spacing: 3) {
                        toggle("Modalità prestazioni", "gauge.with.dots.needle.67percent", on) { await model.setPerformance($0) }
                            .disabled(!on && !model.plugged)
                        note(!on && !model.plugged ? "Disponibile con l'alimentatore collegato; a batteria si spegne da sola" : model.turboLinked ? "Turbo pieno fino a 4,4 GHz e ventole più veloci sotto sforzo"
                                : "Come Fn+P: ventole più veloci sotto sforzo, stessa potenza")
                    }
                }
                if let on = model.fnLock {
                    toggle("Blocco Fn", "fn", on) { await model.setControl("FnLock", $0 ? 1 : 0) }
                }
                if let e = model.modeError { note(e) }
            }
            .disabled(model.modeBusy)
            .padding(12).glass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
    private func note(_ t: String) -> some View {
        Text(t).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    private func toggle(_ name: String, _ symbol: String, _ on: Bool, _ set: @escaping (Bool) async -> Void) -> some View {
        Toggle(isOn: Binding(get: { on }, set: { v in Task { await set(v) } })) {
            Label(name, systemImage: symbol).frame(maxWidth: .infinity, alignment: .leading)
        }.toggleStyle(.switch)
    }

    private func row(_ p: Preset) -> some View {
        let on = model.stop == p.stop
        return Button { model.apply(stop: p.stop) } label: {
            HStack(spacing: 10) {
                Image(systemName: p.symbol).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).fontWeight(.medium)
                    Text(p.detail).font(.caption).foregroundStyle(on ? AnyShapeStyle(.white.opacity(0.9)) : AnyShapeStyle(.secondary))
                }
                Spacer()
                if on { Image(systemName: "checkmark") }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .contentShape(Rectangle())
            .glassChoice(on)
        }
        .buttonStyle(.plain)
        .disabled(!model.kext || model.busy)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

@main struct SogliaApp: App {
    @ObservedObject private var model = Soglia.shared
    init() {
        // Visual check: SogliaBatteria --snapshot file.png [stop]
        let a = CommandLine.arguments
        // and SogliaBatteria --barra file.png: every menu bar icon, enlarged 6 times
        if let i = a.firstIndex(of: "--barra"), i + 1 < a.count { Self.barSheet(a[i + 1]); exit(0) }
        guard let i = a.firstIndex(of: "--snapshot"), i + 1 < a.count else {
            // keep the Control Center buttons and the menu bar in step, whoever changes the limit
            if #available(macOS 26.0, *) { Soglia.shared.onChange = { ControlCenter.shared.reloadAllControls() } }
            Avviso.ascolta { Soglia.shared.refresh() }
            NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Soglia.shared.stopTurboRule() }
            }
            return
        }
        let m = Soglia(); m.readBattery()
        if i + 2 < a.count, let v = Int(a[i + 2]) { m.kext = true; m.stop = v; m.start = Soglia.start(for: v) }
        else { m.error = "SogliaBatteria.kext non è caricato." }
        if a.contains("--prestazioni") { m.performance = true; m.fnLock = false; m.plugged = true; m.turboLinked = a.contains("--turbo") }
        _ = NSApplication.shared
        let host = NSHostingView(rootView: Panel(model: m).background(Color(nsColor: .windowBackgroundColor)))
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        w.contentView = host
        // the view asks for the real state right away: draw before that
        host.layoutSubtreeIfNeeded()
        m.busy = true; host.layoutSubtreeIfNeeded()     // a second pass: the first one leaves the background out
        if let r = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[i + 1]))
        }
        exit(0)
    }
    static func barSheet(_ path: String) {
        let stops: [Int?] = [70, 80, 100, 85, nil], k = 6.0
        let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 5 * 200, pixelsHigh: 170, bitsPerSample: 8, samplesPerPixel: 4,
                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 1000, height: 170).fill()
        for (n, s) in stops.enumerated() {
            let im = BarIcon.image(s), x = Double(n) * 200 + 12
            im.draw(in: NSRect(x: x, y: 60, width: im.size.width * k, height: im.size.height * k))
            im.draw(in: NSRect(x: x + 60, y: 14, width: im.size.width * 2, height: im.size.height * 2))
        }
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    var body: some Scene {
        MenuBarExtra { Panel(model: model) } label: {
            Image(nsImage: BarIcon.image(model.stop))
                .accessibilityLabel(BarIcon.label(model.stop))
                .help(BarIcon.label(model.stop))
                .task { model.refresh(); await model.readControls(); model.watchPower() }     // real threshold at launch, and the turbo in step with the mode
        }
        .menuBarExtraStyle(.window)
    }
}
