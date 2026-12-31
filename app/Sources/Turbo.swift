import Darwin

/// Shares the power budget while the performance mode is on (TurboHWP.kext 0.1.3 or later).
/// Few busy cores: energy preference 0, the full 4.4 GHz. Nearly all busy: macOS's own preference, because at the 35 W limit
/// the fast cores would otherwise starve the efficient ones (measured: 17% less work).
@MainActor final class Turbo {
    nonisolated static let full: Int32 = 0, system: Int32 = -1
    private var task: Task<Void, Never>?

    /// False if the driver is missing or has no such setting.
    @discardableResult nonisolated static func set(_ value: Int32) -> Bool {
        var v = value
        return sysctlbyname("debug.turbohwp_epp", nil, nil, &v, MemoryLayout<Int32>.size) == 0
    }

    func run(_ on: Bool) {
        if !on { task?.cancel(); task = nil; Self.set(Self.system); return }
        guard task == nil, Self.set(Self.system) else { return }
        task = Task.detached(priority: .userInitiated) {
            var load = Load(), rule = Rule()
            _ = load.busy()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(100))
                guard !Task.isCancelled, let busy = load.busy() else { continue }
                if let value = rule.next(busy) { await self.apply(value) }
            }
        }
    }
    /// On the main actor, like `run`: a value decided just before the mode went off is dropped.
    private func apply(_ value: Int32) { if task != nil { Self.set(value) } }

    /// Changes at once under heavy load, goes back after two quiet readings. Waiting before the change was tried: not worth it.
    struct Rule {
        private(set) var value = Turbo.system
        private var quiet = 0
        /// busy: 0...1; 0.6 is about 7 of 12 logical cores. Returns the new value only when it changes.
        mutating func next(_ busy: Double) -> Int32? {
            var wanted = value
            if busy > 0.6 { quiet = 0; wanted = Turbo.system }
            else if busy < 0.56 { quiet += 1; if quiet >= 2 { wanted = Turbo.full } }
            else { quiet = 0 }
            defer { value = wanted }
            return wanted == value ? nil : wanted
        }
    }

    /// Share of all the cores in use since the previous call.
    struct Load {
        private let host = mach_host_self()
        private var used: UInt32 = 0, total: UInt32 = 0
        mutating func busy() -> Double? {
            var info = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
            let r = withUnsafeMutablePointer(to: &info) { p in
                p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) }
            }
            guard r == KERN_SUCCESS else { return nil }
            let t = info.cpu_ticks, u = t.0 &+ t.1 &+ t.3, all = u &+ t.2          // user, system, nice; 2 = idle
            defer { used = u; total = all }
            return all == total ? nil : Double(u &- used) / Double(all &- total)
        }
    }
}
