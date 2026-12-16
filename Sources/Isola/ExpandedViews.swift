import AppKit
import NotchCore
import SwiftUI

// MARK: - Expanded island

struct ExpandedView: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.islandReduceMotion) private var reduce
    @Namespace private var tabPill
    @State private var hoveredTab: IslandTab?
    /// Which way the content slides when the tab changes.
    @State private var forward = true
    let state: AppState
    let tab: IslandTab
    let notch: CGSize
    let showsMusic: Bool
    /// Floating style: the content sits in a card below the notch, with the tabs in its own row.
    var floating = false
    @ObservedObject var model: IslandModel
    @ObservedObject var privacy: PrivacyMonitor
    @ObservedObject var settings: Settings
    @ObservedObject var quick: QuickActions

    init(state: AppState, tab: IslandTab, notch: CGSize, showsMusic: Bool, floating: Bool = false) {
        self.floating = floating
        self.state = state
        self.tab = tab
        self.notch = notch
        self.showsMusic = showsMusic
        model = state.model
        privacy = state.privacy
        settings = state.settings
        quick = state.quick
    }

    private var tabs: [IslandTab] { IslandTab.enabled(settings) }
    /// Attached: the 14 pt top corner plus the 12 pt visible inset; Floating: just the inset.
    private var sidePadding: CGFloat { floating ? IslandMetrics.inset : 14 + IslandMetrics.inset }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(tabs, id: \.self) { t in
                    Button {
                        forward = (tabs.firstIndex(of: t) ?? 0) >= (tabs.firstIndex(of: tab) ?? 0)
                        withAnimation(reduce ? nil : .spring(response: 0.32, dampingFraction: 0.86)) { model.tab = t }
                    } label: {
                        Image(systemName: t.symbol).font(.system(size: 12.5, weight: .medium))
                            .symbolVariant(t == tab ? .fill : .none)
                            .foregroundStyle(t == tab ? style.text : hoveredTab == t ? style.secondary : style.tertiary)
                            // Multi-layer symbols (timer, note, checklist) otherwise lose their opacity under
                            // the island's custom clip shape and draw at full strength.
                            .compositingGroup()
                            .frame(width: IslandMetrics.tabButton.width + 2, height: IslandMetrics.tabButton.height)
                            .background {
                                // One glass pill that slides to the selected tab.
                                if t == tab {
                                    GlassSurface(shape: Capsule(), lit: true).matchedGeometryEffect(id: "pill", in: tabPill)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle())
                    .onHover { hoveredTab = $0 ? t : (hoveredTab == t ? nil : hoveredTab) }
                    .help(t.hint)
                    .accessibilityLabel(t.title)
                }
                Spacer()
                if let feedback = model.levelFeedback {
                    HStack(spacing: 6) {
                        Image(systemName: feedback.symbol).font(.system(size: 11, weight: .semibold))
                        LevelBar(value: Double(feedback.level)).frame(width: 64, height: 4)
                    }
                    .foregroundStyle(style.text)
                    .transition(.opacity)
                }
                if quick.isAwake {
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 11)).foregroundStyle(style.accent).help("Keeping awake")
                }
                if quick.micMuted {
                    Image(systemName: "mic.slash.fill").font(.system(size: 11)).foregroundStyle(.red).help("Microphone muted")
                }
                if settings.privacyDots { PrivacyDots(mic: privacy.micInUse, camera: privacy.cameraInUse).padding(.trailing, 6) }
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { model.userPinned.toggle() }
                } label: {
                    Image(systemName: model.userPinned ? "pin.fill" : "pin").font(.system(size: 11.5, weight: .medium))
                        .rotationEffect(.degrees(model.userPinned ? 0 : 45))
                        .foregroundStyle(model.userPinned ? style.accent : style.tertiary)
                        .frame(width: IslandMetrics.tabButton.width, height: IslandMetrics.tabButton.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .help(model.userPinned ? "Unpin: close when the pointer leaves" : "Pin: keep the island open")
                .accessibilityLabel(model.userPinned ? "Unpin the island" : "Pin the island open")
                Button {
                    // A pinned island stays open; Settings' preview takes over from there.
                    if !model.userPinned { model.expanded = false; model.tab = .home }
                    state.openSettings()
                } label: {
                    Image(systemName: "gearshape").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(style.tertiary)
                        .frame(width: IslandMetrics.tabButton.width, height: IslandMetrics.tabButton.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .help("Settings: make the island yours")
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, sidePadding)
            .frame(height: floating ? ExpandedStyle.cardTopRow : notch.height)
            .padding(.top, floating ? notch.height + ExpandedStyle.gap : 0)
            .animation(.easeOut(duration: 0.15), value: model.levelFeedback == nil)

            ZStack {
                Group {
                switch tab {
                case .home: HomeTab(state: state, showsMusic: showsMusic)
                case .timer: TimerTab(timer: state.timer, stopwatch: state.stopwatch)
                case .shelf: ShelfTab(shelf: state.shelf, model: state.model)
                case .clipboard: ClipboardTab(clipboard: state.clipboard)
                case .notes: NotesTab(notes: state.notes, model: state.model)
                case .todo: TodoTab(todos: state.todos, model: state.model)
                case .mirror: MirrorTab(mirror: state.mirror)
                }
                }
                .id(tab)
                // Tabs slide a little in the direction you moved, with a soft blur, instead of cutting.
                .transition(reduce ? .opacity : .asymmetric(
                    insertion: .offset(x: forward ? 18 : -18).combined(with: .opacity).combined(with: .modifier(active: BlurFade(radius: 6), identity: BlurFade(radius: 0))),
                    removal: .offset(x: forward ? -18 : 18).combined(with: .opacity)))
            }
            .padding(.horizontal, sidePadding)
            .padding(.top, IslandMetrics.belowTabs)
            Spacer(minLength: 0)
        }
    }
}

// MARK: Home

struct HomeTab: View {
    @Environment(\.islandStyle) private var style
    let state: AppState
    let showsMusic: Bool
    @ObservedObject var calendar: CalendarMonitor
    @ObservedObject var inbox: TaskInbox
    @ObservedObject var timer: TimerModel
    @ObservedObject var focus: FocusMonitor
    @ObservedObject var downloads: DownloadsMonitor
    @ObservedObject var settings: Settings

    init(state: AppState, showsMusic: Bool) {
        self.state = state
        self.showsMusic = showsMusic
        calendar = state.calendar
        inbox = state.inbox
        timer = state.timer
        focus = state.focus
        downloads = state.downloads
        settings = state.settings
    }

    var body: some View {
        VStack(spacing: IslandMetrics.homeSpacing) {
            // A blocked agent always comes first, whatever the layout.
            if settings.agentApprovals {
                ForEach(inbox.approvals) { request in ApprovalCard(request: request, inbox: inbox) }
            }
            ForEach(Array(settings.homeOrder.filter { settings.isOnHome($0) }.enumerated()), id: \.element) { index, module in
                self.module(module).modifier(RiseIn(index: index))
            }
            if settings.homeOrder.allSatisfy({ !settings.isOnHome($0) }) && inbox.approvals.isEmpty {
                IslandEmptyState(symbol: "square.grid.2x2", title: "Home is empty.", actionTitle: "Choose what goes here") {
                    SettingsNavigation.shared.pane = .home
                    state.openSettings()
                }
                .frame(height: IslandEmptyState.height)
            }
        }
        .onAppear { if settings.deviceBatteries { state.batteries.refresh() } }
    }

