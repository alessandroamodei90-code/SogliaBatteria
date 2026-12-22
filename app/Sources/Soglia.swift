import Foundation
import IOKit

struct Preset: Identifiable, Equatable {
    let id: String, name: String, detail: String, symbol: String, stop: Int
    static let all = [
        Preset(id: "home", name: "Sempre collegato", detail: "Si ferma al 70%", symbol: "house", stop: 70),
        Preset(id: "balanced", name: "Equilibrato", detail: "Si ferma all'80%", symbol: "leaf", stop: 80),
        Preset(id: "travel", name: "In mobilità", detail: "Carica fino al 100%", symbol: "bag", stop: 100),
    ]
}

/// Talks to SogliaBatteria.kext. The real value lives in the laptop's controller: the app reads it, it never remembers it.
@MainActor final class Soglia: ObservableObject {
    @Published var start: Int?
    @Published var stop: Int?
    @Published var kext = false
    @Published var busy = false
    @Published var error: String?
    @Published var charge: Int?
    @Published var plugged = false
    @Published var charging = false

    /// Charging restarts 5 points below the stop level, to avoid micro-cycles.
    nonisolated static func start(for stop: Int) -> Int { max(40, stop - 5) }

    func refresh() { send(["Refresh": true]) }
    func apply(stop: Int) { send(["ChargeStart": Self.start(for: stop), "ChargeStop": stop]) }

    private func send(_ command: [String: Any]) {
        readBattery()
        guard !busy else { return }
        busy = true
        let writing = command["ChargeStop"] != nil
        // The BIOS call can take a few tenths of a second: keep it off the UI thread.
        Task.detached {
            let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("SogliaBatteria"))
            var result = kIOReturnNoDevice, first: Int?, last: Int?
            if service != 0 {
                result = IORegistryEntrySetCFProperties(service, command as CFDictionary)
                func number(_ key: String) -> Int? {
                    (IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? NSNumber)?.intValue
                }
                first = number("ChargeStart"); last = number("ChargeStop")
                IOObjectRelease(service)
            }
            let found = service != 0, code = result, s = first, e = last
            await MainActor.run {
                self.kext = found; self.start = s; self.stop = e; self.busy = false
                if !found { self.error = "SogliaBatteria.kext non è caricato." }
                else if code != kIOReturnSuccess {
                    self.error = (writing ? "Soglia non impostata" : "Lettura non riuscita") + String(format: " (0x%08x).", UInt32(bitPattern: code))
                } else { self.error = nil }
            }
        }
    }

    func readBattery() {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard s != 0 else { return }
        defer { IOObjectRelease(s) }
        func value(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(s, key as CFString, nil, 0)?.takeRetainedValue() }
        if let now = value("AppleRawCurrentCapacity") as? Double, let full = value("AppleRawMaxCapacity") as? Double, full > 0 {
            charge = Int(now / full * 100)
        }
        plugged = value("ExternalConnected") as? Bool ?? false
        charging = value("IsCharging") as? Bool ?? false
    }
}
