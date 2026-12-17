import AppKit
import SwiftUI
import NotchCore
import UniformTypeIdentifiers

/// Everything the island shows, in one place.
final class AppState {
    /// Set by the app delegate; opens the settings window.
    var openSettings: () -> Void = {}
    let model = IslandModel()
    let settings = Settings.shared
    let nowPlaying = NowPlaying()
    let focus = FocusMonitor()
    let timer = TimerModel()
    let calendar = CalendarMonitor()
    let shelf = ShelfModel()
    let inbox = TaskInbox()
    let privacy = PrivacyMonitor()
    let fullscreen = FullscreenMonitor()
    let downloads = DownloadsMonitor()
    let quick = QuickActions()
    let notes = NotesModel()
    let stopwatch = StopwatchModel()
    let screenshots = ScreenshotMonitor()
    let drives = DriveMonitor()
    let batteries = DeviceBatteries()
    let lyrics = LyricsModel()
    let stats = SystemStats()
    let mirror = CameraMirror()
    let todos = TodoModel()
    let weather = WeatherMonitor.shared
    let clipboard = ClipboardMonitor()
}

/// A persistent activity shown in the collapsed island when no HUD is up.
enum Live: Equatable {
    case approval(ApprovalRequest, count: Int)
    case task(RunningTask, count: Int)
    case timer
    case stopwatch
    case meeting(UpcomingEvent)
    case music
    case privacy
    /// Keep Awake is on: a small cup so you can tell without opening the island.
    case awake

    var key: String {
        switch self {
        // Each request gets its own key, so a new one crossfades in and its buttons arm afresh.
        case .approval(let request, _): "approval-" + request.id
        case .task: "task"
        case .timer: "timer"
        case .stopwatch: "stopwatch"
        case .meeting: "meeting"
        case .music: "music"
        case .privacy: "privacy"
        case .awake: "awake"
        }
    }
}

enum IslandMode: Equatable {
    case idle, live(Live), hud(Activity), expanded(IslandTab)

    var key: String {
        switch self {
        case .idle: "idle"
        case .live(let l): "live-" + l.key
        case .hud(let a): "hud\(a.kind)-\(a.contentKey)"
        case .expanded(let t): "expanded-" + t.rawValue
        }
    }

    var isExpanded: Bool { if case .expanded = self { true } else { false } }
}

private struct IslandReduceMotionKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Reduce Motion in System Settings, or Dōkutsu's own "Reduced" motion: fewer and gentler animations.
    var islandReduceMotion: Bool {
        get { self[IslandReduceMotionKey.self] }
        set { self[IslandReduceMotionKey.self] = newValue }
    }
}

/// Softens the collapsed island's content crossfade, so two states blend instead of double-exposing.
struct BlurFade: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

/// The collapsed island's one layout: an 18 pt icon slot, a 7 pt gap, then text. Tint lives on the icon;
/// text is the theme's `text` or `secondary`, except red or orange warnings and the timer and stopwatch clocks.
enum Wing {
    static let icon: CGFloat = 18
    static let gap: CGFloat = 7
    /// Where the text after an icon starts.
    static let lead: CGFloat = icon + gap
    static let symbol = Font.system(size: 14, weight: .semibold)
    /// Titles and names (in `text`), and state words such as "Copied" or "Off" (in `secondary`).
    static let label = Font.system(size: 12, weight: .medium)
    static let value = Font.system(size: 12, weight: .semibold).monospacedDigit()
    static let clock = Font.system(size: 13, weight: .semibold).monospacedDigit()
}

