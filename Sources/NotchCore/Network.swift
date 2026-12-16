import Foundation

public struct NetState: Equatable {
    public enum Medium: String { case wifi, ethernet, cellular, other, none }

    public var online: Bool
    public var medium: Medium
    public var vpn: Bool

    public init(online: Bool, medium: Medium, vpn: Bool) {
        self.online = online
        self.medium = medium
        self.vpn = vpn
    }
}

public struct NetChange: Equatable {
    public enum Tone: Equatable { case good, bad, neutral }

    public var title: String
    public var symbol: String
    public var tone: Tone

    /// The title split for the island's two wings.
    public var parts: PopupTitle { PopupTitle(title) }
}

public enum NetRules {
    /// What to announce when the network moves from `old` to `new`, or nil when nothing worth saying changed.
    /// Going offline or online wins over a VPN change, which wins over switching Wi-Fi/Ethernet.
    public static func change(from old: NetState, to new: NetState) -> NetChange? {
        if old.online && !new.online { return NetChange(title: "Offline", symbol: "wifi.slash", tone: .bad) }
        if !old.online && new.online {
            return NetChange(title: "Back online" + label(new.medium).map { " · \($0)" }.orEmpty, symbol: symbol(new.medium), tone: .good)
        }
        guard new.online else { return nil }
        if old.vpn != new.vpn {
            return new.vpn
                ? NetChange(title: "VPN connected", symbol: "lock.shield.fill", tone: .good)
                : NetChange(title: "VPN disconnected", symbol: "shield.slash.fill", tone: .neutral)
        }
        if old.medium != new.medium, let name = label(new.medium) {
            return NetChange(title: "Switched to \(name)", symbol: symbol(new.medium), tone: .neutral)
        }
        return nil
    }

    /// Tunnel interfaces that carry an IPv4 address mean a VPN is up. macOS keeps several utun
    /// interfaces for its own services, but those only have IPv6 link-local addresses.
    public static func isVPNInterface(_ name: String) -> Bool {
        ["utun", "ipsec", "ppp", "tun", "tap", "wg"].contains { prefix in
            name.hasPrefix(prefix) && name.dropFirst(prefix.count).allSatisfy(\.isNumber) && name.count > prefix.count
        }
    }

    static func label(_ medium: NetState.Medium) -> String? {
        switch medium {
        case .wifi: "Wi-Fi"
        case .ethernet: "Ethernet"
        case .cellular: "Personal Hotspot"
        case .other, .none: nil
        }
    }

    static func symbol(_ medium: NetState.Medium) -> String {
        switch medium {
        case .wifi: "wifi"
        case .ethernet: "cable.connector"
        case .cellular: "personalhotspot"
        case .other, .none: "network"
        }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}
