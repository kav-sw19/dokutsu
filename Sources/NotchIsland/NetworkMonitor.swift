import AppKit
import Network
import NotchCore
import SystemConfiguration

/// Online/offline, Wi-Fi/Ethernet and VPN changes. Event-driven: NWPathMonitor plus a
/// SystemConfiguration store notification for tunnel interfaces.
final class NetworkMonitor {
    var onChange: ((NetChange) -> Void)?
    private(set) var state: NetState?
    private var path: NWPath?
    private var monitor: NWPathMonitor?
    private var store: SCDynamicStore?
    private var storeSource: CFRunLoopSource?
    private var settle: DispatchWorkItem?
    private var quietUntil = Date()
    private var wakeObserver: Any?

    private static let tunnelPattern = "State:/Network/Interface/(utun|ipsec|ppp|tun|tap|wg)[0-9]+/IPv4" as CFString

    func start() {
        guard monitor == nil else { return }
        // Interfaces come and go for a few seconds after launch and wake; stay quiet then.
        quietUntil = Date().addingTimeInterval(4)
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.quietUntil = Date().addingTimeInterval(8)
        }

        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.path = path
                self?.scheduleEvaluate()
            }
        }
        m.start(queue: .global(qos: .utility))
        monitor = m

        var context = SCDynamicStoreContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        store = SCDynamicStoreCreate(nil, "NotchIsland" as CFString, { _, _, info in
            guard let info else { return }
            let monitor = Unmanaged<NetworkMonitor>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async { monitor.scheduleEvaluate() }
        }, &context)
        if let store {
            SCDynamicStoreSetNotificationKeys(store, nil, [Self.tunnelPattern] as CFArray)
            storeSource = SCDynamicStoreCreateRunLoopSource(nil, store, 0)
            if let storeSource { CFRunLoopAddSource(CFRunLoopGetMain(), storeSource, .commonModes) }
        }
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        if let storeSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), storeSource, .commonModes) }
        storeSource = nil
        store = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        state = nil
    }

    /// Feed a state through the same rules (debug hook).
    func simulate(_ new: NetState) {
        let old = state ?? NetState(online: true, medium: .wifi, vpn: false)
        state = new
        if let change = NetRules.change(from: old, to: new) { onChange?(change) }
    }

    /// Paths flap while an interface comes up; compare once things settle.
    private func scheduleEvaluate() {
        settle?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.evaluate() }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func evaluate() {
        guard let path else { return }
        let medium: NetState.Medium =
            path.status != .satisfied ? .none :
            path.usesInterfaceType(.wiredEthernet) ? .ethernet :
            path.usesInterfaceType(.wifi) ? .wifi :
            path.usesInterfaceType(.cellular) ? .cellular : .other
        let new = NetState(online: path.status == .satisfied, medium: medium, vpn: vpnUp())
        let old = state
        state = new
        guard let old, Date() >= quietUntil, let change = NetRules.change(from: old, to: new) else { return }
        onChange?(change)
    }

    private func vpnUp() -> Bool {
        guard let store, let keys = SCDynamicStoreCopyKeyList(store, Self.tunnelPattern) as? [String] else { return false }
        return keys.contains { key in
            let name = key.split(separator: "/").dropLast().last.map(String.init) ?? ""
            guard NetRules.isVPNInterface(name),
                  let value = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                  let addresses = value["Addresses"] as? [String] else { return false }
            return !addresses.isEmpty
        }
    }
}