/// Notch silhouette: concave "ears" at the top corners, rounded bottom corners.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    /// Smooth (continuous-curvature) corners: each bottom corner starts earlier and eases into the
    /// straight edge, like Apple's rounded rectangles, instead of a plain circular arc. The top "ears"
    /// curve outward into the menu bar the same way.
    func path(in rect: CGRect) -> Path {
        let t = topRadius
        let b = min(bottomRadius, rect.height / 2)
        let span = min(b * 1.28, rect.height - t, (rect.width - 2 * t) / 2)   // where the corner starts
        let pull = span * 0.22                                                   // how tightly it turns
        let left = rect.minX + t, right = rect.maxX - t
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addCurve(to: CGPoint(x: left, y: rect.minY + t),
                   control1: CGPoint(x: rect.minX + t * 0.62, y: rect.minY),
                   control2: CGPoint(x: left, y: rect.minY + t * 0.38))
        p.addLine(to: CGPoint(x: left, y: rect.maxY - span))
        p.addCurve(to: CGPoint(x: left + span, y: rect.maxY),
                   control1: CGPoint(x: left, y: rect.maxY - pull),
                   control2: CGPoint(x: left + pull, y: rect.maxY))
        p.addLine(to: CGPoint(x: right - span, y: rect.maxY))
        p.addCurve(to: CGPoint(x: right, y: rect.maxY - span),
                   control1: CGPoint(x: right - pull, y: rect.maxY),
                   control2: CGPoint(x: right, y: rect.maxY - pull))
        p.addLine(to: CGPoint(x: right, y: rect.minY + t))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                   control1: CGPoint(x: right, y: rect.minY + t * 0.38),
                   control2: CGPoint(x: rect.maxX - t * 0.62, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// The island's outline. `split` 0 is one shape that grows out of the notch; 1 is the notch plus a
/// separate rounded card below it (the Floating style). Animating `split` lets the card grow out of the notch.
struct IslandShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var notch: CGSize
    var split: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { .init(.init(topRadius, bottomRadius), split) }
        set { topRadius = newValue.first.first; bottomRadius = newValue.first.second; split = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard split > 0.001 else { return NotchShape(topRadius: topRadius, bottomRadius: bottomRadius).path(in: rect) }
        var p = NotchShape(topRadius: 6, bottomRadius: min(14, notch.height * 0.45))
            .path(in: CGRect(x: rect.midX - notch.width / 2 - 6, y: rect.minY, width: notch.width + 12, height: notch.height))
        let top = rect.minY + notch.height + ExpandedStyle.gap * split
        let card = CGRect(x: rect.minX, y: top, width: rect.width, height: max(0, rect.maxY - top))
        p.addPath(RoundedRectangle(cornerRadius: 24 * split + 8 * (1 - split), style: .continuous).path(in: card))
        return p
    }
}

/// Just the card part of a Floating island, so the theme colours the card and the notch stays black.
struct CardShape: Shape {
    var notch: CGSize
    var split: CGFloat
    var animatableData: CGFloat {
        get { split }
        set { split = newValue }
    }
    func path(in rect: CGRect) -> Path {
        guard split > 0.001 else { return Path(rect) }
        let top = rect.minY + notch.height + ExpandedStyle.gap * split
        return RoundedRectangle(cornerRadius: 24 * split + 8 * (1 - split), style: .continuous)
            .path(in: CGRect(x: rect.minX, y: top, width: rect.width, height: max(0, rect.maxY - top)))
    }
}

struct IslandView: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    let state: AppState
    @ObservedObject var model: IslandModel
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var settings: Settings
    @ObservedObject var timer: TimerModel
    @ObservedObject var calendar: CalendarMonitor
    @ObservedObject var inbox: TaskInbox
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var quick: QuickActions
    @ObservedObject var downloads: DownloadsMonitor
    @ObservedObject var stopwatch: StopwatchModel
    @ObservedObject var lyrics: LyricsModel
    @ObservedObject var drives: DriveMonitor
    @ObservedObject var batteries: DeviceBatteries
    // The Clipboard and To-do tabs grow with their lists.
    @ObservedObject var clipboard: ClipboardMonitor
    @ObservedObject var todos: TodoModel
    let geometry: NotchGeometry
    /// The previous size and open state, to pick the spring for the next change.
    @State private var transparencyTick = 0
    @State private var lastSize: CGSize = .zero
    @State private var wasExpanded = false
    @GestureState private var pressed = false

    init(state: AppState, geometry: NotchGeometry) {
        self.state = state
        model = state.model
        nowPlaying = state.nowPlaying
        settings = state.settings
        timer = state.timer
        calendar = state.calendar
        inbox = state.inbox
        privacy = state.privacy
        quick = state.quick
        downloads = state.downloads
        stopwatch = state.stopwatch
        lyrics = state.lyrics
        drives = state.drives
        batteries = state.batteries
        clipboard = state.clipboard
        todos = state.todos
        self.geometry = geometry
    }

    private var notch: CGSize { geometry.notchSize }
    private var showsMusic: Bool { settings.nowPlayingEnabled && nowPlaying.hasMedia }
    private var showsLyrics: Bool { settings.lyricsEnabled && !lyrics.lines.isEmpty }
    private var reduceMotion: Bool { settings.motion == .reduced || systemReduceMotion }
    /// The current lyric line beside the notch. Once a track has lyrics the space is kept while the next
    /// track's load, so the island doesn't narrow and widen mid-play.
    private var showsCollapsedLyrics: Bool {
        settings.collapsedLyrics && settings.lyricsEnabled && (showsLyrics || lyrics.holdsLyricSpace)
    }
    /// The look of the collapsed island's content: the theme on a notchless pill or with the Theme look,
    /// otherwise light on black. (The open island's views read the theme from the environment.)
    private var style: IslandStyle {
        !geometry.hasNotch || settings.collapsedLook == .theme ? settings.style : collapsedStyle
    }

    private var live: Live? {
        // Full screen: only a meeting that is about to start earns a place over the film.
        // A coding agent blocked on permission outranks everything, full screen included.
        if settings.agentApprovals, let request = inbox.approvals.first { return .approval(request, count: inbox.approvals.count) }
        if model.quiet {
            if let next = calendar.next, settings.calendarEnabled {
                let until = next.start.timeIntervalSinceNow
                if until <= 120 && until > -60 { return .meeting(next) }
            }
            return nil
        }
        if let task = inbox.tasks.last { return .task(task, count: inbox.tasks.count) }
        if timer.isActive { return .timer }
        if stopwatch.isRunning { return .stopwatch }
        if let next = calendar.next, next.isImminent() { return .meeting(next) }
        if showsMusic { return .music }
        if settings.privacyDots, privacy.micInUse || privacy.cameraInUse { return .privacy }
        if quick.isAwake { return .awake }
        return nil
    }

    var mode: IslandMode {
        if model.expanded { return .expanded(model.tab) }
        if let a = model.activity { return .hud(a) }
        if let live { return .live(live) }
        return .idle
    }

    /// Width of `string` in the island's font, with a little slack for the rounded, mono and serif faces.
    private func text(_ string: String, _ size: CGFloat, _ weight: NSFont.Weight, mono: Bool = false) -> CGFloat {
        let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        let width = (string as NSString).size(withAttributes: [.font: font]).width
        return ceil(width * (settings.fontStyle == .system ? 1 : 1.12))
    }

    /// Icon slot plus gap before the text. A wide symbol (a battery) takes the room it needs instead of
    /// running into the text.
    private func iconLead(_ symbol: String) -> CGFloat {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let width = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)?.size.width ?? 0
        return Wing.gap + max(Wing.icon, ceil(width))
    }

    /// One wing's width: enough for the wider side plus padding, rounded up to 8 pt so neighbouring pop-ups
    /// share widths instead of differing by a few points, and clamped.
    private func fit(left: CGFloat, right: CGFloat, min: CGFloat, max: CGFloat = 210) -> CGFloat {
        let raw = Swift.max(left, right) + 26
        return Swift.min(max, Swift.max(min, (raw / 8).rounded(.up) * 8))
    }

    /// Height of the Home tab's content, worked out from the same layout the tab draws. `width` is the
    /// content width, which decides whether an approval's title wraps.
    private func homeHeight(width: CGFloat) -> CGFloat {
        let row = IslandMetrics.row
        var heights: [CGFloat] = settings.agentApprovals
            ? inbox.approvals.map { ApprovalCard.height(for: $0, width: width, design: settings.fontStyle.design) } : []
        for module in settings.homeOrder where settings.isOnHome(module) {
            switch module {
            case .media: heights.append(showsMusic ? MusicPlayer.height(lyrics: showsLyrics) : ClockPanel.height)
            case .upNext: if calendar.next != nil { heights.append(row) }
            case .tasks: heights += Array(repeating: row, count: min(inbox.tasks.count, 2))
            case .timer: if timer.isActive { heights.append(row) }
            case .quickActions: if !settings.quickActionItems.isEmpty { heights.append(row) }
            case .drives: if !drives.drives.isEmpty { heights.append(row) }
            case .batteries: if !batteries.devices.isEmpty { heights.append(row) }
            case .downloads: if !downloads.recent.isEmpty { heights.append(row) }
            case .agenda: if !calendar.today.isEmpty { heights.append(row) }
            case .worldClock: if !settings.worldClocks.isEmpty { heights.append(row) }
            case .macBattery: if ChargerMonitor.read() != nil { heights.append(row) }
            case .systemStats: heights.append(row)
            case .weather: heights.append(row)
            case .todo: heights.append(row)
            }
        }
        if heights.isEmpty {
            // The "Home is empty" state when every row is off; otherwise a row's worth of space.
            let allOff = settings.homeOrder.allSatisfy { !settings.isOnHome($0) }
            heights = [allOff ? IslandEmptyState.height : row]
        }
        return heights.reduce(0, +) + CGFloat(heights.count - 1) * IslandMetrics.homeSpacing
    }

    private func size(for mode: IslandMode) -> CGSize {
        let n = notch
        switch mode {
        case .idle:
            return n
        case .live(let l):
            let wing: CGFloat = switch l {
            case .music: showsCollapsedLyrics ? 176 : n.height + 16
            case .timer: 76
            case .stopwatch: 84
            case .task(let task, let count):
                fit(left: Wing.lead + text(count > 1 ? "\(count) tasks" : task.title, 12, .medium), right: 40, min: 100)
            case .meeting(let event): fit(left: Wing.lead + text(event.title, 12, .medium), right: 52, min: 100)
            case .approval(let request, _):
                // The buttons take 118; who is asking fills what's left of the right wing.
                fit(left: Wing.lead + text(request.title, 12, .medium), right: 118, min: 190, max: 230)
            case .privacy: 24
            case .awake: quick.awakeUntil == .distantFuture ? 30 : fit(left: Wing.lead, right: text("59m", 12, .semibold), min: 56)
            }
            return CGSize(width: n.width + 2 * wing, height: n.height)
        case .hud(let a):
            // Text pop-ups are as wide as their words (between a minimum and a maximum), so short ones stay
            // compact and longer ones aren't cut off while there's room. Titles with a " · " split across
            // both wings so neither is left empty.
            let wing: CGFloat = switch a {
            case .airPods(let info):
                fit(left: iconLead(Symbols.airPods(info)) + text(info.name, 12, .medium), right: text(Symbols.airPodsBattery(info), 12, .semibold), min: 110)
            case .focus(let f): fit(left: Wing.icon, right: text(f.active ? f.name : "Off", 12, .medium), min: 84)
            case .notify(let info): fit(left: iconLead(info.symbol) + text(info.title, 12, .medium), right: text(info.subtitle ?? "", 12, .medium), min: 110)
            case .download(let info): fit(left: Wing.lead + text(info.name, 12, .medium), right: 16 + text("Downloaded", 12, .medium), min: 130)
            case .clipboard(let item): fit(left: Wing.lead + text(item.preview, 12, .medium), right: text("Copied", 12, .medium), min: 120)
            case .network(let change):
                fit(left: iconLead(change.symbol) + text(change.parts.lead, 12, .medium), right: change.parts.trail.map { text($0, 12, .medium) } ?? 0, min: 84)
            case .charger(let message):
                fit(left: iconLead(message.symbol) + text(message.parts.lead, 12, .medium),
                    right: message.parts.trail.map { text($0, 12, message.parts.trailIsValue ? .semibold : .medium) } ?? 0, min: 84)
            case .color(let hex): fit(left: Wing.lead + text(hex, 12, .medium, mono: true), right: text("Copied", 12, .medium), min: 100)
            case .screenshot: 150
            case .drive(let drive): fit(left: Wing.lead + text(drive.name, 12, .medium), right: 76, min: 110)
            case .updateReady(let version): fit(left: Wing.lead + text("Dōkutsu \(version) is ready", 12, .medium), right: 76, min: 120)
            case .capsLock: 80
            default: 84
            }
            return CGSize(width: n.width + 2 * wing, height: n.height)
        case .expanded(let tab):
            // Wide enough for every tab to fit left of the camera.
            let count = CGFloat(IslandTab.enabled(settings).count)
            let tabsWidth = count * IslandMetrics.tabButton.width + (count - 1) * 2
            let base = max(n.width + 270, 480, n.width + 2 * (tabsWidth + 32))
            let width = (base * settings.islandSize.widthScale).rounded()
            let floating = settings.expandedStyle == .floating
            // Content inset: Attached adds the 14 pt top corner to the visible 12 pt inset (see ExpandedView).
            let contentWidth = width - 2 * (floating ? IslandMetrics.inset : 14 + IslandMetrics.inset)
            let content: CGFloat = switch tab {
            case .home: homeHeight(width: contentWidth)
            case .timer: TimerTab.contentHeight
            case .shelf: ShelfTab.trayHeight
            case .clipboard: ClipboardTab.contentHeight(items: clipboard.items.count)
            case .notes: NotesTab.contentHeight
            case .todo: TodoTab.contentHeight(items: todos.list.items.count)
            case .mirror: MirrorTab.height
            }
            // The same space under the tab row and above the bottom edge on every tab.
            let body = IslandMetrics.belowTabs + content + IslandMetrics.contentBottom
            // Floating: the notch, a gap, then a card with its own tab row.
            let extra = floating ? ExpandedStyle.gap + ExpandedStyle.cardTopRow : 0
            return CGSize(width: width, height: n.height + body + extra)
        }
    }

    var body: some View {
        let mode = self.mode
        let baseSize = size(for: mode)
        let expanded = mode.isExpanded
        let reduce = reduceMotion
        // Under the pointer the closed island leans out a little before it opens, so the open doesn't come from nowhere.
        let hinting = !reduce && hintsHover(mode)
        let size = hinting ? CGSize(width: baseSize.width + 10, height: baseSize.height + 2) : baseSize
        let change: IslandChange = expanded ? .expand : wasExpanded ? .collapse
            : baseSize.width >= lastSize.width ? .grow : .shrink
        let pressable = pressesIn(mode)
        let visible = geometry.hasNotch || mode != .idle
        let floating = expanded && settings.expandedStyle == .floating
        let shape = IslandShape(topRadius: expanded ? 14 : 6, bottomRadius: expanded ? IslandMetrics.islandRadius : min(14, notch.height * 0.45),
                                notch: notch, split: floating ? 1 : 0)
        // Collapsed on a notched Mac the island stays black to blend with the camera housing; it takes on
        // the theme as it opens. A notchless pill uses the theme all the time.
        // When idle the island sits exactly over the notch, so it stays black whatever the look.
        let showing = mode != .idle
        let look = settings.collapsedLook
        let themed = expanded || !geometry.hasNotch || (look == .theme && showing)
        let outlined = !expanded && geometry.hasNotch && look == .accent && showing
        let style = themed ? settings.style : collapsedStyle
        // Liquid Glass lets the desktop through, so nothing opaque goes under it except over the camera.
        let glass = themed && settings.theme.glass && !reduceTransparency

        ZStack(alignment: .top) {
            Color.black.opacity(glass ? 0 : 1)
            if glass && geometry.hasNotch {
                // The camera housing stays black (Floating: the notch shape includes its 6 pt ears).
                Color.black.frame(width: notch.width + (floating ? 12 : 0), height: notch.height)
            }
            // Its own fade, so the theme eases in even when the size snaps (reduced motion).
            themeBackground.animation(Motion.fade) { $0.opacity(themed ? 1 : 0) }
                .mask(CardShape(notch: notch, split: floating ? 1 : 0))
            // The open island's depth: ambient glow (album colours while music plays), sheen and grain.
            if expanded {
                PremiumBackdrop(palette: showsMusic ? nowPlaying.palette : nil)
                    .environment(\.islandStyle, settings.style)
                    .mask(CardShape(notch: notch, split: floating ? 1 : 0))
                    .transition(.opacity.animation(Motion.fade))
            }
            content(mode, size: size)
                .frame(width: size.width, height: size.height, alignment: .top)
                .id(mode.key)
                // No scaling during the morph (it made text look blurry): a short blurred crossfade.
                .transition(contentTransition(reduce: reduce))
        }
        .frame(width: size.width, height: size.height)
        // The black shape reveals the content as it grows instead of the content floating over the menu bar.
        .clipShape(shape)
        // Depth while open: a soft semi-transparent shadow lifts it off dark windows (no hard border),
        // and a faint edge catches the light along the bottom. Only the part outside the shape is kept,
        // so nothing dark shows through a translucent (glass) island.
        .background {
            shape.fill(Color.black)
                .shadow(color: .black.opacity(style.isLight ? 0.18 : 0.45), radius: style.isLight ? 20 : 18, y: 8)
                .shadow(color: .black.opacity(style.isLight ? 0.08 : 0), radius: 1, y: 0.5)
                .mask {
                    Rectangle().padding(-40)
                        .overlay(shape.fill(Color.black).blendMode(.destinationOut))
                        .compositingGroup()
                }
                .opacity(expanded ? 1 : 0)
        }
        .overlay {
            shape.stroke(LinearGradient(colors: [.white.opacity(0), .white.opacity(style.isLight ? 0 : 0.09)],
                                        startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .opacity(expanded ? 1 : 0)
        }
        .overlay {
            // Accent outline: drawn after the clip so the soft glow isn't cut off.
            shape.stroke(settings.style.accent.opacity(0.85), lineWidth: 1.5)
                .shadow(color: settings.style.accent.opacity(0.6), radius: 5)
                .opacity(outlined ? 1 : 0)
        }
        .contentShape(shape)
        .onTapGesture { tap(mode) }
        // Pressed feedback on the closed island; pop-ups with their own buttons keep theirs.
        .simultaneousGesture(DragGesture(minimumDistance: 0).updating($pressed) { _, isPressed, _ in isPressed = true },
                             including: pressable ? .all : .subviews)
        .animation(Motion.press) { $0.scaleEffect(pressed && pressable ? 0.98 : 1, anchor: .top) }
        .onDrop(of: [.fileURL], isTargeted: dropBinding, perform: drop)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            transparencyTick += 1
        }
        // A notchless pill arrives from just smaller than itself rather than from nothing.
        .animation(Motion.fade) { $0.opacity(visible ? 1 : 0).scaleEffect(visible || reduce ? 1 : 0.96, anchor: .top) }
        .environment(\.islandStyle, style)
        .environment(\.islandReduceMotion, reduce)
        .fontDesign(style.fontDesign)
        .animation(reduce ? nil : settings.motion.animation(for: change), value: baseSize)
        .animation(.spring(response: 0.2, dampingFraction: 1), value: hinting)
        .animation(Motion.fade, value: outlined)
        .onAppear { publish(baseSize, visible) }
        .onChange(of: baseSize) { _, s in
            lastSize = s
            publish(s, visible)
        }
        .onChange(of: expanded) { _, e in wasExpanded = e }
        .onChange(of: visible) { _, v in publish(baseSize, v) }
        .preferredColorScheme(style.isLight ? .light : .dark)
    }

    /// Light text on black for the collapsed island, keeping the user's accent and font.
    private var collapsedStyle: IslandStyle {
        var s = settings.style
        let accent = s.accent
        s.theme = .midnight
        s.accent = accent
        return s
    }

    /// Follows System Settings › Accessibility › Display › Reduce Transparency, live (see `transparencyChanged`).
    private var reduceTransparency: Bool { _ = transparencyTick; return NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    @ViewBuilder
    private var themeBackground: some View {
        let theme = settings.theme
        if theme.scene != nil {
            SceneBackground(theme: theme, fullWidthText: !model.expanded || model.tab != .home)
        } else if theme.glass && reduceTransparency {
            Color(white: 0.11)
        } else if theme.glass {
            // Keep text legible even with a white window directly behind the material.
            ZStack {
                GlassBackground()
                if !hasLiquidGlass { theme.background.color }
                Color.black.opacity(0.60)
            }
        } else {
            theme.background.color
        }
    }

    /// Pomodoro breaks show in green; focus and plain timers in the accent.
    private var timerTint: Color {
        if let phase = timer.pomodoro?.phase, phase != .focus { return .green }
        return style.accentText
    }

    /// The content crossfade between states: the old fades out quickly while the new fades in, with a few
    /// points of blur bridging the two. Reduced motion keeps a plain, short fade.
    private func contentTransition(reduce: Bool) -> AnyTransition {
        if reduce { return .opacity.animation(Motion.curve(0.15)) }
        let blurFade = AnyTransition.opacity.combined(with: .modifier(active: BlurFade(radius: 4), identity: BlurFade(radius: 0)))
        return .asymmetric(insertion: blurFade.animation(Motion.fade.delay(0.04)), removal: blurFade.animation(Motion.exit))
    }

    /// The closed island's hover hint shows only when hovering will open it: not over pop-ups or
    /// approvals that hold the pointer for their own buttons.
    private func hintsHover(_ mode: IslandMode) -> Bool {
        guard model.hovering, settings.expandOnHover, !model.quiet, !mode.isExpanded else { return false }
        if case .hud(let a) = mode, a.holdsHover { return false }
        return !(settings.agentApprovals && !inbox.approvals.isEmpty)
    }

    /// Whether a press on the island scales it: the closed island acts as one button, except where its own buttons take the click.
    private func pressesIn(_ mode: IslandMode) -> Bool {
        switch mode {
        case .expanded, .live(.approval): false
        case .hud(let a): !a.holdsHover
        default: true
        }
    }

    /// A HUD with an obvious target acts on click; anything else opens the island.
    private func tap(_ mode: IslandMode) {
        switch mode {
        case .hud(.download(let info)):
            NSWorkspace.shared.activateFileViewerSelecting([info.url])
        case .hud(.clipboard):
            model.tab = .clipboard
            model.expanded = true
        case .hud(.screenshot(let shot)):
            if settings.shelfEnabled {
                state.shelf.add([shot.url])
                model.tab = .shelf
                model.expanded = true
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([shot.url])
            }
        case .hud(.updateReady):
            Updater.shared.showUpdate()
        case .expanded:
            break
        default:
            model.expanded = true
        }
    }

    private func publish(_ size: CGSize, _ visible: Bool) {
        model.islandSize = size
        model.islandVisible = visible
    }

    // MARK: Drop onto the notch → Shelf

    private var dropBinding: Binding<Bool> {
        Binding(get: { model.dropTargeted }, set: { targeted in
            model.dropTargeted = targeted
            if targeted, settings.shelfEnabled {
                model.tab = .shelf
                model.expanded = true
            }
        })
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard settings.shelfEnabled else { return false }
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async { state.shelf.add([url]) }
            }
        }
        return true
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ mode: IslandMode, size: CGSize) -> some View {
        switch mode {
        case .idle:
            Color.clear
        case .live(let l):
            liveView(l, size: size)
        case .hud(let a):
            hud(a, size: size)
        case .expanded(let tab):
            ExpandedView(state: state, tab: tab, notch: notch, showsMusic: showsMusic, floating: settings.expandedStyle == .floating)
        }
    }

    /// Left and right of the physical notch; nothing is drawn behind the camera.
    private func wings<L: View, R: View>(_ size: CGSize, @ViewBuilder left: () -> L, @ViewBuilder right: () -> R) -> some View {
        let wing = max(0, (size.width - notch.width) / 2 - 6)
        return HStack(spacing: 0) {
            left().frame(width: max(0, wing - 10), alignment: .leading).padding(.leading, 10)
            Spacer(minLength: notch.width)
            right().frame(width: max(0, wing - 10), alignment: .trailing).padding(.trailing, 10)
        }
        .frame(height: notch.height)
    }

    // MARK: Wing pieces (see `Wing`)

    /// An SF Symbol in the icon slot. Wide glyphs (batteries) keep their width; `iconLead` sizes for them.
    private func symbol(_ name: String, _ tint: Color, value: Double? = nil) -> some View {
        Image(systemName: name, variableValue: value).font(Wing.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(tint)
            .frame(minWidth: Wing.icon).frame(height: Wing.icon)
    }

    /// Icon, then a title or name.
    private func lead<Icon: View>(_ title: String, color: Color? = nil, truncation: Text.TruncationMode = .tail,
                                  @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: Wing.gap) {
            icon().frame(minWidth: Wing.icon, minHeight: Wing.icon)
            Text(title).font(Wing.label).foregroundStyle(color ?? style.text).lineLimit(1).truncationMode(truncation)
        }
    }

    /// "Copied", "Off", "Wi-Fi": what happened, quieter than the subject.
    private func stateWord(_ word: String, color: Color? = nil) -> some View {
        Text(word).font(Wing.label).foregroundStyle(color ?? style.secondary).lineLimit(1).truncationMode(.tail)
    }

    private func value(_ string: String, color: Color? = nil) -> some View {
        Text(string).font(Wing.value).foregroundStyle(color ?? style.text).lineLimit(1).truncationMode(.tail)
    }

    /// The waveform takes the artwork's colour, kept bright enough to read; greyish covers use the text colour.
    private var waveformColor: Color {
        guard let average = nowPlaying.artwork?.averageColor, let c = NSColor(average).usingColorSpace(.sRGB) else { return style.text }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        c.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        if saturation < 0.15 { return style.text }
        return Color(hue: hue, saturation: min(saturation, 0.85), brightness: max(brightness, 0.75))
    }

    @ViewBuilder
    private func liveView(_ live: Live, size: CGSize) -> some View {
        switch live {
        case .music:
            wings(size) {
                let side = notch.height - 10
                Group {
                    if nowPlaying.artwork == nil, let icon = nowPlaying.appIcon {
                        // The player's icon, small, so it doesn't read as a Dock icon stuck in the notch.
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    } else {
                        ArtworkView(image: nowPlaying.artwork, icon: nil, corner: 6)
                    }
                }
                .frame(width: side, height: side)
                .id(nowPlaying.title)
                .transition(.opacity.animation(Motion.curve(0.25)))
            } right: {
                if showsCollapsedLyrics {
                    // The current line, right beside the notch; "♪" while the next track's lyrics load.
                    TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                        let elapsed = nowPlaying.currentElapsed(at: ctx.date) + 0.2
                        let index = LRC.index(in: lyrics.lines, at: elapsed)
                        let next = (index.map { $0 + 1 } ?? 0)
                        let untilNext = next < lyrics.lines.count ? lyrics.lines[next].time - elapsed : nil
                        // Lines that don't fit scroll sideways once, finishing before the next line, instead of being cut off.
                        MarqueeText(text: index.map { lyrics.lines[$0].text }.flatMap { $0.isEmpty ? nil : $0 } ?? "♪",
                                    font: .system(size: 11.5, weight: .semibold), color: style.accentText, within: untilNext)
                            .frame(height: 16)
                            .id(index ?? -1).transition(.opacity).animation(Motion.curve(0.25), value: index)
                    }
                } else {
                    WaveformBars(playing: nowPlaying.isPlaying, color: waveformColor)
                        .frame(width: 22, height: 14)
                }
            }
        case .timer:
            wings(size) {
                // Drains as time runs out, moving continuously between the once-a-second ticks.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    ProgressRing(progress: 1 - timer.progress(at: ctx.date), color: timerTint, lineWidth: 2.5, tick: 1)
                        .frame(width: 16, height: 16)
                }
                .frame(width: Wing.icon, height: Wing.icon)
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.clock(timer.remaining(at: ctx.date)))
                        .font(Wing.clock).foregroundStyle(timer.isRunning ? timerTint : style.secondary)
                }
            }
        case .stopwatch:
            wings(size) {
                symbol("stopwatch", style.accent)
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.clock(stopwatch.elapsed(at: ctx.date))).font(Wing.clock).foregroundStyle(style.accentText)
                }
            }
        case .approval(let request, let count):
            wings(size) {
                HStack(spacing: Wing.gap) {
                    ApprovalIcon(request: request, count: count)
                    Text(request.title).font(Wing.label).foregroundStyle(style.text).lineLimit(1).truncationMode(.tail)
                }
                .help([request.source, request.title, request.detail].compactMap { $0 }.joined(separator: "\n"))
            } right: {
                HStack(spacing: 6) {
                    // Who is asking, in the space between the notch and the buttons.
                    // The buttons keep their full size; the requester's name gives way first.
                    stateWord(request.source ?? "").layoutPriority(-1)
                    Spacer(minLength: 6)
                    ApprovalButtons(request: request) { allow in state.inbox.answer(request, allow: allow) }
                        .fixedSize()
                }
            }
            .overlay(alignment: .bottom) { ApprovalCountdown(request: request) }
        case .task(let task, let count):
            wings(size) {
                lead(count > 1 ? "\(count) tasks" : task.title) { Spinner(color: style.accent).frame(width: 14, height: 14) }
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    value(Format.clock(ctx.date.timeIntervalSince(task.started)), color: style.secondary)
                }
            }
        case .meeting(let event):
            wings(size) {
                lead(event.title) { Circle().fill(Color(nsColor: event.color)).frame(width: 8, height: 8) }
            } right: {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    value(Format.until(event.start, now: ctx.date))
                }
            }
        case .privacy:
            wings(size) { EmptyView() } right: { PrivacyDots(mic: privacy.micInUse, camera: privacy.cameraInUse) }
        case .awake:
            wings(size) {
                symbol("cup.and.saucer.fill", style.accent)
                    .help("Keep Awake is on: your Mac won't go to sleep")
            } right: {
                if let until = quick.awakeUntil, until != .distantFuture {
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        value(QuickActions.shortRemaining(until, now: ctx.date), color: style.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hud(_ activity: Activity, size: CGSize) -> some View {
        switch activity {
        case .volume(let level, let muted):
            wings(size) {
                // One glyph whose waves fill with the level; it only swaps for mute.
                symbol(muted || level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill", style.text, value: Double(level))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            } right: {
                LevelBar(value: muted ? 0 : Double(level)).frame(width: 58, height: 5)
            }
        case .capsLock(let on):
            wings(size) {
                symbol(on ? "capslock.fill" : "capslock", on ? .green : style.tertiary)
            } right: {
                stateWord(on ? "On" : "Off")
            }
        case .brightness(let level):
            wings(size) {
                symbol(level < 0.3 ? "sun.min.fill" : "sun.max.fill", style.text)
            } right: {
                LevelBar(value: Double(level)).frame(width: 58, height: 5)
            }
        case .keyboardLight(let level):
            wings(size) {
                symbol(level <= 0 ? "light.min" : "light.max", level <= 0 ? style.tertiary : style.text)
            } right: {
                LevelBar(value: Double(level)).frame(width: 58, height: 5)
            }
        case .airPods(let info):
            let lowest = [info.left, info.right, info.single].compactMap { $0 }.min()
            wings(size) {
                lead(info.name) { symbol(Symbols.airPods(info), style.text) }
            } right: {
                value(Symbols.airPodsBattery(info), color: lowest.map { $0 <= 20 } == true ? .orange : nil)
            }
        case .focus(let f):
            wings(size) {
                symbol(f.symbol, f.active ? .purple : style.tertiary)
            } right: {
                if f.active {
                    Text(f.name).font(Wing.label).foregroundStyle(style.text).lineLimit(1).truncationMode(.tail)
                } else {
                    stateWord("Off")
                }
            }
        case .notify(let n):
            let warns = ["red", "orange"].contains(n.color.lowercased())
            wings(size) {
                lead(n.title) { symbol(n.symbol, Format.color(n.color)) }
            } right: {
                stateWord(n.subtitle ?? "", color: warns ? Format.color(n.color) : nil)
            }
        case .download(let info):
            wings(size) {
                lead(info.name, truncation: .middle) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: info.url.path)).resizable().frame(width: 18, height: 18)
                }
            } right: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.blue)
                    stateWord("Downloaded")
                }
            }
        case .clipboard(let item):
            wings(size) {
                lead(item.preview) { ClipThumb(item: item).frame(width: 18, height: 18) }
            } right: {
                stateWord("Copied")
            }
        case .network(let change):
            let tint: Color = change.tone == .good ? .green : change.tone == .bad ? .red : style.text
            wings(size) {
                lead(change.parts.lead, color: change.tone == .bad ? .red : nil) { symbol(change.symbol, tint) }
            } right: {
                if let trail = change.parts.trail { stateWord(trail) }
            }
        case .charger(let message):
            let tint: Color = message.tone == .good ? .green : message.tone == .warning ? .orange : style.text
            let parts = message.parts
            wings(size) {
                lead(parts.lead) { symbol(message.symbol, tint) }
            } right: {
                if let trail = parts.trail {
                    if parts.trailIsValue { value(trail, color: message.tone == .warning ? .orange : nil) } else { stateWord(trail) }
                }
            }
        case .color(let hex):
            wings(size) {
                HStack(spacing: Wing.gap) {
                    Circle().fill(RGBA(hex: hex).color).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(style.tertiary, lineWidth: 1))
                        .frame(width: Wing.icon, height: Wing.icon)
                    Text(hex).font(Wing.label.monospaced()).foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                stateWord("Copied")
            }
        case .screenshot(let shot):
            wings(size) {
                HStack(spacing: Wing.gap) {
                    Group {
                        if let thumb = shot.thumbnail { Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill) }
                        else { Image(systemName: "photo").foregroundStyle(style.text) }
                    }
                    .frame(width: 30, height: 20).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .onDrag { NSItemProvider(contentsOf: shot.url) ?? NSItemProvider() }
                    .help("Drag into any app")
                    Text("Screenshot").font(Wing.label).foregroundStyle(style.text)
                }
            } right: {
                stateWord(settings.shelfEnabled ? "Add to Shelf" : "Show")
            }
        case .drive(let drive):
            wings(size) {
                lead(drive.name) {
                    // A drive that's already gone gets a generic document icon from the workspace; draw a drive instead.
                    if FileManager.default.fileExists(atPath: drive.url.path) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: drive.url.path)).resizable().frame(width: 18, height: 18)
                    } else {
                        symbol("externaldrive.fill", style.text)
                    }
                }
            } right: {
                EjectButton { state.drives.eject(drive) }
            }
        case .updateReady(let version):
            wings(size) {
                lead("Dōkutsu \(version) is ready") { symbol("arrow.down.circle.fill", style.accent) }
            } right: {
                Button { Updater.shared.showUpdate() } label: { Text("Update") }
                    .buttonStyle(CapsuleButtonStyle(kind: .accent))
                    .help("See what's new and install it")
            }
        case .timerDone:
            wings(size) {
                symbol("timer", style.accent)
            } right: {
                Text("Time's up").font(Wing.label).foregroundStyle(style.text)
            }
        }
    }
}

