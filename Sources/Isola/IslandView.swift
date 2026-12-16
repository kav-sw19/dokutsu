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
    let shortcuts = ShortcutsModel()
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

    var key: String {
        switch self {
        case .approval: "approval"
        case .task: "task"
        case .timer: "timer"
        case .stopwatch: "stopwatch"
        case .meeting: "meeting"
        case .music: "music"
        case .privacy: "privacy"
        }
    }
}

enum IslandMode: Equatable {
    case idle, live(Live), hud(Activity), expanded(IslandTab)

    var key: String {
        switch self {
        case .idle: "idle"
        case .live(let l): "live-" + l.key
        case .hud(let a): "hud\(a.kind)"
        case .expanded(let t): "expanded-" + t.rawValue
        }
    }

    var isExpanded: Bool { if case .expanded = self { true } else { false } }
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
    @Environment(\.islandStyle) private var style
    let state: AppState
    @ObservedObject var model: IslandModel
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var settings: Settings
    @ObservedObject var timer: TimerModel
    @ObservedObject var calendar: CalendarMonitor
    @ObservedObject var inbox: TaskInbox
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var downloads: DownloadsMonitor
    @ObservedObject var stopwatch: StopwatchModel
    @ObservedObject var lyrics: LyricsModel
    @ObservedObject var drives: DriveMonitor
    @ObservedObject var batteries: DeviceBatteries
    // The Clipboard and To-do tabs grow with their lists.
    @ObservedObject var clipboard: ClipboardMonitor
    @ObservedObject var todos: TodoModel
    let geometry: NotchGeometry

    init(state: AppState, geometry: NotchGeometry) {
        self.state = state
        model = state.model
        nowPlaying = state.nowPlaying
        settings = state.settings
        timer = state.timer
        calendar = state.calendar
        inbox = state.inbox
        privacy = state.privacy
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
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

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
        return nil
    }

    var mode: IslandMode {
        if model.expanded { return .expanded(model.tab) }
        if let a = model.activity { return .hud(a) }
        if let live { return .live(live) }
        return .idle
    }

