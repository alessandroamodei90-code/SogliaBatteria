import AppIntents

// Actions for Shortcuts, Siri and Spotlight. They run inside the app, without opening a window.

enum Profilo: String, AppEnum {
    case home, balanced, travel

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Profilo di carica"
    static let caseDisplayRepresentations: [Profilo: DisplayRepresentation] = [
        .home: DisplayRepresentation(title: "Sempre collegato", subtitle: "Si ferma al 70%", image: .init(systemName: "house")),
        .balanced: DisplayRepresentation(title: "Equilibrato", subtitle: "Si ferma all'80%", image: .init(systemName: "leaf")),
        .travel: DisplayRepresentation(title: "In mobilità", subtitle: "Carica fino al 100%", image: .init(systemName: "bag")),
    ]
    var stop: Int { Preset.all.first { $0.id == rawValue }!.stop }
}

struct ErroreSoglia: Error, CustomLocalizedStringResourceConvertible {
    let testo: String
    var localizedStringResource: LocalizedStringResource { "\(testo)" }
}

/// Writes the limit and trusts only the value read back from the controller.
@MainActor private func imposta(_ stop: Int) async throws -> Int {
    let m = Soglia.shared
    await m.set(stop: stop)
    if let e = m.error { throw ErroreSoglia(testo: e) }
    guard let letto = m.stop, letto == stop else { throw ErroreSoglia(testo: "Il computer non ha confermato il nuovo limite.") }
    return letto
}

struct ScegliProfilo: AppIntent {
    static let title: LocalizedStringResource = "Scegli profilo di carica"
    static let description = IntentDescription("Imposta il limite di carica della batteria con uno dei tre profili.")
    static let openAppWhenRun = false

    @Parameter(title: "Profilo") var profilo: Profilo
    static var parameterSummary: some ParameterSummary { Summary("Usa il profilo \(\.$profilo)") }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let v = try await imposta(profilo.stop)
        return .result(value: v, dialog: "Limite di carica impostato al \(v)%.")
    }
}

struct ImpostaLimite: AppIntent {
    static let title: LocalizedStringResource = "Imposta limite di carica"
    static let description = IntentDescription("Imposta un limite di carica della batteria a scelta, dal 50% al 100%.")
    static let openAppWhenRun = false

    @Parameter(title: "Limite", default: 80, controlStyle: .stepper, inclusiveRange: (50, 100)) var limite: Int
    static var parameterSummary: some ParameterSummary { Summary("Imposta il limite di carica al \(\.$limite)%") }

    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard (50...100).contains(limite) else { throw ErroreSoglia(testo: "Il limite deve essere tra 50% e 100%.") }
        let v = try await imposta(limite)
        return .result(value: v, dialog: "Limite di carica impostato al \(v)%.")
    }
}

struct LeggiLimite: AppIntent {
    static let title: LocalizedStringResource = "Leggi limite di carica"
    static let description = IntentDescription("Restituisce il limite di carica attuale della batteria.")
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let m = Soglia.shared
        await m.read()
        if let e = m.error { throw ErroreSoglia(testo: e) }
        guard let v = m.stop else { throw ErroreSoglia(testo: "Limite non disponibile.") }
        return .result(value: v, dialog: "Il limite di carica è al \(v)%.")
    }
}

struct ComandiSoglia: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .lime
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ScegliProfilo(),
                    phrases: ["Imposta \(.applicationName) su \(\.$profilo)", "Scegli il profilo di \(.applicationName)"],
                    shortTitle: "Profilo di carica", systemImageName: "battery.75percent")
        AppShortcut(intent: LeggiLimite(),
                    phrases: ["Qual è il limite di \(.applicationName)", "Leggi \(.applicationName)"],
                    shortTitle: "Limite attuale", systemImageName: "gauge.with.needle")
    }
}
