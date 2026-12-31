import Foundation
import IOKit
import IOKit.ps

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
    /// Minutes left on battery. nil on the charger, or while macOS is still working it out.
    @Published var minutesLeft: Int?
    @Published var fnLock: Bool?
    /// The Fn+P mode. nil when the kext is older than 1.1 or the controller does not answer: the switch is then hidden.
    @Published var performance: Bool?
    /// True when TurboHWP.kext (0.1.2 or later) lets the app switch the full turbo: it then follows the performance mode.
    @Published var turboLinked = false
    @Published var modeBusy = false
    @Published var modeError: String?

    /// Charging restarts 5 points below the stop level, to avoid micro-cycles.
    nonisolated static func start(for stop: Int) -> Int { max(40, stop - 5) }

    /// One model for the menu bar and for Shortcuts, so both always show the same value.
    static let shared = Soglia()

    /// Called when the limit read from the controller is different from the last one.
    var onChange: (() -> Void)?

    func refresh() { Task { await send(["Refresh": true]) } }
    func apply(stop: Int) { Task { await set(stop: stop) } }
    /// Waits for the controller's answer. Used by Shortcuts, which must report the real outcome.
    func set(stop: Int) async { await send(["ChargeStart": Self.start(for: stop), "ChargeStop": stop]) }
    func read() async { await send(["Refresh": true]) }

    private func send(_ command: [String: Any]) async {
        readBattery()
        let writing = command["ChargeStop"] != nil
        if busy && !writing { return }
        while busy { try? await Task.sleep(for: .milliseconds(50)) }     // a write is never dropped
        busy = true
        // The BIOS call can take a few tenths of a second: keep it off the UI thread.
        let r = await Task.detached { Self.call(command) }.value
        let changed = stop != r.stop
        kext = r.found; start = r.start; stop = r.stop; busy = false
        if changed { onChange?() }
        if !r.found { error = "SogliaBatteria.kext non è caricato." }
        else if r.code != kIOReturnSuccess {
            error = (writing ? "Soglia non impostata" : "Lettura non riuscita") + String(format: " (0x%08x).", UInt32(bitPattern: r.code))
        } else { error = nil }
    }

    private struct Controls: Sendable { var code = kIOReturnNoDevice, performance: Int?, fnLock: Int? }
    private func show(_ r: Controls) {
        performance = r.performance.map { $0 == 1 }; fnLock = r.fnLock.map { $0 == 1 }
        if let on = performance { turboLinked = Self.syncTurbo(on); turbo.run(on && turboLinked) }     // mode unknown: leave the turbo as it is
    }

    /// Full turbo on with the performance mode, off without it. TurboHWP itself keeps it off on battery.
    /// False if the driver is missing or older than 0.1.2, which only root can switch.
    private let turbo = Turbo()
    /// The app is quitting: leave the driver with macOS's own preference.
    func stopTurboRule() { turbo.run(false) }

    nonisolated private static func syncTurbo(_ on: Bool) -> Bool {
        var value: Int32 = on ? 1 : 0
        return sysctlbyname("debug.turbohwp_on", nil, nil, &value, MemoryLayout<Int32>.size) == 0
    }

    func readControls() async {
        guard !modeBusy else { return }
        let r = await Task.detached { Self.controls(["ReadControls": true]) }.value
        if !modeBusy { show(r) }
    }
    /// Turning it on needs the charger, as in Huawei's own program. Turning it off is always allowed.
    func setPerformance(_ on: Bool) async {
        readBattery()
        if on && !plugged { modeError = "Collega l'alimentatore per attivare le prestazioni."; return }
        await setControl("PerformanceMode", on ? 1 : 0)
    }

    // MARK: On battery the performance mode goes off. It is never turned back on by itself.

    private var wasPlugged = true
    /// The charger's state from the battery driver; nil if it cannot be read, and then nothing is changed.
    var charger: () -> Bool? = {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard s != 0 else { return nil }
        defer { IOObjectRelease(s) }
        return IORegistryEntryCreateCFProperty(s, "ExternalConnected" as CFString, nil, 0)?.takeRetainedValue() as? Bool
    }
    private var powerSource: CFRunLoopSource?
    /// Follows the charger for as long as the app runs, with the panel closed too.
    func watchPower() {
        guard powerSource == nil else { return }
        let changed: IOPowerSourceCallbackType = { _ in Task { @MainActor in await Soglia.shared.powerChanged() } }
        if let source = IOPSNotificationCreateRunLoopSource(changed, nil)?.takeRetainedValue() {
            powerSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        Task { await powerChanged() }
    }
    func powerChanged() async {
        guard let now = charger() else { return }
        let unplugged = wasPlugged && !now
        wasPlugged = now
        // macOS notifies every change of charge: ask the controller only when it matters.
        guard !now, unplugged || performance == true else { return }
        try? await Task.sleep(for: .seconds(2))                     // a loose plug is not a disconnection
        guard charger() == false else { wasPlugged = true; return }
        await readControls()                                        // Fn+P may have changed it meanwhile
        while modeBusy { try? await Task.sleep(for: .milliseconds(50)) }
        if performance == true { await setPerformance(false) }
    }

    func setControl(_ name: String, _ value: Int) async {
        guard !modeBusy else { return }
        modeBusy = true
        let r = await Task.detached { Self.controls([name: value]) }.value
        modeBusy = false
        show(r)
        modeError = r.code == kIOReturnSuccess ? nil : "Il computer non ha accettato la modifica" + String(format: " (0x%08x).", UInt32(bitPattern: r.code))
    }
    nonisolated private static func controls(_ command: [String: Any]) -> Controls {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("SogliaBatteria"))
        guard service != 0 else { return Controls() }
        defer { IOObjectRelease(service) }
        let code = IORegistryEntrySetCFProperties(service, command as CFDictionary)
        func number(_ key: String) -> Int? {
            (IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? NSNumber)?.intValue
        }
        return Controls(code: code, performance: number("PerformanceMode"), fnLock: number("FnLock"))
    }

    private struct Reply: Sendable { var found = false, code = kIOReturnNoDevice, start: Int?, stop: Int? }

    nonisolated private static func call(_ command: [String: Any]) -> Reply {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("SogliaBatteria"))
        guard service != 0 else { return Reply() }
        defer { IOObjectRelease(service) }
        let code = IORegistryEntrySetCFProperties(service, command as CFDictionary)
        func number(_ key: String) -> Int? {
            (IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? NSNumber)?.intValue
        }
        return Reply(found: true, code: code, start: number("ChargeStart"), stop: number("ChargeStop"))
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
        minutesLeft = plugged ? nil : Self.minutes(IOPSGetTimeRemainingEstimate())
    }

    /// macOS's own estimate: steadier than the driver's, which jumps with every current reading.
    /// Negative values mean "unknown" (-1) or "on the charger" (-2).
    nonisolated static func minutes(_ seconds: Double) -> Int? { seconds > 0 ? Int((seconds / 60).rounded()) : nil }
    nonisolated static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h == 0 ? "\(m) min" : m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }
}