    @ViewBuilder
    private func module(_ module: HomeModule) -> some View {
        switch module {
        case .media:
            if showsMusic { MusicPlayer(nowPlaying: state.nowPlaying, lyrics: state.lyrics, showLyrics: settings.lyricsEnabled) }
            else { ClockPanel(focus: focus.state) }
        case .upNext:
            if let event = calendar.next { UpNextRow(event: event, calendar: calendar) }
        case .tasks:
            ForEach(inbox.tasks.suffix(2)) { task in TaskRow(task: task) }
        case .timer:
            if timer.isActive { TimerRow(timer: timer) }
        case .quickActions:
            if !settings.quickActionItems.isEmpty { QuickActionsRow(quick: state.quick, items: settings.quickActionItems) }
        case .drives:
            DrivesRow(drives: state.drives)
        case .batteries:
            DeviceBatteriesRow(batteries: state.batteries)
        case .downloads:
            if !downloads.recent.isEmpty { RecentDownloadsRow(downloads: downloads, shelf: state.shelf) }
        case .agenda:
            if !calendar.today.isEmpty { AgendaRow(events: calendar.today) }
        case .worldClock:
            if !settings.worldClocks.isEmpty { WorldClockRow(zones: settings.worldClocks) }
        case .macBattery:
            MacBatteryRow()
        case .systemStats:
            SystemStatsRow(stats: state.stats)
        case .weather:
            WeatherRow(weather: state.weather)
        case .todo:
            TodoHomeRow(todos: state.todos, model: state.model)
        }
    }
}

extension IslandMetrics {
    /// Footer rows under a list (counts and text actions such as Clear).
    static let footer: CGFloat = 22

    /// A list of `listRow` rows that shows up to four at once; more scroll.
    static func listHeight(items: Int) -> CGFloat {
        let rows = CGFloat(min(max(items, 1), 4))
        return rows * listRow + (rows - 1) * listSpacing
    }
}

/// A Home row that shows information: a surface, lifted by a hairline shadow on light themes.
struct RowBackground: ViewModifier {
    @Environment(\.islandStyle) private var style
    func body(content: Content) -> some View {
        content.padding(.horizontal, 10).frame(height: IslandMetrics.row)
            .glassCard()
    }
}

/// A Home row that holds controls (chips) rather than information: no surface, so chips don't sit on a
/// second fill, and the first chip lines up with the content edge.
struct BareRow: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(height: IslandMetrics.row)
    }
}

enum CapsuleKind { case neutral, accent, danger, positive }

/// The look of every capsule control: chips, presets, timer controls, Shelf actions, Allow / Deny / Join.
/// Disabled controls keep their fill and dim only the label.
struct CapsuleLabel<Content: View>: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    var kind: CapsuleKind = .neutral
    @ViewBuilder var content: Content
    @State private var hover = false

    var body: some View {
        content.font(IslandType.label).lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 11).frame(height: IslandMetrics.control)
            .background { capsuleBackground }
            .contentShape(Capsule())
            .onHover { hover = $0 }
            .animation(Motion.press, value: hover)
    }

    @ViewBuilder private var capsuleBackground: some View {
        switch kind {
        case .neutral: GlassSurface(shape: Capsule(), lit: hover && isEnabled)
        case .accent where isEnabled: AccentGlow(shape: Capsule()).brightness(hover ? 0.06 : 0)
        default: Capsule().fill(background)
        }
    }

    private var foreground: Color {
        guard isEnabled else { return style.tertiary }
        switch kind {
        case .neutral: return style.text
        case .accent: return style.onAccent
        case .danger: return .red
        case .positive: return .black
        }
    }

    private var background: Color {
        let lit = hover && isEnabled
        switch kind {
        case .neutral: return lit ? style.fillHover : style.fill
        case .accent: return style.accent.opacity(lit ? 0.26 : 0.18)
        case .danger: return Color.red.opacity(lit ? 0.24 : 0.16)
        case .positive: return isEnabled ? .green : style.fill
        }
    }
}

struct CapsuleButtonStyle: ButtonStyle {
    var kind: CapsuleKind = .neutral
    func makeBody(configuration: Configuration) -> some View {
        CapsuleLabel(kind: kind) { configuration.label }
            .modifier(PressFeedback(pressed: configuration.isPressed))
    }
}

/// The press response of `PressScaleStyle`, for button styles that draw their own capsule.
private struct PressFeedback: ViewModifier {
    var pressed: Bool
    func body(content: Content) -> some View {
        content
            .onChange(of: pressed) { _, pressed in
                if pressed && Settings.shared.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            }
            .scaleEffect(pressed ? 0.94 : 1)
            .opacity(pressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// Footer text buttons (Copy, Clear, Clear done, Terminal): accent when they can act, tertiary when they
/// can't, and a capsule on hover, so they read as buttons rather than labels.
struct TextActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TextActionLabel(configuration: configuration)
    }
}

private struct TextActionLabel: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    @State private var hover = false

    var body: some View {
        configuration.label.font(IslandType.label).lineLimit(1)
            .foregroundStyle(isEnabled ? style.accentText : style.tertiary)
            .padding(.horizontal, 8).frame(height: IslandMetrics.footer)
            .background(Capsule().fill(hover && isEnabled ? style.surfaceHover : .clear))
            .contentShape(Capsule())
            .onHover { hover = $0 }
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Every tab's empty (or loading) state, centred in the tab's content box: a glyph, what goes here,
/// and optionally how to get started.
struct IslandEmptyState: View {
    /// The content box of a tab that has nothing to list.
    static let height: CGFloat = 70

    @Environment(\.islandStyle) private var style
    var symbol: String
    /// Shows a spinner instead of the symbol.
    var loading = false
    var title: String
    var detail: String? = nil
    /// Colours the glyph and text, as the Shelf does while files are dragged over it.
    var tint: Color? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if loading { Spinner(color: style.accent).frame(width: 16, height: 16) }
                else {
                    Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(tint ?? style.secondary)
                        .frame(width: 30, height: 30)
                        .background(GlassSurface(shape: Circle()))
                }
            }
            .frame(height: 32)
            Text(title).font(IslandType.bodyEmphasis).foregroundStyle(tint ?? style.secondary)
            if let detail {
                Text(detail).font(.system(size: 11)).foregroundStyle(tint ?? style.secondary)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(TextActionStyle())
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct UpNextRow: View {
    @Environment(\.islandStyle) private var style
    let event: UpcomingEvent
    let calendar: CalendarMonitor

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(nsColor: event.color)).frame(width: 3, height: 18)
            Text(event.title).font(IslandType.bodyEmphasis).foregroundStyle(style.text).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                Text("\(event.start.formatted(date: .omitted, time: .shortened)) · \(Format.until(event.start, now: ctx.date))")
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(style.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let url = event.joinURL {
                Button { NSWorkspace.shared.open(url) } label: { Text("Join").fontWeight(.semibold) }
                    .buttonStyle(CapsuleButtonStyle(kind: .positive))
                    // 3 pt from the row's edge on every side, so the capsule nests in the row's corner.
                    .padding(.trailing, -7)
            }
        }
        .modifier(RowBackground())
        .contentShape(Rectangle())
        .onTapGesture { calendar.openCalendar() }
    }
}

/// A coding agent asking for permission: what it wants to do, and Allow / Deny / answer in the terminal.
struct ApprovalCard: View {
    @Environment(\.islandStyle) private var style
    let request: ApprovalRequest
    let inbox: TaskInbox

    // SwiftUI's line heights for these fonts, so `height(for:width:design:)`, which sizes the island, matches what's drawn.
    private static let padding: CGFloat = 10
    private static let headerHeight: CGFloat = 14
    private static let titleLine: CGFloat = 16
    private static let detailLine: CGFloat = 14

