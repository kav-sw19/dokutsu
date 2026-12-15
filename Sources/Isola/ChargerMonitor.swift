import Foundation
import IOKit.ps
import notify
import NotchCore

/// Fires when the charger is plugged in or pulled out. Uses the power-source notification
/// (com.apple.system.powersources.source), which only fires on AC/battery switches, not on every
/// percentage change, so nothing runs in between.
final class ChargerMonitor {
    var onChange: ((ChargerState) -> Void)?
    private var token: Int32 = NOTIFY_TOKEN_INVALID
    private var lastOnAC: Bool?

    /// "Charged to X%": percentage updates are only subscribed to while a level is chosen.
    var onFull: ((Int) -> Void)?
    private var fullLevel = 0
    private var fullSource: CFRunLoopSource?
    private var announcedFull = false

    func watchFullCharge(level: Int) {
        fullLevel = level
        if level == 0 {
            if let fullSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), fullSource, .defaultMode) }
            fullSource = nil
            return
        }
        guard fullSource == nil else { checkFull(); return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        fullSource = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<ChargerMonitor>.fromOpaque(ctx).takeUnretainedValue().checkFull()
        }, context)?.takeRetainedValue()
        if let fullSource { CFRunLoopAddSource(CFRunLoopGetMain(), fullSource, .defaultMode) }
        // Already at or above the level when switched on: don't announce until the next charge.
        if let s = Self.read(), s.onAC, s.percent >= level { announcedFull = true }
    }

    private func checkFull() {
        guard let s = Self.read() else { return }
        if !s.onAC { announcedFull = false; return }
        if ChargerRules.shouldAnnounceFull(level: fullLevel, state: s, alreadyAnnounced: announcedFull) {
            announcedFull = true
            onFull?(fullLevel)
        }
    }

    func start() {
        guard token == NOTIFY_TOKEN_INVALID else { return }
        lastOnAC = Self.read()?.onAC
        notify_register_dispatch(kIOPSNotifyPowerSource, &token, .main) { [weak self] _ in
            // The battery details settle a moment after the switch.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.changed() }
        }
    }

    func stop() {
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
        token = NOTIFY_TOKEN_INVALID
    }

    private func changed() {
        guard let state = Self.read(), state.onAC != lastOnAC else { return }
        lastOnAC = state.onAC
        onChange?(state)
    }

    /// Nil on Macs without a battery.
    static func read() -> ChargerState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        let onAC = (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) == kIOPMACPowerKey
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            return ChargerState(onAC: onAC, percent: max > 0 ? current * 100 / max : current,
                                charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                                charged: d[kIOPSIsChargedKey] as? Bool ?? false)
        }
        return nil
    }
}