    /// Rows under the player/clock on the Home tab.
    /// Width of `string` in the island's font, with a little slack for the rounded, mono and serif faces.
    private func text(_ string: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
        let width = (string as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width
        return ceil(width * (settings.fontStyle == .system ? 1 : 1.12))
    }

    /// One wing's width: enough for the wider side plus padding, clamped.
    private func fit(left: CGFloat, right: CGFloat, min: CGFloat, max: CGFloat = 250) -> CGFloat {
        Swift.min(max, Swift.max(min, Swift.max(left, right) + 26))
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
            case .music: settings.collapsedLyrics && showsLyrics ? 176 : n.height + 16
            case .timer: 76
            case .stopwatch: 84
            case .task(let task, let count):
                fit(left: 20 + text(count > 1 ? "\(count) tasks" : task.title, 12, .medium), right: 40, min: 100)
            case .meeting(let event): fit(left: 14 + text(event.title, 12, .medium), right: 52, min: 100)
            case .approval(let request, let count):
                fit(left: 19 + text(count > 1 ? "\(count) requests · \(request.title)" : request.title, 12, .medium), right: 118, min: 190, max: 280)
            case .privacy: 24
            }
            return CGSize(width: n.width + 2 * wing, height: n.height)
        case .hud(let a):
            // Text pop-ups are as wide as their words (between a minimum and a maximum), so short ones stay
            // compact and longer ones aren't cut off while there's room.
            let wing: CGFloat = switch a {
            case .airPods(let info): fit(left: 21 + text("Connected", 12, .medium), right: text(Symbols.airPodsBattery(info), 12, .semibold), min: 110)
            case .focus(let f): fit(left: 20, right: text(f.active ? f.name : "Off", 12, .semibold), min: 84)
            case .notify(let info): fit(left: 21 + text(info.title, 12, .medium), right: text(info.subtitle ?? "", 12, .semibold), min: 110)
            case .download(let info): fit(left: 25 + text(info.name, 12, .medium), right: 100, min: 130)
            case .clipboard(let item): fit(left: 25 + text(item.preview, 12, .medium), right: text("Copied", 12, .semibold), min: 120)
            case .network(let change): fit(left: 20, right: text(change.title, 12, .semibold), min: 84)
            case .charger(let message): fit(left: 22, right: text(message.title, 12, .semibold), min: 84)
            case .color(let hex): fit(left: 18, right: text("\(hex) copied", 12, .semibold), min: 100)
            case .screenshot: 150
            case .drive(let drive): fit(left: 25 + text(drive.name, 12, .medium), right: 70, min: 110)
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
            case .shortcuts: ShortcutsTab.contentHeight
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
        let size = size(for: mode)
        let expanded = mode.isExpanded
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
            themeBackground.opacity(themed ? 1 : 0)
                .mask(CardShape(notch: notch, split: floating ? 1 : 0))
            content(mode, size: size)
                .frame(width: size.width, height: size.height, alignment: .top)
                .id(mode.key)
                // Opacity only: scaling text during the morph is what made it look blurry.
                .transition(.asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : 0.08)),
                    removal: .opacity.animation(.easeIn(duration: 0.08))))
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
        .onDrop(of: [.fileURL], isTargeted: dropBinding, perform: drop)
        .opacity(visible ? 1 : 0)
        .environment(\.islandStyle, style)
        .fontDesign(style.fontDesign)
        .animation(settings.motion.animation(expanding: expanded), value: size)
        .animation(.easeOut(duration: 0.22), value: themed)
        .animation(.easeOut(duration: 0.22), value: outlined)
        .animation(.easeOut(duration: 0.18), value: visible)
        .onAppear { publish(size, visible) }
        .onChange(of: size) { _, s in publish(s, visible) }
        .onChange(of: visible) { _, v in publish(size, v) }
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

    private var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }

    @ViewBuilder
    private var themeBackground: some View {
        let theme = settings.theme
        if theme.glass && reduceTransparency {
            Color(white: 0.11)
        } else if theme.glass {
            ZStack { GlassBackground(); theme.background.color }
        } else {
            theme.background.color
        }
    }

    /// Pomodoro breaks show in green; focus and plain timers in the accent.
    private var timerTint: Color {
        if let phase = timer.pomodoro?.phase, phase != .focus { return .green }
        return settings.style.accent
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
        case .hud(.drive(let drive)):
            state.drives.eject(drive)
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

    @ViewBuilder
    private func liveView(_ live: Live, size: CGSize) -> some View {
        switch live {
        case .music:
            wings(size) {
                ArtworkView(image: nowPlaying.artwork, icon: nowPlaying.appIcon, corner: 6)
                    .frame(width: notch.height - 10, height: notch.height - 10)
            } right: {
                if settings.collapsedLyrics && showsLyrics {
                    // The current line, right beside the notch; shrinks to fit before it truncates.
                    TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                        let elapsed = nowPlaying.currentElapsed(at: ctx.date) + 0.2
                        let index = LRC.index(in: lyrics.lines, at: elapsed)
                        let next = (index.map { $0 + 1 } ?? 0)
                        let untilNext = next < lyrics.lines.count ? lyrics.lines[next].time - elapsed : nil
                        // Lines that don't fit scroll sideways once, finishing before the next line, instead of being cut off.
                        MarqueeText(text: index.map { lyrics.lines[$0].text }.flatMap { $0.isEmpty ? nil : $0 } ?? "♪",
                                    font: .system(size: 11.5, weight: .semibold), color: style.accent, within: untilNext)
                            .frame(height: 16)
                            .id(index ?? -1).transition(.opacity).animation(.easeOut(duration: 0.25), value: index)
                    }
                } else {
                    WaveformBars(playing: nowPlaying.isPlaying, color: nowPlaying.artwork?.averageColor ?? style.text)
                        .frame(width: 22, height: 14)
                }
            }
        case .timer:
            wings(size) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    ProgressRing(progress: timer.progress(at: ctx.date), color: timerTint, lineWidth: 2.5).frame(width: 16, height: 16)
                }
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.clock(timer.remaining(at: ctx.date)))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(timer.isRunning ? timerTint : timerTint.opacity(0.5))
                }
            }
        case .stopwatch:
            wings(size) {
                Image(systemName: "stopwatch").font(.system(size: 14, weight: .semibold)).foregroundStyle(style.accent)
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.clock(stopwatch.elapsed(at: ctx.date)))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(style.accent)
                }
            }
        case .approval(let request, let count):
            wings(size) {
                HStack(spacing: 7) {
                    Image(systemName: "hand.raised.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
                    Text(count > 1 ? "\(count) requests · \(request.title)" : request.title)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1).truncationMode(.tail)
                }
                .help([request.source, request.title, request.detail].compactMap { $0 }.joined(separator: "\n"))
            } right: {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Button { state.inbox.answer(request, allow: false) } label: {
                        Text("Deny").font(.system(size: 11, weight: .semibold)).foregroundStyle(.red)
                            .padding(.horizontal, 10).frame(height: 20).background(Capsule().strokeBorder(Color.red.opacity(0.6)))
                    }
                    .buttonStyle(PressScaleStyle())
                    Button { state.inbox.answer(request, allow: true) } label: {
                        Text("Allow").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                            .padding(.horizontal, 10).frame(height: 20).background(Capsule().fill(Color.green))
                    }
                    .buttonStyle(PressScaleStyle())
                }
            }
        case .task(let task, let count):
            wings(size) {
                HStack(spacing: 7) {
                    Spinner(color: style.accent).frame(width: 13, height: 13)
                    Text(count > 1 ? "\(count) tasks" : task.title).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.clock(ctx.date.timeIntervalSince(task.started)))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.accent)
                }
            }
        case .meeting(let event):
            wings(size) {
                HStack(spacing: 7) {
                    Circle().fill(Color(nsColor: event.color)).frame(width: 7, height: 7)
                    Text(event.title).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    Text(Format.until(event.start, now: ctx.date)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Color(nsColor: event.color))
                }
            }
        case .privacy:
            wings(size) { EmptyView() } right: { PrivacyDots(mic: privacy.micInUse, camera: privacy.cameraInUse) }
        }
    }

    @ViewBuilder
    private func hud(_ activity: Activity, size: CGSize) -> some View {
        switch activity {
        case .volume(let level, let muted):
            wings(size) {
                Image(systemName: Symbols.speaker(level, muted)).font(.system(size: 14, weight: .semibold)).foregroundStyle(style.text)
                    .contentTransition(.symbolEffect(.replace))
            } right: {
                LevelBar(value: muted ? 0 : Double(level)).frame(width: 58, height: 5)
            }
        case .capsLock(let on):
            wings(size) {
                Image(systemName: on ? "capslock.fill" : "capslock").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(on ? Color.green : Color.gray)
            } right: {
                Text(on ? "Caps On" : "Caps Off").font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? Color.green : Color.gray)
            }
        case .brightness(let level):
            wings(size) {
                Image(systemName: level < 0.3 ? "sun.min.fill" : "sun.max.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.yellow)
            } right: {
                LevelBar(value: Double(level)).frame(width: 58, height: 5)
            }
        case .keyboardLight(let level):
            wings(size) {
                Image(systemName: level <= 0 ? "light.min" : "light.max").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(level <= 0 ? Color.gray : Color.orange)
            } right: {
                LevelBar(value: Double(level)).frame(width: 58, height: 5)
            }
        case .airPods(let info):
            wings(size) {
                HStack(spacing: 6) {
                    Image(systemName: Symbols.airPods(info)).font(.system(size: 15)).foregroundStyle(style.text)
                    Text("Connected").font(.system(size: 12, weight: .medium)).foregroundStyle(style.text.opacity(0.75)).lineLimit(1)
                }
            } right: {
                Text(Symbols.airPodsBattery(info)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.green).lineLimit(1).minimumScaleFactor(0.7)
            }
        case .focus(let f):
            wings(size) {
                Image(systemName: f.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(f.active ? Color.purple : Color.gray)
            } right: {
                Text(f.active ? f.name : "Off").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(f.active ? Color.purple : Color.gray).lineLimit(1).minimumScaleFactor(0.7)
            }
        case .notify(let n):
            wings(size) {
                HStack(spacing: 7) {
                    Image(systemName: n.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(Format.color(n.color))
                    Text(n.title).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                Text(n.subtitle ?? "").font(.system(size: 12, weight: .semibold)).foregroundStyle(Format.color(n.color))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
        case .download(let info):
            wings(size) {
                HStack(spacing: 7) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: info.url.path)).resizable().frame(width: 18, height: 18)
                    Text(info.name).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text)
                        .lineLimit(1).truncationMode(.middle)
                }
            } right: {
                Label("Downloaded", systemImage: "arrow.down.circle.fill").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.blue).lineLimit(1)
            }
        case .clipboard(let item):
            wings(size) {
                HStack(spacing: 7) {
                    ClipThumb(item: item).frame(width: 18, height: 18)
                    Text(item.preview).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                Text("Copied").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.text.opacity(0.6)).lineLimit(1)
            }
        case .network(let change):
            let tint: Color = change.tone == .good ? .green : change.tone == .bad ? .red : .white
            wings(size) {
                Image(systemName: change.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
            } right: {
                Text(change.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
        case .charger(let message):
            let tint: Color = message.tone == .good ? .green : message.tone == .warning ? .orange : .white
            wings(size) {
                Image(systemName: message.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(tint)
            } right: {
                Text(message.title).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(tint)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        case .color(let hex):
            wings(size) {
                Circle().fill(RGBA(hex: hex).color).frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(style.text.opacity(0.4), lineWidth: 1))
            } right: {
                Text("\(hex) copied").font(.system(size: 12, weight: .semibold).monospaced()).foregroundStyle(style.text).lineLimit(1)
            }
        case .screenshot(let shot):
            wings(size) {
                HStack(spacing: 8) {
                    Group {
                        if let thumb = shot.thumbnail { Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill) }
                        else { Image(systemName: "photo").foregroundStyle(style.text) }
                    }
                    .frame(width: 30, height: 20).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .onDrag { NSItemProvider(contentsOf: shot.url) ?? NSItemProvider() }
                    .help("Drag into any app")
                    Text("Screenshot").font(.system(size: 12, weight: .medium)).foregroundStyle(style.text)
                }
            } right: {
                Text(settings.shelfEnabled ? "Add to Shelf" : "Show").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.accent)
            }
        case .drive(let drive):
            wings(size) {
                HStack(spacing: 7) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: drive.url.path)).resizable().frame(width: 18, height: 18)
                    Text(drive.name).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                }
            } right: {
                Label("Eject", systemImage: "eject.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(style.text)
                    .padding(.horizontal, 8).frame(height: 20).background(Capsule().fill(style.surfaceHover))
            }
        case .timerDone:
            wings(size) {
                Image(systemName: "timer").font(.system(size: 14, weight: .semibold)).foregroundStyle(style.accent)
            } right: {
                Text("Time's up").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.accent)
            }
        }
    }
}