    private var detail: String? { request.detail.flatMap { $0 == request.title ? nil : $0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").font(.system(size: 11)).foregroundStyle(.orange)
                Text(request.source ?? "Permission request").font(.system(size: 11, weight: .semibold)).foregroundStyle(style.secondary)
                Spacer()
                // The timeout has a consequence, so it's information (secondary), not decoration.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text("terminal in \(max(0, Int(request.expires.timeIntervalSince(ctx.date))))s")
                        .font(IslandType.caption).foregroundStyle(style.secondary)
                }
            }
            .frame(height: Self.headerHeight)
            Text(request.title).font(IslandType.headline).foregroundStyle(style.text).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail).font(.system(size: 11, design: .monospaced)).foregroundStyle(style.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Spacer()
                // Hand the question back to the terminal, and bring that exact tab forward when we know it.
                Button {
                    inbox.answer(request, allow: nil)
                    if let location = request.location { TerminalFocus.focus(location) }
                } label: {
                    Label("Terminal", systemImage: request.location != nil ? "arrow.up.forward.app" : "terminal")
                        .labelStyle(CompactLabel())
                }
                .buttonStyle(TextActionStyle())
                .help(request.location != nil ? "Answer in the terminal, and switch to it" : "Answer in the terminal")
                Button { inbox.answer(request, allow: false) } label: { Text("Deny").fontWeight(.semibold) }
                    .buttonStyle(CapsuleButtonStyle(kind: .danger))
                Button { inbox.answer(request, allow: true) } label: { Text("Allow").fontWeight(.semibold) }
                    .buttonStyle(CapsuleButtonStyle(kind: .positive))
            }
        }
        .padding(Self.padding)
        .background(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous)
            .fill(Color.orange.opacity(style.isLight ? 0.08 : 0.10)))
        .overlay(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous).strokeBorder(Color.orange.opacity(0.18)))
    }

    /// The card's height at this width, worked out from the same fonts and line limits it draws with.
    static func height(for request: ApprovalRequest, width: CGFloat, design: Font.Design) -> CGFloat {
        let inner = width - 2 * padding
        let title = lines(request.title, font: font(13, .semibold, design), width: inner)
        var height = 2 * padding + headerHeight + 6 + CGFloat(title) * titleLine + 6 + IslandMetrics.control
        if let detail = request.detail, detail != request.title {
            // The island's `.fontDesign` wins over the detail's own monospaced design, so measure in the island's.
            height += 6 + CGFloat(lines(detail, font: font(11, .regular, design), width: inner)) * detailLine
        }
        return height
    }

    private static func font(_ size: CGFloat, _ weight: NSFont.Weight, _ design: Font.Design) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let system: NSFontDescriptor.SystemDesign = switch design {
        case .rounded: .rounded
        case .monospaced: .monospaced
        case .serif: .serif
        default: .default
        }
        return base.fontDescriptor.withDesign(system).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    /// Lines the text wraps to (one or two, as drawn).
    private static func lines(_ text: String, font: NSFont, width: CGFloat) -> Int {
        let rect = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                   options: [.usesLineFragmentOrigin], attributes: [.font: font])
        let line = NSLayoutManager().defaultLineHeight(for: font)
        return min(2, max(1, Int((rect.height / line).rounded())))
    }
}

struct QuickActionsRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var quick: QuickActions
    /// Which actions to show, in order (chosen in Settings > Home).
    var items: [QuickActionItem] = QuickActionItem.allCases

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in action(item) }
            Spacer(minLength: 0)
        }
        .modifier(BareRow())
        .onAppear { quick.refreshMic(); quick.refreshOutputs() }
    }

    @ViewBuilder
    private func action(_ item: QuickActionItem) -> some View {
        switch item {
        case .keepAwake:
            KeepAwakeChip(quick: quick)
        case .mic:
            chip(quick.micMuted ? "mic.slash.fill" : "mic.fill", quick.micMuted ? "Muted" : "Mic", kind: quick.micMuted ? .danger : .neutral) { quick.toggleMic() }
                .help("Mute the microphone in every app")
        case .colour:
            chip("eyedropper", "Colour") { quick.pickColor() }
                .help("Pick a colour on screen; its hex is copied")
        case .output:
            // A plain menu button so the chip looks like its neighbours; it names the device sound goes to now.
            Menu {
                ForEach(quick.outputs) { device in
                    Button { quick.setOutput(device) } label: {
                        if device.id == quick.currentOutput { Label(device.name, systemImage: "checkmark") } else { Text(device.name) }
                    }
                }
            } label: {
                // The speaker and a short name for where sound is going ("Speakers", "AirPods", "Display").
                CapsuleLabel {
                    Label(QuickActionsRow.friendlyOutputName(outputName), systemImage: "speaker.wave.2.fill")
                        .symbolRenderingMode(.monochrome).compositingGroup()
                }
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Sound output: \(outputName)")
        case .lock:
            chip("lock.fill", "Lock") { quick.lockScreen() }.help("Lock the screen")
        case .screenshot:
            chip("camera.viewfinder", "Capture") { quick.screenshot() }.help("Open the Screenshot tool")
        case .sleepDisplay:
            chip("moon.zzz.fill", "Sleep") { quick.sleepDisplay() }.help("Turn the display off")
        case .darkMode:
            chip("circle.lefthalf.filled", "Dark", kind: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .accent : .neutral) {
                quick.toggleDarkMode()
            }
            .help("Switch between Light and Dark")
        }
    }

    /// A short everyday name for an audio output: "MacBook Air Speakers" → "Speakers",
    /// "Kav's AirPods Pro" → "AirPods", a monitor → "Display", anything else its own name, kept short.
    static func friendlyOutputName(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods") { return "AirPods" }
        if n.contains("beats") { return "Beats" }
        if n.contains("speaker") { return "Speakers" }
        if n.contains("headphone") || n.contains("external") { return "Headphones" }
        if n.contains("display") || n.contains("hdmi") || n.contains("displayport") || n.contains("studio display") || n.contains("monitor") { return "Display" }
        if n.contains("homepod") { return "HomePod" }
        if n.contains("airplay") || n.contains("apple tv") { return "AirPlay" }
        return name.count > 12 ? String(name.prefix(11)) + "…" : name
    }

    private var outputName: String { quick.outputs.first { $0.id == quick.currentOutput }?.name ?? "Output" }

    private var shortOutputName: String {
        outputName.count > 14 ? String(outputName.prefix(13)) + "…" : outputName
    }

    private func chip(_ symbol: String, _ label: String, kind: CapsuleKind = .neutral, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(label, systemImage: symbol) }
            .buttonStyle(CapsuleButtonStyle(kind: kind))
    }
}

/// Keep Awake: says what it does ("Stay awake"), shows that it's on and for how long, and offers the
/// durations behind a visible ▾ rather than a hidden right-click.
struct KeepAwakeChip: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var quick: QuickActions

    var body: some View {
        HStack(spacing: 2) {
            Button { quick.toggleAwake() } label: {
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    Label(label(at: ctx.date), systemImage: quick.isAwake ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.plain)
            .help(quick.isAwake
                  ? "Your Mac won't go to sleep while this is on. Click to let it sleep again."
                  : "Stops your Mac going to sleep while it's on. Click to turn it on until you turn it off, or pick a time with ▾.")
            Menu {
                Section("Keep the Mac awake") {
                    Button("For 15 minutes") { quick.keepAwake(for: 15 * 60) }
                    Button("For 1 hour") { quick.keepAwake(for: 3600) }
                    Button("For 2 hours") { quick.keepAwake(for: 7200) }
                    Button("For 4 hours") { quick.keepAwake(for: 4 * 3600) }
                    Button("Until I turn it off") { quick.keepAwake(for: nil) }
                }
                if quick.isAwake { Divider(); Button("Turn off") { quick.stopAwake() } }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    .frame(width: 14, height: IslandMetrics.control).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Keep awake for a set time")
        }
        .modifier(CapsuleChrome(kind: quick.isAwake ? .accent : .neutral))
        .animation(Motion.fade, value: quick.isAwake)
    }

    private func label(at now: Date) -> String {
        guard let until = quick.awakeUntil else { return "Stay awake" }
        if until == .distantFuture { return "Awake" }
        return "Awake · " + QuickActions.shortRemaining(until, now: now)
    }
}

/// The capsule look of `CapsuleLabel`, for controls that hold more than one button.
struct CapsuleChrome: ViewModifier {
    var kind: CapsuleKind
    func body(content: Content) -> some View {
        CapsuleLabel(kind: kind) { content }
    }
}

struct DeviceBatteriesRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var batteries: DeviceBatteries

    var body: some View {
        Group {
            if !batteries.devices.isEmpty {
                HStack(spacing: 10) {
                    ForEach(batteries.devices) { d in
                        HStack(spacing: 5) {
                            Image(systemName: d.symbol).font(.system(size: 11)).foregroundStyle(style.secondary)
                            Text("\(d.percent)%").font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(d.percent <= 20 ? Color.red : style.text)
                        }
                        .help(d.name)
                    }
                    Spacer(minLength: 0)
                }
                .modifier(RowBackground())
            }
        }
        .onAppear { batteries.refresh() }
    }
}

