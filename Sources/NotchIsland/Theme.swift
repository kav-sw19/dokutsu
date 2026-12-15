import AppKit
import SwiftUI

/// A colour that can be stored and edited (hex in the UI).
struct RGBA: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double = 1

    init(r: Double, g: Double, b: Double, a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }

    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        if s.count == 6 { s += "FF" }
        let v = UInt64(s, radix: 16) ?? 0xFFFFFFFF
        r = Double((v >> 24) & 0xFF) / 255; g = Double((v >> 16) & 0xFF) / 255
        b = Double((v >> 8) & 0xFF) / 255; a = Double(v & 0xFF) / 255
    }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        r = ns.redComponent; g = ns.greenComponent; b = ns.blueComponent; a = ns.alphaComponent
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var isLight: Bool { (0.299 * r + 0.587 * g + 0.114 * b) > 0.6 }
}

/// What the expanded island looks like. Rows and chips are tints of `text`, so any palette stays coherent.
struct Theme: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var background: RGBA
    var text: RGBA
    var accent: RGBA
    /// Translucent Liquid Glass material behind the expanded island, tinted with `background`.
    var glass: Bool = false
    var builtIn: Bool = false

    static let midnight = Theme(id: "midnight", name: "Midnight", background: RGBA(hex: "000000"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "0A84FF"), builtIn: true)
    static let builtIns: [Theme] = [
        midnight,
        Theme(id: "glass", name: "Liquid Glass", background: RGBA(r: 0, g: 0, b: 0, a: 0.45), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFFFFF"), glass: true, builtIn: true),
        Theme(id: "graphite", name: "Graphite", background: RGBA(hex: "1C1C1E"), text: RGBA(hex: "F2F2F7"), accent: RGBA(hex: "FF9F0A"), builtIn: true),
        Theme(id: "paper", name: "Paper", background: RGBA(hex: "F5F5F7"), text: RGBA(hex: "1D1D1F"), accent: RGBA(hex: "0071E3"), builtIn: true),
        Theme(id: "nord", name: "Nord", background: RGBA(hex: "2E3440"), text: RGBA(hex: "ECEFF4"), accent: RGBA(hex: "88C0D0"), builtIn: true),
        Theme(id: "dracula", name: "Dracula", background: RGBA(hex: "282A36"), text: RGBA(hex: "F8F8F2"), accent: RGBA(hex: "BD93F9"), builtIn: true),
        Theme(id: "rose", name: "Rosé Pine", background: RGBA(hex: "191724"), text: RGBA(hex: "E0DEF4"), accent: RGBA(hex: "EBBCBA"), builtIn: true),
        Theme(id: "solarized", name: "Solarized", background: RGBA(hex: "002B36"), text: RGBA(hex: "EEE8D5"), accent: RGBA(hex: "B58900"), builtIn: true),
        Theme(id: "forest", name: "Forest", background: RGBA(hex: "0F1A14"), text: RGBA(hex: "E3EFE6"), accent: RGBA(hex: "4ADE80"), builtIn: true),
    ]
}

enum FontStyle: String, CaseIterable, Identifiable {
    case system, rounded, monospaced, serif
    var id: String { rawValue }
    var label: String { rawValue == "monospaced" ? "Mono" : rawValue.capitalized }
    var design: Font.Design {
        switch self {
        case .system: .default
        case .rounded: .rounded
        case .monospaced: .monospaced
        case .serif: .serif
        }
    }
}

/// How the collapsed island looks on a notched Mac (a notchless pill always uses the theme).
enum CollapsedLook: String, CaseIterable, Identifiable {
    case black, theme, accent
    var id: String { rawValue }
    var label: String {
        switch self {
        case .black: "Black"
        case .theme: "Theme"
        case .accent: "Accent outline"
        }
    }
    var blurb: String {
        switch self {
        case .black: "Blends with the notch, like the iPhone's Dynamic Island."
        case .theme: "The sides take the theme's colours; the camera notch stays black in the middle."
        case .accent: "Black, with a thin glowing outline in your accent colour."
        }
    }
}

/// How the open island sits under the notch.
enum ExpandedStyle: String, CaseIterable, Identifiable {
    case attached, floating
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var blurb: String {
        self == .attached ? "Grows out of the notch as one shape, like the iPhone's Dynamic Island."
                          : "A rounded card drops just below the notch, which stays notch-sized."
    }
    /// Space between the notch and the card, and the card's tab row height.
    static let gap: CGFloat = 7
    static let cardTopRow: CGFloat = 34
}

enum IslandSize: String, CaseIterable, Identifiable {
    case compact, regular, large
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var widthScale: CGFloat { self == .compact ? 0.9 : self == .large ? 1.15 : 1 }
}

enum MotionFeel: String, CaseIterable, Identifiable {
    case snappy, smooth, bouncy, reduced
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    func animation(expanding: Bool) -> Animation {
        if self == .reduced || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .easeOut(duration: 0.18) }
        switch self {
        case .snappy: return expanding ? .spring(response: 0.3, dampingFraction: 0.9) : .spring(response: 0.26, dampingFraction: 1)
        case .bouncy: return expanding ? .spring(response: 0.45, dampingFraction: 0.68) : .spring(response: 0.36, dampingFraction: 0.85)
        default: return expanding ? .spring(response: 0.38, dampingFraction: 0.86) : .spring(response: 0.32, dampingFraction: 1)
        }
    }
}

/// The resolved look, handed to every view through the environment.
struct IslandStyle {
    var theme: Theme
    var accent: Color
    var fontDesign: Font.Design

    var text: Color { theme.text.color }
    var secondary: Color { theme.text.color.opacity(0.6) }
    var tertiary: Color { theme.text.color.opacity(0.4) }
    /// Row and chip fill; `hover` for the pointer-over state.
    var surface: Color { theme.text.color.opacity(theme.text.isLight ? 0.07 : 0.06) }
    var surfaceHover: Color { theme.text.color.opacity(0.12) }
    var track: Color { theme.text.color.opacity(0.18) }
    var isLight: Bool { !theme.text.isLight }

    static let standard = IslandStyle(theme: .midnight, accent: Theme.midnight.accent.color, fontDesign: .default)
}

private struct IslandStyleKey: EnvironmentKey { static let defaultValue = IslandStyle.standard }

extension EnvironmentValues {
    var islandStyle: IslandStyle {
        get { self[IslandStyleKey.self] }
        set { self[IslandStyleKey.self] = newValue }
    }
}

/// NSVisualEffectView for the Liquid Glass theme; forced active because the app never is.
struct GlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
