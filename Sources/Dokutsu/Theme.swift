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

    /// Relative luminance in linear sRGB.
    var luminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(with other: RGBA) -> Double {
        let l = luminance, r = other.luminance
        return (max(l, r) + 0.05) / (min(l, r) + 0.05)
    }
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
    /// A picture that fills the open island (Resources/Scenes/<scene>.jpg). Its subject sits on the right;
    /// the left is shaded so text stays readable.
    var scene: String? = nil

    static let midnight = Theme(id: "midnight", name: "Midnight", background: RGBA(hex: "000000"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "0A84FF"), builtIn: true)
    static let builtIns: [Theme] = [
        midnight,
        Theme(id: "glass", name: "Liquid Glass", background: RGBA(r: 0, g: 0, b: 0, a: 0.30), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFFFFF"), glass: true, builtIn: true),
        Theme(id: "graphite", name: "Graphite", background: RGBA(hex: "1C1C1E"), text: RGBA(hex: "F2F2F7"), accent: RGBA(hex: "FF9F0A"), builtIn: true),
        Theme(id: "paper", name: "Paper", background: RGBA(hex: "F5F5F7"), text: RGBA(hex: "1D1D1F"), accent: RGBA(hex: "0071E3"), builtIn: true),
        Theme(id: "nord", name: "Nord", background: RGBA(hex: "2E3440"), text: RGBA(hex: "ECEFF4"), accent: RGBA(hex: "88C0D0"), builtIn: true),
        Theme(id: "dracula", name: "Dracula", background: RGBA(hex: "282A36"), text: RGBA(hex: "F8F8F2"), accent: RGBA(hex: "BD93F9"), builtIn: true),
        Theme(id: "rose", name: "Rosé Pine", background: RGBA(hex: "191724"), text: RGBA(hex: "E0DEF4"), accent: RGBA(hex: "EBBCBA"), builtIn: true),
        Theme(id: "solarized", name: "Solarized", background: RGBA(hex: "002B36"), text: RGBA(hex: "EEE8D5"), accent: RGBA(hex: "B58900"), builtIn: true),
        Theme(id: "forest", name: "Forest", background: RGBA(hex: "0F1A14"), text: RGBA(hex: "E3EFE6"), accent: RGBA(hex: "4ADE80"), builtIn: true),
        Theme(id: "linen", name: "Linen", background: RGBA(hex: "FBF1DE"), text: RGBA(hex: "39261E"), accent: RGBA(hex: "973D20"), builtIn: true),
        Theme(id: "seafoam", name: "Seafoam", background: RGBA(hex: "DEF4ED"), text: RGBA(hex: "0B3434"), accent: RGBA(hex: "00615A"), builtIn: true),
        Theme(id: "ink", name: "Ink Blue", background: RGBA(hex: "091832"), text: RGBA(hex: "EBF4FF"), accent: RGBA(hex: "78CCFF"), builtIn: true),
        Theme(id: "mulberry", name: "Mulberry", background: RGBA(hex: "30132B"), text: RGBA(hex: "FFF0F8"), accent: RGBA(hex: "FF9FCA"), builtIn: true),
        Theme(id: "espresso", name: "Espresso", background: RGBA(hex: "291C19"), text: RGBA(hex: "FFF3E4"), accent: RGBA(hex: "F5BF80"), builtIn: true),
        Theme(id: "sumi", name: "Sumi", background: RGBA(hex: "16171B"), text: RGBA(hex: "EDE6D8"), accent: RGBA(hex: "E2553C"), builtIn: true),
        Theme(id: "washi", name: "Washi", background: RGBA(hex: "F3EDE2"), text: RGBA(hex: "2A2420"), accent: RGBA(hex: "B8371F"), builtIn: true),
    ]

    /// Picture themes. `background` is the scene's darkest tone, used while the picture loads and for the
    /// shading; the accent is picked from the picture.
    static let scenes: [Theme] = [
        Theme(id: "scene-blossom", name: "Cherry Blossom", background: RGBA(hex: "2A1A22"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FF8FB8"), builtIn: true, scene: "blossom"),
        Theme(id: "scene-otter", name: "Sea Otter", background: RGBA(hex: "06343A"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "5EE6D8"), builtIn: true, scene: "otter"),
        Theme(id: "scene-aurora", name: "Aurora", background: RGBA(hex: "050B18"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "6EF5A8"), builtIn: true, scene: "aurora"),
        Theme(id: "scene-koi", name: "Koi Pond", background: RGBA(hex: "0A2236"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FF8A3D"), builtIn: true, scene: "koi"),
        Theme(id: "scene-neon", name: "Neon Night", background: RGBA(hex: "120B1C"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FF4FD8"), builtIn: true, scene: "neon"),
        Theme(id: "scene-fox", name: "Autumn Fox", background: RGBA(hex: "1E0F06"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFB347"), builtIn: true, scene: "fox"),
        Theme(id: "scene-mooncat", name: "Moon Cat", background: RGBA(hex: "111529"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "BDBAFF"), builtIn: true, scene: "mooncat"),
        Theme(id: "scene-dunes", name: "Sunset Dunes", background: RGBA(hex: "28181D"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFAC6B"), builtIn: true, scene: "dunes"),
        Theme(id: "scene-jelly", name: "Moon Jelly", background: RGBA(hex: "02122B"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "78E8FF"), builtIn: true, scene: "jelly"),
        Theme(id: "scene-alpine", name: "Alpine Express", background: RGBA(hex: "0B2122"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFA59C"), builtIn: true, scene: "alpine"),
        Theme(id: "scene-cafe", name: "Rainy Café", background: RGBA(hex: "20120C"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFC78B"), builtIn: true, scene: "cafe"),
        Theme(id: "scene-hummingbird", name: "Hummingbird", background: RGBA(hex: "09211B"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "77F5BB"), builtIn: true, scene: "hummingbird"),
        Theme(id: "scene-torii", name: "Torii at Dusk", background: RGBA(hex: "0B1622"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FF8A63"), builtIn: true, scene: "torii"),
        Theme(id: "scene-lantern", name: "Snow Lantern", background: RGBA(hex: "0A1428"), text: RGBA(hex: "FFFFFF"), accent: RGBA(hex: "FFB861"), builtIn: true, scene: "lantern"),
    ]

    /// The scene picture, loaded once from the app's Resources/Scenes.
    var sceneImage: NSImage? { scene.flatMap(SceneImages.image) }
}

enum SceneImages {
    private static var cache: [String: NSImage] = [:]
    static func image(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Scenes")
            ?? Bundle.main.resourceURL?.appendingPathComponent("Scenes/\(name).jpg")
        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        cache[name] = image
        return image
    }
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

/// How the island's size is changing: opening or closing, or a collapsed island growing or shrinking.
enum IslandChange { case expand, collapse, grow, shrink }

enum MotionFeel: String, CaseIterable, Identifiable {
    case snappy, smooth, bouncy, reduced
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    /// The size spring. Closing and shrinking are critically damped and quicker than opening and growing;
    /// only growth gets a little give. Reduced snaps to the new size (nil), and the content crossfades instead.
    func animation(for change: IslandChange) -> Animation? {
        // (response, damping) for expand, collapse, grow, shrink.
        let springs: [(Double, Double)]
        switch self {
        case .reduced: return nil
        case .snappy: springs = [(0.30, 0.90), (0.24, 1), (0.26, 0.92), (0.22, 1)]
        case .smooth: springs = [(0.38, 0.86), (0.30, 1), (0.34, 0.88), (0.26, 1)]
        case .bouncy: springs = [(0.45, 0.68), (0.32, 1), (0.36, 0.72), (0.28, 1)]
        }
        let (response, damping) = switch change {
        case .expand: springs[0]
        case .collapse: springs[1]
        case .grow: springs[2]
        case .shrink: springs[3]
        }
        return .spring(response: response, dampingFraction: damping)
    }
}

/// The resolved look, handed to every view through the environment. Views use these tokens, never raw
/// `text.opacity(…)` or system colours, so every theme (dark, light, glass) stays legible and consistent.
struct IslandStyle {
    var theme: Theme
    var accent: Color
    var fontDesign: Font.Design

    var hasScene: Bool { theme.scene != nil }
    var variableBackdrop: Bool { hasScene || theme.glass }
    var isLight: Bool { !variableBackdrop && !theme.text.isLight }

    // Pictures and glass have a dark scrim. Never assume the accent contrasts with the artwork.
    var text: Color { variableBackdrop ? .white : theme.text.color }
    var secondary: Color { text.opacity(variableBackdrop ? 0.90 : 0.76) }
    /// Glyphs and disabled controls only, never information on its own.
    var tertiary: Color { text.opacity(variableBackdrop ? 0.74 : 0.52) }

    /// Keep the original accent on controls, but reserve extra contrast for small type over the
    /// ambient glow. This also covers dark custom accents on the black, collapsed notch.
    var accentText: Color {
        guard !variableBackdrop, RGBA(accent).contrast(with: theme.background) >= 7 else { return text }
        return accent
    }
    /// Row, field and tray fill. On light themes rows are white and lifted by `rowShadow` instead of tinted.
    var surface: Color { isLight ? .white : variableBackdrop ? .black.opacity(0.45) : text.opacity(0.07) }
    var surfaceHover: Color { text.opacity(isLight ? 0.06 : 0.12) }
    /// Control fill at rest and on hover (chips, capsule buttons, segments).
    var fill: Color { text.opacity(isLight ? 0.07 : 0.10) }
    var fillHover: Color { text.opacity(isLight ? 0.11 : 0.16) }
    /// Level bars, ring tracks and progress backgrounds.
    var track: Color { text.opacity(0.22) }
    var accentFill: Color { accent.opacity(0.18) }
    /// Text on a filled accent: black on light accents (Liquid Glass's white, yellows), white otherwise.
    var onAccent: Color {
        RGBA(accent).contrast(with: RGBA(r: 0, g: 0, b: 0)) >= 4.5 ? .black : .white
    }
    /// A hairline lift for rows on light themes (none on dark, where the fill separates).
    var rowShadow: Color { isLight ? .black.opacity(0.06) : .clear }

    static let standard = IslandStyle(theme: .midnight, accent: Theme.midnight.accent.color, fontDesign: .default)
}

/// Sizes shared by every island view, so the whole island reads as one system.
enum IslandMetrics {
    // Spacing scale: 2 / 4 / 6 / 8 / 12 / 16.
    /// Visible inset from the island's edge to its content, on every side.
    static let inset: CGFloat = 12
    static let homeSpacing: CGFloat = 8
    static let listSpacing: CGFloat = 4
    static let belowTabs: CGFloat = 6
    static let contentBottom: CGFloat = 12

    /// Heights.
    static let row: CGFloat = 30
    static let listRow: CGFloat = 28
    static let field: CGFloat = 28
    static let control: CGFloat = 24
    static let segment: CGFloat = 22
    static let tabButton = CGSize(width: 28, height: 24)
    static let iconHit: CGFloat = 24

    /// Corner radii. Nested corners stay concentric: island 24 = row 12 + inset 12.
    static let islandRadius: CGFloat = 24
    static let rowRadius: CGFloat = 12
    static let innerRadius: CGFloat = 8
    static let thumbRadius: CGFloat = 4
}

/// The type ramp (system font, honouring the chosen design through `.fontDesign`).
enum IslandType {
    static let title = Font.system(size: 15, weight: .semibold)
    static let headline = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 12)
    static let bodyEmphasis = Font.system(size: 12, weight: .medium)
    static let label = Font.system(size: 11, weight: .medium)
    static let segment = Font.system(size: 11, weight: .semibold)
    static let caption = Font.system(size: 10).monospacedDigit()
}

/// Shared timings. One strong ease-out for UI; exits shorter than entrances.
enum Motion {
    static let easeOut = (0.23, 1.0, 0.32, 1.0)
    static func curve(_ duration: Double) -> Animation {
        .timingCurve(easeOut.0, easeOut.1, easeOut.2, easeOut.3, duration: duration)
    }
    static let fade = curve(0.2)
    static let exit = curve(0.12)
    static let press = curve(0.16)
    static let level = curve(0.12)
}

private struct IslandStyleKey: EnvironmentKey { static let defaultValue = IslandStyle.standard }

extension EnvironmentValues {
    var islandStyle: IslandStyle {
        get { self[IslandStyleKey.self] }
        set { self[IslandStyleKey.self] = newValue }
    }
}

/// The Liquid Glass theme's material. On macOS 26 it's Apple's real Liquid Glass (NSGlassEffectView), which
/// shows the desktop through with refraction; earlier systems get the lightest dark blur.
struct GlassBackground: NSViewRepresentable {
    /// A light tint keeps white text readable over bright content without hiding what's behind.
    var tint: NSColor = .black.withAlphaComponent(0.18)

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.tintColor = tint
            glass.cornerRadius = 0 // the island's own shape clips it
            return glass
        }
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let glass = nsView as? NSGlassEffectView { glass.tintColor = tint }
    }
}

/// Whether the glass is Apple's real Liquid Glass (macOS 26), which carries its own tint.
var hasLiquidGlass: Bool {
    if #available(macOS 26.0, *) { return true }
    return false
}