struct AgendaRow: View {
    @Environment(\.islandStyle) private var style
    let events: [UpcomingEvent]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(events.prefix(3), id: \.id) { event in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 1).fill(Color(nsColor: event.color)).frame(width: 2.5, height: 14)
                    Text(event.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(style.secondary)
                    Text(event.title).font(.system(size: 11, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                }
                .help("\(event.title), \(event.start.formatted(date: .omitted, time: .shortened))–\(event.end.formatted(date: .omitted, time: .shortened))")
            }
            Spacer(minLength: 0)
        }
        .modifier(RowBackground())
    }
}

struct WorldClockRow: View {
    @Environment(\.islandStyle) private var style
    let zones: [String]

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            HStack(spacing: 14) {
                ForEach(zones.prefix(4), id: \.self) { zone in
                    HStack(spacing: 5) {
                        Text(WorldClock.name(for: zone)).font(.system(size: 11)).foregroundStyle(style.secondary).lineLimit(1)
                        Text(Self.time(ctx.date, zone)).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.text)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .modifier(RowBackground())
    }

    static func time(_ date: Date, _ zone: String) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: zone)
        f.dateStyle = .none
        f.timeStyle = .short
        return f.string(from: date)
    }
}

struct MacBatteryRow: View {
    @Environment(\.islandStyle) private var style
    @State private var info = MacBattery.read()

    var body: some View {
        Group {
            if let info {
                HStack(spacing: 8) {
                    Image(systemName: info.charging ? "battery.100percent.bolt" : ChargerRules.batterySymbol(info.percent))
                        .font(.system(size: 13)).foregroundStyle(info.percent <= 20 && !info.onAC ? Color.red : (info.charging ? .green : style.text))
                    Text("\(info.percent)%").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.text)
                    Text(detail(info)).font(.system(size: 11)).foregroundStyle(style.secondary)
                    Spacer(minLength: 0)
                }
                .modifier(RowBackground())
            }
        }
        .onAppear { info = MacBattery.read() }
    }

    private func detail(_ i: MacBatteryInfo) -> String {
        let left = i.minutesLeft.map { "\($0 / 60)h \($0 % 60)m" }
        if i.charging { return left.map { "Charging · full in \($0)" } ?? "Charging" }
        if i.onAC { return "Plugged in" }
        return left.map { "\($0) left" } ?? "On battery"
    }
}

struct SystemStatsRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var stats: SystemStats

    var body: some View {
        HStack(spacing: 14) {
            meter("cpu", "CPU", stats.cpu)
            meter("memorychip", "Memory", stats.memory)
            Spacer(minLength: 0)
        }
        .modifier(RowBackground())
        .onAppear { stats.start() }
        .onDisappear { stats.stop() }
    }

    private func meter(_ symbol: String, _ label: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(style.secondary)
            LevelBar(value: value).frame(width: 60, height: 4)
            Text("\(Int((value * 100).rounded()))%").font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(value > 0.85 ? Color.orange : style.text).frame(width: 34, alignment: .leading)
        }
        .help(label)
    }
}

struct DrivesRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var drives: DriveMonitor

    var body: some View {
        if !drives.drives.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "externaldrive.fill").font(.system(size: 12)).foregroundStyle(style.secondary)
                ForEach(drives.drives) { drive in
                    Button { drives.eject(drive) } label: {
                        HStack(spacing: 5) {
                            Text(drive.name)
                            Image(systemName: "eject.fill").font(.system(size: 9)).foregroundStyle(style.secondary)
                        }
                    }
                    .buttonStyle(CapsuleButtonStyle())
                    .help("Eject \(drive.name)")
                }
                Spacer(minLength: 0)
            }
            .modifier(BareRow())
        }
    }
}

extension RecentDownloadsRow {
    /// Shorten in the middle normally; when another chip starts the same way (report-v1.pdf, report-v2.pdf),
    /// shorten from the front so the part that differs stays visible.
    static func truncation(for url: URL, among urls: [URL]) -> Text.TruncationMode {
        let name = url.lastPathComponent
        let clash = urls.contains { $0 != url && $0.lastPathComponent.commonPrefix(with: name).count >= 10 }
        return clash ? .head : .middle
    }
}

struct RecentDownloadsRow: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.islandReduceMotion) private var reduce
    @ObservedObject var downloads: DownloadsMonitor
    let shelf: ShelfModel
    /// Tucked away: the chips are pulled into the download button, which shows how many are inside.
    @AppStorage("recentDownloadsTucked") private var tucked = false
    private let buttonSize: CGFloat = 24

    var body: some View {
        let buttonCentre = buttonSize / 2
        let tucked = self.tucked
        HStack(spacing: 6) {
            Button {
                withAnimation(reduce ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.78)) { self.tucked.toggle() }
            } label: {
                Image(systemName: tucked ? "arrow.down.circle.fill" : "arrow.down.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(tucked ? style.accent : style.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: buttonSize, height: buttonSize)
                    .overlay(alignment: .topTrailing) {
                        if tucked && !downloads.recent.isEmpty {
                            Text("\(downloads.recent.count)").font(.system(size: 8, weight: .bold).monospacedDigit())
                                .foregroundStyle(style.onAccent)
                                .frame(minWidth: 12, minHeight: 12).background(Circle().fill(style.accent))
                                .offset(x: 3, y: -2)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    // A little bounce as the files land in it.
                    .scaleEffect(tucked ? 1.08 : 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .help(tucked ? "Show your recent downloads" : "Tuck your recent downloads away")

            ForEach(Array(downloads.recent.enumerated()), id: \.element) { index, url in
                DownloadChip(url: url, downloads: downloads, shelf: shelf, truncation: Self.truncation(for: url, among: downloads.recent))
                    // Read the untransformed position at render time. Publishing an offset measured
                    // on the moving chip itself can feed back into the next layout pass.
                    .visualEffect { effect, geometry in
                        let centre = geometry.frame(in: .named("downloads")).midX
                        return effect.scaleEffect(tucked ? 0.12 : 1)
                            .offset(x: tucked ? buttonCentre - centre : 0)
                    }
                    .opacity(tucked ? 0 : 1)
                    .blur(radius: tucked && !reduce ? 3 : 0)
                    .animation(reduce ? .easeOut(duration: 0.15)
                               : .spring(response: 0.42, dampingFraction: 0.8).delay(Double(tucked ? index : downloads.recent.count - 1 - index) * 0.045),
                               value: tucked)
                    .allowsHitTesting(!tucked)
            }
            Spacer(minLength: 0)
        }
        .coordinateSpace(name: "downloads")
        .modifier(BareRow())
    }
}

/// One recent download: drag it into any app, click to open, right-click for more.
struct DownloadChip: View {
    @Environment(\.islandStyle) private var style
    let url: URL
    let downloads: DownloadsMonitor
    let shelf: ShelfModel
    var truncation: Text.TruncationMode = .middle
    @State private var hover = false

    var body: some View {
        HStack(spacing: 5) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 15, height: 15)
            Text(url.lastPathComponent).font(IslandType.label).foregroundStyle(style.text)
                .lineLimit(1).truncationMode(truncation)
        }
        .padding(.horizontal, 8).frame(maxWidth: 156, minHeight: IslandMetrics.control)
        .glassCapsule(lit: hover)
        .contentShape(Capsule())
        .onHover { hover = $0 }
        .onTapGesture { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Add to Shelf") { shelf.add([url]) }
            Divider()
            Button("Hide from Recent") { downloads.forget(url) }
        }
        .help(url.lastPathComponent)
    }
}

struct TaskRow: View {
    @Environment(\.islandStyle) private var style
    let task: RunningTask
    @State private var hover = false

    /// A coding agent's turn (Claude Code), which Esc interrupts. A build or script isn't stopped by Esc.
    private var isAgent: Bool { task.id.hasPrefix("claude-") }

    var body: some View {
        HStack(spacing: 8) {
            Spinner(color: style.accent).frame(width: 12, height: 12)
            Text(task.title).font(IslandType.bodyEmphasis).foregroundStyle(style.text).lineLimit(1)
            Spacer()
            if hover, let location = task.location {
                HStack(spacing: 0) {
                    if isAgent && location.canSendKeys {
                        RowIconButton(symbol: "stop.circle", help: "Interrupt: press Esc in its terminal") { TerminalFocus.sendEscape(location) }
                    }
                    RowIconButton(symbol: "arrow.up.forward.app", help: "Switch to its terminal") { TerminalFocus.focus(location) }
                }
            }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(Format.clock(ctx.date.timeIntervalSince(task.started))).font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(style.accentText)
            }
        }
        .modifier(RowBackground())
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { if let location = task.location { TerminalFocus.focus(location) } }
        .help(task.location != nil ? "Click to switch to its terminal" : "")
    }
}

