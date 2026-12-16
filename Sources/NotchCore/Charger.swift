import Foundation

public struct ChargerState: Equatable {
    public var onAC: Bool
    public var percent: Int
    public var charging: Bool
    public var charged: Bool

    public init(onAC: Bool, percent: Int, charging: Bool, charged: Bool) {
        self.onAC = onAC
        self.percent = percent
        self.charging = charging
        self.charged = charged
    }
}

public struct ChargerMessage: Equatable {
    public enum Tone: Equatable { case good, warning, neutral }

    public var title: String
    public var symbol: String
    public var tone: Tone

    /// The title split for the island's two wings.
    public var parts: PopupTitle { PopupTitle(title) }
}

/// A pop-up title split at its first " · " so each half sits in one wing of the island:
/// "Charging · 79%" becomes "Charging" and "79%". The trailing part starts with a capital ("unplug" → "Unplug").
public struct PopupTitle: Equatable {
    public static let separator = " · "

    public var lead: String
    public var trail: String?

    public init(_ title: String) {
        guard let range = title.range(of: Self.separator) else { lead = title; trail = nil; return }
        lead = String(title[..<range.lowerBound])
        let rest = title[range.upperBound...]
        trail = rest.isEmpty ? nil : rest.prefix(1).uppercased() + rest.dropFirst()
    }

    /// The trailing part is a number (a percentage), shown as a value rather than a state word.
    public var trailIsValue: Bool { trail?.first?.isNumber == true }
}

public enum ChargerRules {
    /// What to say when the charger is plugged in or pulled out.
    public static func message(for s: ChargerState) -> ChargerMessage {
        let percent = min(max(s.percent, 0), 100)
        if s.onAC {
            if s.charged || percent >= 100 { return ChargerMessage(title: "Charged", symbol: "battery.100percent.bolt", tone: .good) }
            // Plugged in but held, e.g. Optimised Battery Charging stopping at 80%.
            if !s.charging { return ChargerMessage(title: "Connected · \(percent)%", symbol: "powerplug.fill", tone: .good) }
            return ChargerMessage(title: "Charging · \(percent)%", symbol: "battery.100percent.bolt", tone: .good)
        }
        return ChargerMessage(title: "On battery · \(percent)%", symbol: batterySymbol(percent), tone: percent <= 20 ? .warning : .neutral)
    }

    public static func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

extension ChargerRules {
    /// True once per charge when the battery reaches the chosen level (80–100) while plugged in.
    public static func shouldAnnounceFull(level: Int, state: ChargerState, alreadyAnnounced: Bool) -> Bool {
        level > 0 && state.onAC && !alreadyAnnounced && (state.percent >= level || state.charged)
    }

    public static func fullMessage(level: Int) -> ChargerMessage {
        ChargerMessage(title: level >= 100 ? "Fully charged · unplug" : "Charged to \(level)% · unplug", symbol: "battery.100percent", tone: .good)
    }
}
