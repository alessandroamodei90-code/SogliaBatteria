import WidgetKit
import SwiftUI
import AppIntents

// Three Control Center buttons (macOS 26), one for each charge profile. The active one is on.
// They run in a sandboxed extension: Controlli.entitlements lets it talk to SogliaBatteria.kext.

struct AttivaProfilo: SetValueIntent {
    static let title: LocalizedStringResource = "Attiva profilo di carica"
    static let isDiscoverable = false       // Shortcuts already has "Scegli profilo di carica"

    @Parameter(title: "Attivo") var value: Bool
    @Parameter(title: "Limite") var stop: Int
    init() {}
    init(stop: Int) { self.stop = stop }

    @MainActor func perform() async throws -> some IntentResult {
        // A profile is left by choosing another one: a click on the active one changes nothing.
        if value {
            let m = Soglia.shared
            await m.set(stop: stop)
            Avviso.manda()                          // the menu bar icon follows
            ControlCenter.shared.reloadAllControls()    // and the other two buttons too
            guard m.error == nil, m.stop == stop else { throw ErroreControllo.nonConfermato }
        }
        return .result()
    }
}

enum ErroreControllo: Error, CustomLocalizedStringResourceConvertible {
    case nonConfermato
    var localizedStringResource: LocalizedStringResource { "Il computer non ha confermato il nuovo limite." }
}

struct LimiteAttivo: ControlValueProvider {
    let stop: Int
    var previewValue: Bool { stop == 80 }
    @MainActor func currentValue() async throws -> Bool {
        await Soglia.shared.read()
        return Soglia.shared.stop == stop
    }
}

private func controllo(_ p: Preset) -> some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "local.sogliabatteria." + p.id, provider: LimiteAttivo(stop: p.stop)) { on in
        ControlWidgetToggle(isOn: on, action: AttivaProfilo(stop: p.stop)) {
            Label(p.name, systemImage: p.symbol)
        } valueLabel: { _ in Text("\(p.stop)%") }
        .tint(.green)
    }
    .displayName(LocalizedStringResource(stringLiteral: p.name))
    .description(LocalizedStringResource(stringLiteral: p.detail))
}

struct ControlloCollegato: ControlWidget { var body: some ControlWidgetConfiguration { controllo(Preset.all[0]) } }
struct ControlloEquilibrato: ControlWidget { var body: some ControlWidgetConfiguration { controllo(Preset.all[1]) } }
struct ControlloMobilita: ControlWidget { var body: some ControlWidgetConfiguration { controllo(Preset.all[2]) } }

@main struct Controlli: WidgetBundle {
    var body: some Widget { ControlloCollegato(); ControlloEquilibrato(); ControlloMobilita() }
}