struct TimerRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var timer: TimerModel
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack(spacing: 8) {
                ProgressRing(progress: timer.progress(at: ctx.date), color: style.accent, lineWidth: 2).frame(width: 13, height: 13)
                Text("Timer").font(IslandType.bodyEmphasis).foregroundStyle(style.text)
                Spacer()
                Text(Format.clock(timer.remaining(at: ctx.date))).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.accentText)
                RowIconButton(symbol: timer.isRunning ? "pause.fill" : "play.fill", help: timer.isRunning ? "Pause" : "Resume", tint: style.text) {
                    timer.isRunning ? timer.pause() : timer.resume()
                }
                .padding(.trailing, -6)
            }
        }
        .modifier(RowBackground())
    }
}

/// An icon-only button inside a row: a 24 pt target around an 11 pt glyph.
struct RowIconButton: View {
    @Environment(\.islandStyle) private var style
    let symbol: String
    let help: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint ?? style.secondary)
                .frame(width: IslandMetrics.iconHit, height: IslandMetrics.iconHit)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScaleStyle())
        .help(help)
    }
}

// MARK: Timer

enum TimerMode: String, CaseIterable { case timer = "Timer", pomodoro = "Pomodoro", stopwatch = "Stopwatch" }

struct TimerTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var timer: TimerModel
    @ObservedObject var stopwatch: StopwatchModel
    @State private var mode: TimerMode = .timer
    @Namespace private var segmentPill
    private let presets: [(String, TimeInterval)] = [("1m", 60), ("5m", 300), ("10m", 600), ("25m", 1500), ("45m", 2700)]

    /// The ring, and the controls beside it, in every mode.
    static let bodyHeight: CGFloat = 66
    /// The mode switch, then the body.
    static let contentHeight = IslandMetrics.segment + 8 + bodyHeight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // A segmented control: a recessed track with one glass pill that slides to the chosen mode.
            HStack(spacing: 0) {
                ForEach(TimerMode.allCases, id: \.self) { m in
                    Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { mode = m } } label: {
                        Text(m.rawValue).font(IslandType.segment)
                            .foregroundStyle(mode == m ? style.text : style.secondary)
                            .padding(.horizontal, 12).frame(height: IslandMetrics.segment)
                            .background {
                                if mode == m { GlassSurface(shape: Capsule(), lit: true).matchedGeometryEffect(id: "seg", in: segmentPill) }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(style.text.opacity(style.isLight ? 0.06 : 0.05)))
            Group {
                switch mode {
                case .timer: timerView
                case .pomodoro: pomodoroView
                case .stopwatch: stopwatchView
                }
            }
            .frame(height: Self.bodyHeight)
        }
        .onAppear {
            // Open on whatever is running.
            if timer.pomodoro != nil { mode = .pomodoro } else if stopwatch.isActive && !timer.isActive { mode = .stopwatch }
        }
    }

    // MARK: Timer

    private var timerView: some View {
        let running = timer.isActive && timer.pomodoro == nil
        return HStack(spacing: 16) {
            ring(progress: running ? nil : 0, label: running ? nil : "0:00", color: running ? style.accent : nil)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.0) { preset in
                        Button { timer.start(preset.1) } label: { Text(preset.0).fontWeight(.semibold).frame(minWidth: 22) }
                            .buttonStyle(CapsuleButtonStyle())
                    }
                }
                // Nothing to pause or cancel until a timer runs.
                if timer.isActive {
                    HStack(spacing: 6) {
                        control("plus", "1 min") { timer.add(60) }
                        control(timer.isRunning ? "pause.fill" : "play.fill", timer.isRunning ? "Pause" : "Resume") {
                            timer.isRunning ? timer.pause() : timer.resume()
                        }
                        control("xmark", "Cancel") { timer.cancel() }
                    }
                } else {
                    Text("Pick a length to start.").font(.system(size: 11)).foregroundStyle(style.secondary)
                        .frame(height: IslandMetrics.control)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Pomodoro

    private var pomodoroView: some View {
        let step = timer.pomodoro
        let tint: Color = step?.phase == .focus || step == nil ? style.accent : .green
        return HStack(spacing: 16) {
            ring(progress: step == nil ? 0 : nil, label: step == nil ? "25:00" : nil, color: step == nil ? nil : tint)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(step?.phase.label ?? "Focus sessions").font(IslandType.headline).foregroundStyle(style.text)
                    HStack(spacing: 4) {
                        ForEach(1...PomodoroRules.rounds, id: \.self) { r in
                            Circle().fill(r <= (step?.round ?? 0) ? tint : style.track).frame(width: 6, height: 6)
                        }
                    }
                }
                Text("25 min focus, 5 min break, 15 after every fourth.").font(.system(size: 11)).foregroundStyle(style.secondary)
                HStack(spacing: 6) {
                    if step == nil {
                        control("play.fill", "Start") { timer.startPomodoro() }
                    } else {
                        control(timer.isRunning ? "pause.fill" : "play.fill", timer.isRunning ? "Pause" : "Resume") {
                            timer.isRunning ? timer.pause() : timer.resume()
                        }
                        control("forward.end.fill", "Skip") { timer.skipPhase() }
                        control("stop.fill", "Stop") { timer.cancel() }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Stopwatch

    private var stopwatchView: some View {
        HStack(spacing: 16) {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                Text(Self.precise(stopwatch.elapsed(at: ctx.date)))
                    .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(-0.6)
                    .foregroundStyle(stopwatch.isActive ? style.text : style.secondary)
            }
            .frame(minWidth: 150, alignment: .leading)
            HStack(spacing: 6) {
                control(stopwatch.isRunning ? "pause.fill" : "play.fill", stopwatch.isRunning ? "Pause" : (stopwatch.isActive ? "Resume" : "Start")) { stopwatch.toggle() }
                control("arrow.counterclockwise", "Reset", enabled: stopwatch.isActive) { stopwatch.reset() }
            }
            Spacer(minLength: 0)
        }
    }

    static func precise(_ s: TimeInterval) -> String {
        let t = max(0, s)
        let tenths = Int((t * 10).rounded(.down)) % 10
        return Format.clock(t) + ".\(tenths)"
    }

    // MARK: Pieces

    /// `progress` nil means "live from the timer"; `label` nil shows the remaining time.
    /// `color` nil is the idle ring: a plain track and a dimmed label.
    private func ring(progress: Double?, label: String?, color: Color?) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            ZStack {
                // ProgressRing draws its track at 0.22 of the colour, so the text colour gives the neutral track.
                ProgressRing(progress: progress ?? timer.progress(at: ctx.date), color: color ?? style.text, lineWidth: 5)
                Text(label ?? Format.clock(timer.remaining(at: ctx.date)))
                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(label == nil ? style.text : style.secondary)
            }
        }
        .frame(width: 66, height: 66)
    }

    private func control(_ symbol: String, _ label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(label, systemImage: symbol).fontWeight(.semibold) }
            .buttonStyle(CapsuleButtonStyle())
            .disabled(!enabled)
    }
}

