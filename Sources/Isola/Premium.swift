import AppKit
import SwiftUI

// The pieces that give the open island its depth: a slow ambient glow behind everything, fine film grain,
// a lit top edge, and glass surfaces with light catching their edges. Everything reads the theme through
// `IslandStyle`, so dark, light and glass themes each get their own strength.

/// Two soft pools of colour drifting slowly behind the content. By default they take the accent; while music
/// plays they take the album art's colours, like the Music app's full-screen player.
struct AmbientBackground: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.islandReduceMotion) private var reduce
    /// Colours to glow with (from the artwork); nil uses the theme's accent.
    var palette: [Color]?

    var body: some View {
        let colours = palette ?? [style.accent, style.accent.blended(.purple, 0.45)]
        let strength = style.isLight ? 0.12 : 0.18
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduce)) { ctx in
            let t = reduce ? 0 : ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    blob(colours[0], size: max(w, h) * 0.9)
                        .position(x: w * (0.18 + 0.06 * sin(t / 9)), y: h * (0.22 + 0.10 * cos(t / 11)))
                    blob(colours[min(1, colours.count - 1)], size: max(w, h) * 0.8)
                        .position(x: w * (0.86 + 0.05 * cos(t / 10)), y: h * (0.92 + 0.08 * sin(t / 13)))
                }
                .opacity(strength)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 1.2), value: palette)
    }

    private func blob(_ colour: Color, size: CGFloat) -> some View {
        Circle().fill(RadialGradient(colors: [colour, colour.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }
}

/// Fine film grain: a tiled noise texture at a few percent, which takes the flat, digital edge off large fills.
struct Grain: View {
    @Environment(\.islandStyle) private var style
    private static let tile: NSImage = {
        let side = 96
        let image = NSImage(size: NSSize(width: side / 2, height: side / 2))
        // One opaque grey byte per pixel. Avoid thousands of per-pixel NSColor conversions.
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 1, hasAlpha: false, isPlanar: false, colorSpaceName: .calibratedWhite,
                                         bytesPerRow: side, bitsPerPixel: 8), let pixels = rep.bitmapData else { return image }
        arc4random_buf(pixels, rep.bytesPerRow * side)
        image.addRepresentation(rep)
        return image
    }()

    var body: some View {
        Rectangle().fill(ImagePaint(image: Image(nsImage: Self.tile)))
            .blendMode(.overlay)
            .opacity(style.isLight ? 0.05 : 0.07)
            .allowsHitTesting(false)
    }
}

/// Light catching the top of the island.
struct TopSheen: View {
    @Environment(\.islandStyle) private var style
    var body: some View {
        LinearGradient(colors: [.white.opacity(style.isLight ? 0.35 : 0.07), .white.opacity(0)], startPoint: .top, endPoint: .init(x: 0.5, y: 0.35))
            .allowsHitTesting(false)
    }
}

/// The open island's full backdrop: theme colour, ambient glow, sheen and grain.
struct PremiumBackdrop: View {
    @Environment(\.islandStyle) private var style
    var palette: [Color]?
    var body: some View {
        ZStack {
            // A picture already brings its own colour; the glow is for plain themes.
            if !style.variableBackdrop {
                AmbientBackground(palette: palette)
                TopSheen()
                Grain()
            }
        }
    }
}

/// A picture theme's backdrop: the scene filling the island (anchored right, where its subject is), shaded
/// on the left and along the top so the clock, text and tabs stay readable.
struct SceneBackground: View {
    let theme: Theme
    /// Short labels on the left leave the subject bright. Long lines and closed wings need both sides shaded.
    var fullWidthText = true

    var body: some View {
        ZStack {
            theme.background.color
            if let image = theme.sceneImage {
                GeometryReader { g in
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                        .frame(width: g.size.width, height: g.size.height, alignment: .trailing)
                        .clipped()
                }
            }
            LinearGradient(stops: [
                .init(color: .black.opacity(0.70), location: 0),
                .init(color: .black.opacity(0.60), location: 0.48),
                .init(color: .black.opacity(fullWidthText ? 0.60 : 0.22), location: 0.74),
            ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.28))
        }
    }
}

// MARK: Glass surfaces

/// A glass card: a soft fill, a faint inner gradient, and a hairline edge that's brighter at the top, where
/// light would catch it. Used for rows, trays, fields and capsule controls.
struct GlassSurface<S: InsettableShape>: View {
    @Environment(\.islandStyle) private var style
    var shape: S
    /// Brighter fill (hover, selected).
    var lit = false

    var body: some View {
        shape.fill(fill)
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(style.isLight ? 0 : 0.04), .clear], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [edgeTop, edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
            .shadow(color: style.isLight ? .black.opacity(0.07) : .black.opacity(0.22), radius: style.isLight ? 2 : 6, y: style.isLight ? 1 : 3)
    }

    private var fill: Color {
        if style.isLight { return lit ? Color.white : Color.white.opacity(0.88) }
        // Over a picture, darken what's behind so white text stays readable on bright skies and water.
        if style.variableBackdrop { return Color.black.opacity(lit ? 0.60 : 0.52) }
        return style.text.opacity(lit ? 0.12 : 0.065)
    }
    private var edgeTop: Color { style.isLight ? .black.opacity(0.06) : .white.opacity(lit ? 0.22 : 0.14) }
    private var edgeBottom: Color { style.isLight ? .black.opacity(0.10) : .white.opacity(0.03) }
}

extension View {
    /// Draws a glass card behind the view.
    func glassCard(radius: CGFloat = IslandMetrics.rowRadius, lit: Bool = false) -> some View {
        background(GlassSurface(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), lit: lit))
    }

    /// Draws a glass capsule behind the view.
    func glassCapsule(lit: Bool = false) -> some View {
        background(GlassSurface(shape: Capsule(), lit: lit))
    }
}

