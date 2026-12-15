import AppKit
import IOKit.ps
import NotchCore

// MARK: - System stats (sampled only while on screen)

final class SystemStats: ObservableObject {
    @Published private(set) var cpu: Double = 0      // 0...1
    @Published private(set) var memory: Double = 0   // 0...1
    private var timer: Timer?
    private var lastTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    /// Called when the row appears; sampling stops when it disappears.
    func start() {
        guard timer == nil else { return }
        sample()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() { timer?.invalidate(); timer = nil; lastTicks = nil }

    private func sample() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        if ok == KERN_SUCCESS {
            let t = (UInt64(info.cpu_ticks.0), UInt64(info.cpu_ticks.1), UInt64(info.cpu_ticks.2), UInt64(info.cpu_ticks.3))
            if let last = lastTicks {
                let busy = Double((t.0 - last.user) + (t.1 - last.system) + (t.3 - last.nice))
                let total = busy + Double(t.2 - last.idle)
                if total > 0 { cpu = busy / total }
            }
            lastTicks = (t.0, t.1, t.2, t.3)
        }
        var vm = vm_statistics64()
        var vmCount = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let vmOK = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &vmCount) }
        }
        if vmOK == KERN_SUCCESS {
            let page = Double(vm_kernel_page_size)
            let used = Double(UInt64(vm.active_count) + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * page
            memory = min(1, used / Double(ProcessInfo.processInfo.physicalMemory))
        }
    }
}

// MARK: - Mac battery (read when shown)

struct MacBatteryInfo: Equatable {
    var percent: Int
    var charging: Bool
    var onAC: Bool
    /// Minutes to empty (on battery) or to full (charging); nil while macOS is still estimating.
    var minutesLeft: Int?
}

enum MacBattery {
    static func read() -> MacBatteryInfo? {
        guard let state = ChargerMonitor.read(),
              let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        var minutes: Int?
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let key = state.charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            if let m = d[key] as? Int, m > 0 { minutes = m }
        }
        return MacBatteryInfo(percent: state.percent, charging: state.charging, onAC: state.onAC, minutesLeft: minutes)
    }
}

// MARK: - World clock

enum WorldClock {
    /// A short list of common cities; the time zone id is what's stored.
    static let cities: [(name: String, zone: String)] = [
        ("London", "Europe/London"), ("Paris", "Europe/Paris"), ("Berlin", "Europe/Berlin"), ("Dubai", "Asia/Dubai"),
        ("Mumbai", "Asia/Kolkata"), ("Colombo", "Asia/Colombo"), ("Singapore", "Asia/Singapore"), ("Hong Kong", "Asia/Hong_Kong"),
        ("Tokyo", "Asia/Tokyo"), ("Sydney", "Australia/Sydney"), ("Auckland", "Pacific/Auckland"), ("Honolulu", "Pacific/Honolulu"),
        ("Los Angeles", "America/Los_Angeles"), ("Denver", "America/Denver"), ("Chicago", "America/Chicago"),
        ("New York", "America/New_York"), ("São Paulo", "America/Sao_Paulo"), ("Johannesburg", "Africa/Johannesburg"),
    ]

    static func name(for zone: String) -> String {
        cities.first { $0.zone == zone }?.name ?? zone.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? zone
    }
}

// MARK: - Extra quick actions

extension QuickActions {
    /// Locks the screen straight away (the same call the menu bar's Lock Screen uses).
    func lockScreen() {
        typealias LockFn = @convention(c) () -> Void
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let sym = dlsym(handle, "SACLockScreenImmediate") else { return }
        unsafeBitCast(sym, to: LockFn.self)()
    }

    /// The system Screenshot tool; captures go to the usual folder, where the screenshot shelf picks them up.
    func screenshot() {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"), configuration: .init())
    }

    func sleepDisplay() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }

    /// Flips Light/Dark through System Events (macOS asks for permission the first time).
    func toggleDarkMode() {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")?
                .executeAndReturnError(&error)
            if let error { NSLog("NotchIsland: dark mode toggle failed: \(error)") }
        }
    }
}