// MARK: Shelf

struct ShelfTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var shelf: ShelfModel
    @ObservedObject var model: IslandModel

    /// The tray (or drop area) height.
    static let trayHeight: CGFloat = 92

    var body: some View {
        if shelf.items.isEmpty {
            RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(model.dropTargeted ? style.accent : style.tertiary)
                .overlay {
                    IslandEmptyState(symbol: "tray.and.arrow.down", title: "Drop files on the notch to keep them here.",
                                     detail: "Drag them out when you need them.", tint: model.dropTargeted ? style.accentText : nil)
                }
                .frame(height: Self.trayHeight)
        } else {
            HStack(alignment: .top, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(shelf.items, id: \.self) { url in ShelfItem(url: url, shelf: shelf) }
                    }
                    .padding(4)
                }
                .frame(height: Self.trayHeight)
                .glassCard()
                .clipShape(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous)
                    .strokeBorder(model.dropTargeted ? style.accent : Color.clear, lineWidth: 1.5))
                // Three 24 pt actions spaced to the tray's height.
                VStack(spacing: (Self.trayHeight - 3 * IslandMetrics.control) / 2) {
                    side("dot.radiowaves.left.and.right", "AirDrop") { shelf.airDrop(shelf.items) }
                    side("folder", "Reveal") { shelf.reveal(shelf.items) }
                    side("trash", "Clear") { shelf.clear() }
                        .help("Clear the Shelf. Your files stay where they are.")
                }
            }
        }
    }

    private func side(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).labelStyle(FixedIconLabel()).fontWeight(.semibold)
                .frame(width: 76, alignment: .leading)
        }
        .buttonStyle(CapsuleButtonStyle())
    }
}

/// Icon in a fixed 16 pt column, so labels in a stack start at the same x whatever the symbol's width.
struct FixedIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) { configuration.icon.frame(width: 16); configuration.title }
    }
}

struct ShelfItem: View {
    @Environment(\.islandStyle) private var style
    let url: URL
    let shelf: ShelfModel
    @State private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 44, height: 44)
            // Wide enough that ordinary names don't break mid-word; long ones shrink a little, then truncate in the middle.
            Text(url.lastPathComponent).font(.system(size: 10, weight: .medium)).foregroundStyle(style.text)
                .lineLimit(2).minimumScaleFactor(0.85).truncationMode(.middle).multilineTextAlignment(.center).frame(width: 80)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .frame(height: ShelfTab.trayHeight - 8, alignment: .top)
        // Concentric with the tray: its 12 pt corner less the 4 pt inset.
        .background(RoundedRectangle(cornerRadius: IslandMetrics.innerRadius, style: .continuous).fill(hover ? style.surfaceHover : Color.clear))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(style.text)
                        .frame(width: IslandMetrics.iconHit, height: IslandMetrics.iconHit).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove from Shelf")
            }
        }
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { shelf.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { shelf.open(url) }
            Button("Show in Finder") { shelf.reveal([url]) }
            Button("AirDrop") { shelf.airDrop([url]) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(url) }
        }
        .help(url.path)
    }
}

// MARK: Notes

struct NotesTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var notes: NotesModel
    let model: IslandModel
    @SwiftUI.FocusState private var focused: Bool
    @State private var copied = false
    /// Clear asks once ("Clear all?") before it wipes the note.
    @State private var confirmingClear = false
    @State private var clearReset: DispatchWorkItem?

    static let editorHeight: CGFloat = 92
    static let contentHeight = editorHeight + 6 + IslandMetrics.footer

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                if notes.text.isEmpty {
                    // Same font and origin as the editor's first line (its text view pads lines by 5 pt),
                    // so the placeholder sits exactly where typing starts.
                    Text("Jot something down. It stays here until you clear it.")
                        .font(.system(size: 13)).foregroundStyle(style.secondary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $notes.text)
                    .font(.system(size: 13))
                    .foregroundStyle(style.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .onExitCommand { focused = false; model.expanded = false; model.tab = .home }
            }
            .padding(.horizontal, 6).padding(.vertical, 7)
            .glassCard()
            .frame(height: Self.editorHeight)
            HStack(spacing: 2) {
                if !notes.text.isEmpty {
                    Text("\(notes.text.count) characters").font(IslandType.caption).foregroundStyle(style.secondary)
                }
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(notes.text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                }
                .disabled(notes.text.isEmpty)
                Button(confirmingClear ? "Clear all?" : "Clear") { clear() }
                    .disabled(notes.text.isEmpty)
            }
            .buttonStyle(TextActionStyle())
            // The hover capsule's padding sits outside the content edge, so the words line up with the editor.
            .padding(.trailing, -8)
            .frame(height: IslandMetrics.footer)
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private func clear() {
        clearReset?.cancel()
        guard confirmingClear else {
            confirmingClear = true
            let reset = DispatchWorkItem { confirmingClear = false }
            clearReset = reset
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: reset)
            return
        }
        confirmingClear = false
        notes.text = ""
    }
}

// MARK: Clipboard

struct ClipboardTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var clipboard: ClipboardMonitor

    /// The tab's content height for this many items (the island is sized from it).
    static func contentHeight(items: Int) -> CGFloat {
        items == 0 ? IslandEmptyState.height : IslandMetrics.listHeight(items: items) + IslandMetrics.listSpacing + IslandMetrics.footer
    }

    var body: some View {
        if clipboard.items.isEmpty {
            IslandEmptyState(symbol: "doc.on.clipboard", title: "Things you copy appear here.",
                             detail: "Your last \(clipboard.limit) are kept. Passwords marked as secret are skipped.")
                .frame(height: IslandEmptyState.height)
        } else {
            VStack(spacing: IslandMetrics.listSpacing) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: IslandMetrics.listSpacing) {
                        ForEach(clipboard.items) { item in ClipRow(item: item, clipboard: clipboard) }
                    }
                }
                .frame(height: IslandMetrics.listHeight(items: clipboard.items.count))
                HStack(spacing: 2) {
                    Text("\(clipboard.recent.count) of \(clipboard.limit)").font(IslandType.caption).foregroundStyle(style.secondary)
                    Spacer()
                    Button("Clear") { clipboard.clear() }
                        .buttonStyle(TextActionStyle())
                        .disabled(clipboard.recent.isEmpty)
                        .help("Clear the history. Pinned items stay.")
                }
                .padding(.trailing, -8)
                .frame(height: IslandMetrics.footer)
            }
        }
    }
}

struct ClipRow: View {
    @Environment(\.islandStyle) private var style
    let item: ClipItem
    let clipboard: ClipboardMonitor
    @State private var hover = false
    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            ClipThumb(item: item).frame(width: 18, height: 18)
            Text(item.preview).font(IslandType.body).foregroundStyle(style.text).lineLimit(1)
            Spacer(minLength: 6)
            if copied {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
            } else if hover {
                HStack(spacing: 0) {
                    if let action = smartAction {
                        RowIconButton(symbol: action.symbol, help: action.help, action: action.run)
                    }
                    RowIconButton(symbol: item.pinned ? "pin.slash.fill" : "pin.fill", help: item.pinned ? "Unpin" : "Pin: keep it, even after Clear") {
                        clipboard.togglePin(item)
                    }
                    RowIconButton(symbol: "xmark", help: "Remove") { clipboard.remove(item) }
                }
                .padding(.trailing, -6)
            } else {
                // Where it came from, then when (or the pin).
                if let icon = item.sourceIcon { Image(nsImage: icon).resizable().frame(width: 14, height: 14).opacity(0.8) }
                if item.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(style.accent)
                } else {
                    Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                        .font(IslandType.caption).foregroundStyle(style.secondary)
                }
            }
        }
        .padding(.horizontal, 10).frame(height: IslandMetrics.listRow)
        .background(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous).fill(hover ? style.surfaceHover : style.surface)
            .shadow(color: style.rowShadow, radius: 1.5, y: 0.5))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture {
            clipboard.copy(item)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { copied = false }
        }
        .help("Click to copy again")
    }

    private struct SmartAction { let symbol: String; let help: String; let run: () -> Void }

    /// Links open, email addresses start a message.
    private var smartAction: SmartAction? {
        if case .link(let url) = item.content {
            return SmartAction(symbol: "arrow.up.right.square", help: "Open link") { NSWorkspace.shared.open(url) }
        }
        if case .email(let address) = item.smart, let url = URL(string: "mailto:\(address)") {
            return SmartAction(symbol: "envelope", help: "Write an email") { NSWorkspace.shared.open(url) }
        }
        return nil
    }
}

