import Foundation
import notify

/// Tells the app that a Control Center button has changed the limit. It carries no data: the app reads the real value again.
enum Avviso {
    private static let nome = "local.sogliabatteria.cambiato"
    static func manda() { notify_post(nome) }
    static func ascolta(_ azione: @escaping @MainActor () -> Void) {
        var t: Int32 = 0
        notify_register_dispatch(nome, &t, .main) { _ in MainActor.assumeIsolated { azione() } }
    }
}