// MARK: - Collapsed island controls

/// The approval's hand, with a count badge when more requests wait. It bounces once as a request arrives,
/// on the same beat as the "Tink" sound.
private struct ApprovalIcon: View {
    @Environment(\.islandReduceMotion) private var reduceMotion
    let request: ApprovalRequest
    let count: Int
    @State private var bounces = 0

    var body: some View {
        Image(systemName: "hand.raised.fill").font(Wing.symbol).symbolRenderingMode(.hierarchical).foregroundStyle(.orange)
            .symbolEffect(.bounce, options: .nonRepeating, value: bounces)
            .frame(width: Wing.icon, height: Wing.icon)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("\(count)").font(.system(size: 9, weight: .bold).monospacedDigit()).foregroundStyle(.black)
                        .frame(minWidth: 14, minHeight: 14).background(Capsule().fill(.orange))
                        .offset(x: 5, y: -4)
                }
            }
            .onAppear {
                // Only a request that has just arrived, not one the island returns to after a pop-up.
                let age = request.timeout - request.expires.timeIntervalSinceNow
                if !reduceMotion, request.timeout > 0, age < 0.6 { bounces += 1 }
            }
    }
}

/// Deny and Allow. They take clicks only after a moment, so a click aimed at a request that just expired
/// can't land on the one that replaced it.
private struct ApprovalButtons: View {
    @Environment(\.islandStyle) private var style
    let request: ApprovalRequest
    let answer: (Bool) -> Void
    @State private var armed = false