struct ClipThumb: View {
    @Environment(\.islandStyle) private var style
    let item: ClipItem
    var body: some View {
        switch item.content {
        case .image(let image):
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).clipShape(RoundedRectangle(cornerRadius: 3))
        case .files(let urls):
            Image(nsImage: NSWorkspace.shared.icon(forFile: urls[0].path)).resizable()
        case .text where item.smart != .none:
            if case .color(let hex) = item.smart {
                Circle().fill(RGBA(hex: hex).color).overlay(Circle().strokeBorder(style.tertiary, lineWidth: 1)).padding(2)
            } else {
                Image(systemName: "envelope").font(.system(size: 11, weight: .semibold)).foregroundStyle(style.secondary)
            }
        default:
            Image(systemName: item.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(style.secondary)
        }
    }
}

// MARK: - Shared pieces

struct LevelBar: View {
    @Environment(\.islandStyle) private var style
    var value: Double
    var body: some View {
        GeometryReader { g in
            // Never narrower than tall, so a low level is a dot rather than a squashed sliver.
            let fill = value > 0 ? max(g.size.height, g.size.width * min(value, 1)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(style.track)
                Capsule().fill(style.text).frame(width: fill)
            }
        }
        .animation(Motion.level, value: value)
    }
}

struct ProgressRing: View {
    @Environment(\.islandStyle) private var style
    var progress: Double
    var color: Color
    var lineWidth: CGFloat
    /// How often `progress` changes; the ring moves linearly across the whole interval instead of stalling.
    var tick: Double = 0.5
    var body: some View {
        // Inset so the stroke stays inside the frame.
        ZStack {
            Circle().inset(by: lineWidth / 2).stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(AngularGradient(colors: [color.blended(.white, 0.25), color, color.blended(.white, 0.25)], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // A soft glow on thick rings (the Timer tab), not on the small ones in rows.
                .shadow(color: color.opacity(lineWidth >= 4 ? 0.55 : 0), radius: 6)
                .animation(.linear(duration: tick), value: progress)
        }
    }
}

struct Spinner: View {
    @Environment(\.islandStyle) private var style
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            Circle().trim(from: 0, to: 0.72)
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360))
        }
    }
}

struct PrivacyDots: View {
    @Environment(\.islandStyle) private var style
    var mic: Bool
    var camera: Bool
    var body: some View {
        HStack(spacing: 4) {
            if camera { Circle().fill(Color.green).frame(width: 7, height: 7).help("Camera in use") }
            if mic { Circle().fill(style.accent).frame(width: 7, height: 7).help("Microphone in use") }
        }
    }
}

struct ArtworkView: View {
    @Environment(\.islandStyle) private var style
    var image: NSImage?
    var icon: NSImage?
    var corner: CGFloat
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if let icon {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
            } else {
                ZStack { style.surface; Image(systemName: "music.note").foregroundStyle(style.secondary) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Decorative playback indicator; this does not capture or analyse audio.
/// Paused, the bars rest as a low waveform; with reduced motion they hold still while playing.
struct WaveformBars: View {
    @Environment(\.islandStyle) private var style
    @Environment(\.islandReduceMotion) private var reduceMotion
    var playing: Bool
    var color: Color
    private let phases: [Double] = [0, 1.7, 0.9, 2.6]
    private let speeds: [Double] = [7.1, 9.3, 6.2, 8.4]
    private let resting: [CGFloat] = [4, 7, 5, 3]
    private let still: [CGFloat] = [6, 11, 8, 5]

    var body: some View {
        let moving = playing && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(playing ? color.opacity(moving ? 1 : 0.7) : style.tertiary)
                        .frame(width: 3, height: moving ? 4 + 10 * abs(sin(t * speeds[i] / 2 + phases[i])) : playing ? still[i] : resting[i])
                }
            }
            .frame(maxHeight: .infinity)
            .animation(Motion.curve(0.3), value: playing)
        }
    }
}

/// Keep the shading local to the words. Short lines leave the scene visible, while wrapped
/// lyrics carry their contrast all the way across the picture without changing the layout.
private struct PlayerTextShade: ViewModifier {
    @Environment(\.islandStyle) private var style

    func body(content: Content) -> some View {
        content.background {
            if style.hasScene {
                // Keep the fades outside the text bounds, however wide the artist or lyric.
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
                }
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                    }
                }
                .padding(.horizontal, -24).padding(.vertical, -18)
                .opacity(0.56)
                .allowsHitTesting(false)
            }
        }
    }
}