/// The accent as a lit gradient with a soft glow, for "on" controls and progress.
struct AccentGlow<S: Shape>: View {
    @Environment(\.islandStyle) private var style
    var shape: S
    var body: some View {
        shape.fill(LinearGradient(colors: [style.accent.blended(.white, 0.18), style.accent], startPoint: .top, endPoint: .bottom))
            .overlay(shape.stroke(.white.opacity(0.22), lineWidth: 0.75).blendMode(.plusLighter))
            .shadow(color: style.accent.opacity(style.isLight ? 0.25 : 0.45), radius: 8, y: 2)
    }
}

// MARK: Artwork palette

extension NSImage {
    /// Two representative colours of an image (its left and right halves, brightened and saturated a little),
    /// for the ambient glow behind the music player.
    var ambientPalette: [Color]? {
        let side = 8
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        func average(_ xs: Range<Int>) -> Color {
            var r = 0.0, g = 0.0, b = 0.0, n = 0.0
            for x in xs { for y in 0..<side {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                r += c.redComponent; g += c.greenComponent; b += c.blueComponent; n += 1
            } }
            guard n > 0 else { return .gray }
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            NSColor(deviceRed: r / n, green: g / n, blue: b / n, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            return Color(hue: h, saturation: min(1, s * 1.35 + 0.08), brightness: max(0.55, min(1, v * 1.2)))
        }
        return [average(0..<side / 2), average(side / 2..<side)]
    }
}

extension Color {
    /// This colour moved `fraction` of the way towards `other` (macOS 14 has no `mix(with:by:)`).
    func blended(_ other: Color, _ fraction: CGFloat) -> Color {
        let a = NSColor(self).usingColorSpace(.deviceRGB) ?? .gray
        let b = NSColor(other).usingColorSpace(.deviceRGB) ?? .gray
        return Color(nsColor: a.blended(withFraction: fraction, of: b) ?? a)
    }
}

/// Rows arrive one after another when the island opens: a short rise and fade, 30 ms apart.
struct RiseIn: ViewModifier {
    @Environment(\.islandReduceMotion) private var reduce
    var index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown || reduce ? 1 : 0)
            .offset(y: shown || reduce ? 0 : 8)
            .onAppear {
                // Turning reduced motion off later must not hide rows that are already on screen.
                guard !reduce else { shown = true; return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86).delay(0.05 + Double(index) * 0.03)) { shown = true }
            }
    }
}