    var body: some View {
        HStack(spacing: 6) {
            // Deny is the safe choice, so it isn't red; Allow is the one that acts.
            button("Deny", text: style.text, fill: style.surfaceHover) { answer(false) }
            button("Allow", text: .black, fill: .green) { answer(true) }
        }
        .allowsHitTesting(armed)
        .opacity(armed ? 1 : 0.6)
        .animation(Motion.fade, value: armed)
        .task(id: request.id) {
            armed = false
            do {
                try await Task.sleep(for: .milliseconds(350))
                armed = true
            } catch {}
        }
    }

    private func button(_ title: String, text: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(text)
                .padding(.horizontal, 11).frame(height: 22).background(Capsule().fill(fill))
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// A hairline along the island's bottom edge that shrinks as an approval request runs out of time.
private struct ApprovalCountdown: View {
    let request: ApprovalRequest

    var body: some View {
        if request.timeout > 0 {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                // Aimed at where it will be at the next tick, so the linear move keeps time with the clock.
                let left = max(0, request.expires.timeIntervalSince(ctx.date) - 1) / request.timeout
                Rectangle().fill(Color.orange.opacity(0.7)).frame(height: 1.5)
                    .scaleEffect(x: left, anchor: .leading)
                    .animation(.linear(duration: 1), value: left)
            }
            .allowsHitTesting(false)
        }
    }
}

/// The drive pop-up's Eject button: the only part of the pop-up that ejects.
private struct EjectButton: View {
    @Environment(\.islandStyle) private var style
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label("Eject", systemImage: "eject.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.text)
                .padding(.horizontal, 11).frame(height: 22)
                .background(Capsule().fill(hovering ? style.text.opacity(0.18) : style.surfaceHover))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering = $0 }
    }
}