struct MusicPlayer: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var lyrics: LyricsModel
    var showLyrics: Bool
    @State private var scrub: Double?
    @State private var scrubHover = false

    /// The text column's height (taller than the 78 pt artwork), measured from the layout below; the
    /// player is framed to it so the island, sized from it, always fits.
    static func height(lyrics: Bool) -> CGFloat { 97 + (lyrics ? 37 : 0) }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            artwork
                .frame(width: 78, height: 78)
                .onTapGesture { nowPlaying.openPlayerApp() }
            VStack(alignment: .leading, spacing: 3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(nowPlaying.title).font(IslandType.title).foregroundStyle(style.text).lineLimit(1)
                    Text(nowPlaying.artist).font(IslandType.body).foregroundStyle(style.secondary).lineLimit(1)
                    if showLyrics && !lyrics.lines.isEmpty { lyricLine.padding(.top, 3) }
                }
                .modifier(PlayerTextShade())
                progress.padding(.top, 6)
                controls.padding(.top, 2)
            }
        }
        .frame(height: Self.height(lyrics: showLyrics && !lyrics.lines.isEmpty), alignment: .top)
    }

    /// The cover, or (without one) the player app's icon on a tile, so it doesn't read as a broken cover.
    @ViewBuilder
    private var artwork: some View {
        if nowPlaying.artwork == nil, let icon = nowPlaying.appIcon {
            ZStack {
                GlassSurface(shape: RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous))
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit).frame(width: 44, height: 44)
            }
        } else {
            ArtworkView(image: nowPlaying.artwork, icon: nowPlaying.appIcon, corner: IslandMetrics.rowRadius)
        }
    }

    /// The line being sung now, crossfading as the song moves on.
    private var lyricLine: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let index = LRC.index(in: lyrics.lines, at: nowPlaying.currentElapsed(at: ctx.date) + 0.2)
            let text = index.map { lyrics.lines[$0].text } ?? ""
            // Up to two lines, shrinking a little before it would truncate; the space is always two lines
            // tall so the island doesn't jump as short and long lines alternate.
            Text(text.isEmpty ? "♪" : text)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(style.accentText)
                .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .id(index ?? -1)
                .transition(.opacity)
                .animation(.easeOut(duration: 0.25), value: index)
        }
        .frame(height: 31, alignment: .topLeading)
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let duration = max(nowPlaying.duration, 0.01)
            let elapsed = scrub ?? nowPlaying.currentElapsed(at: ctx.date)
            VStack(spacing: 3) {
                // A 14 pt target around a 4 pt track (6 pt while hovered); it lays out as 4 pt.
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(style.track)
                        // A lit gradient with a soft glow, like the timer ring.
                        Capsule().fill(LinearGradient(colors: [style.accent.blended(.white, 0.2), style.accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * min(elapsed / duration, 1))
                            .shadow(color: style.accent.opacity(style.isLight ? 0.25 : 0.5), radius: 5)
                    }
                    .frame(height: scrubHover || scrub != nil ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { scrubHover = $0 }
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in scrub = min(max(v.location.x / g.size.width, 0), 1) * duration }
                        .onEnded { _ in if let s = scrub { nowPlaying.seek(to: s) }; scrub = nil })
                }
                .frame(height: 14)
                .padding(.vertical, -5)
                .animation(Motion.press, value: scrubHover)
                HStack {
                    Text(Format.clock(elapsed)).modifier(PlayerTextShade())
                    Spacer()
                    Text(nowPlaying.duration > 0 ? "-" + Format.clock(nowPlaying.duration - elapsed) : "")
                        .modifier(PlayerTextShade())
                }
                .font(IslandType.caption)
                .foregroundStyle(style.secondary)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            // Shuffle and repeat sit at the edges, dimmed when off, like the Music app.
            button("shuffle", size: 12, on: nowPlaying.shuffleOn == true,
                   help: nowPlaying.shuffleOn == true ? "Shuffle is on" : "Shuffle") { nowPlaying.toggleShuffle() }
            Spacer()
            HStack(spacing: 18) {
                button("gobackward.10", size: 14, help: "Back 10 seconds") { nowPlaying.skip(by: -10) }
                    .disabled(nowPlaying.duration <= 0)
                button("backward.fill", size: 15, help: "Previous") { nowPlaying.send(.previous) }
                // The focal point: a solid disc with the glyph cut in, like a physical play button.
                Button { nowPlaying.send(.togglePlayPause) } label: {
                    Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(style.isLight ? Color.white : Color.black)
                        .offset(x: nowPlaying.isPlaying ? 0 : 1)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(style.text).shadow(color: style.text.opacity(style.isLight ? 0.2 : 0.35), radius: 8))
                        .contentShape(Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressScaleStyle())
                .frame(height: 26)
                .help(nowPlaying.isPlaying ? "Pause" : "Play")
                button("forward.fill", size: 15, help: "Next") { nowPlaying.send(.next) }
                button("goforward.10", size: 14, help: "Forward 10 seconds") { nowPlaying.skip(by: 10) }
                    .disabled(nowPlaying.duration <= 0)
            }
            Spacer()
            button(nowPlaying.repeatMode == .one ? "repeat.1" : "repeat", size: 12,
                   on: [.one, .all].contains(nowPlaying.repeatMode),
                   help: nowPlaying.repeatMode == .one ? "Repeating this song" : nowPlaying.repeatMode == .all ? "Repeating all" : "Repeat") {
                nowPlaying.cycleRepeat()
            }
        }
    }

    /// `on` is for shuffle and repeat: nil is a plain transport button; false is dimmed; true sits on an
    /// accent capsule, which stays distinct even when the accent is white (Liquid Glass).
    private func button(_ symbol: String, size: CGFloat, on: Bool? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(on == nil ? style.text : on == true ? style.accent : style.secondary)
                .compositingGroup()
                .shadow(color: style.hasScene ? .black : .clear, radius: 2, y: 1)
                .background(Capsule().fill(on == true ? style.accentFill : .clear).frame(width: 26, height: 22))
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScaleStyle())
        .help(help)
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && Settings.shared.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// One line that scrolls sideways (once, after a short pause) when it's wider than its space,
/// instead of being cut off. Reduced motion leaves it still.
struct MarqueeText: View {
    @Environment(\.islandReduceMotion) private var reduceMotion
    let text: String
    let font: Font
    let color: Color
    /// Finish scrolling within this many seconds (for lyrics: before the next line).
    var within: Double? = nil
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var scrolled = false

    var body: some View {
        let overflow = max(0, textWidth - boxWidth)
        GeometryReader { box in
            Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
                .background(GeometryReader { t in Color.clear.onAppear { textWidth = t.size.width } })
                .offset(x: scrolled ? -overflow : 0)
                .frame(maxWidth: .infinity, alignment: overflow > 0 ? .leading : .trailing)
                .onAppear { boxWidth = box.size.width }
                .onChange(of: box.size.width) { _, w in boxWidth = w }
        }
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: overflow > 0 ? 0.04 : 0),
                                     .init(color: .black, location: overflow > 0 ? 0.96 : 1), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .onChange(of: textWidth) { _, _ in startScroll() }
        .onChange(of: boxWidth) { _, _ in startScroll() }
    }

    private func startScroll() {
        let overflow = textWidth - boxWidth
        guard overflow > 0, !scrolled, !reduceMotion, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // About 40 points a second after a short pause, faster if the next lyric line is close.
        let comfortable = Double(overflow / 40)
        let duration = within.map { min(comfortable, max(0.8, $0 - 1.2)) } ?? comfortable
        withAnimation(.linear(duration: duration).delay(0.8)) { scrolled = true }
    }
}

struct ClockPanel: View {
    @ObservedObject private var settings = Settings.shared
    @Environment(\.islandStyle) private var style
    var focus: FocusState?
    /// The hero clock's line; the island is sized from it.
    static let height: CGFloat = 54
    var body: some View {
        TimelineView(.periodic(from: .now, by: settings.clockSeconds ? 1 : 60)) { ctx in
            HStack(alignment: .center, spacing: 14) {
                Text(ctx.date, format: settings.clockSeconds ? .dateTime.hour().minute().second() : .dateTime.hour().minute())
                    .font(.system(size: 46, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(-1.4)
                    // Lit from above: full strength at the top, softening towards the baseline.
                    .foregroundStyle(LinearGradient(colors: [style.text, style.text.opacity(style.isLight ? 0.82 : 0.72)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: style.isLight ? .clear : style.accent.opacity(0.25), radius: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.date, format: .dateTime.weekday(.wide)).textCase(.uppercase)
                        .font(.system(size: 10, weight: .semibold)).tracking(1.1).foregroundStyle(style.accentText)
                    Text(ctx.date, format: .dateTime.day().month(.wide))
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(style.secondary)
                }
                Spacer()
                if let focus, focus.active {
                    Label(focus.name, systemImage: focus.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.purple)
                }
            }
        }
        .frame(height: Self.height, alignment: .top)
    }
}

// MARK: - Helpers

extension Format {
    static func color(_ name: String) -> Color {
        switch name.lowercased() {
        case "green": .green
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "blue": .blue
        case "purple": .purple
        case "pink": .pink
        case "cyan": .cyan
        default: .white
        }
    }
}

enum Symbols {
    static func speaker(_ level: Float, _ muted: Bool) -> String {
        if muted || level == 0 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    static func battery(_ percent: Int) -> String {
        switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    static func airPods(_ info: AirPodsInfo) -> String {
        let n = info.name.lowercased()
        if info.isHeadphones || n.contains("max") { return "airpodsmax" }
        if n.contains("pro") { return "airpods.pro" }
        if n.contains("airpods") { return "airpods" }
        return "headphones"
    }

    static func airPodsBattery(_ info: AirPodsInfo) -> String {
        if let l = info.left, let r = info.right { return l == r ? "\(l)%" : "L \(l)% R \(r)%" }
        if let v = info.single ?? info.left ?? info.right { return "\(v)%" }
        return ""
    }
}

extension NSImage {
    /// Average colour, used to tint the waveform to the album art.
    var averageColor: Color? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        var r = Double(pixel[0]) / 255, g = Double(pixel[1]) / 255, b = Double(pixel[2]) / 255
        let maxC = max(r, g, b, 0.001)
        if maxC < 0.6 { r = r / maxC * 0.75 + 0.15; g = g / maxC * 0.75 + 0.15; b = b / maxC * 0.75 + 0.15 }
        return Color(red: r, green: g, blue: b)
    }
}
