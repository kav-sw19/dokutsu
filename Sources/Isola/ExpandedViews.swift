import AppKit
import NotchCore
import SwiftUI

// MARK: - Expanded island

struct ExpandedView: View {
    @Environment(\.islandStyle) private var style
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

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(tabs, id: \.self) { t in
                    Button { model.tab = t } label: {
                        Image(systemName: t.symbol).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(t == tab ? style.accent : style.tertiary)
                            .frame(width: 26, height: 20)
                            .background(Capsule().fill(style.accent.opacity(t == tab ? 0.22 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressScaleStyle())
                    .help(t == .todo ? "To-do" : t.rawValue.capitalized)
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
                    model.expanded = false
                    model.tab = .home
                    state.openSettings()
                } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(style.tertiary)
                        .frame(width: 24, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .help("Settings")
            }
            .padding(.horizontal, floating ? 18 : 24)
            .frame(height: floating ? ExpandedStyle.cardTopRow : notch.height)
            .padding(.top, floating ? notch.height + ExpandedStyle.gap : 0)
            .animation(.easeOut(duration: 0.15), value: model.levelFeedback == nil)

            Group {
                switch tab {
                case .home: HomeTab(state: state, showsMusic: showsMusic)
                case .timer: TimerTab(timer: state.timer, stopwatch: state.stopwatch)
                case .shelf: ShelfTab(shelf: state.shelf, model: state.model)
                case .clipboard: ClipboardTab(clipboard: state.clipboard)
                case .notes: NotesTab(notes: state.notes, model: state.model)
                case .todo: TodoTab(todos: state.todos, model: state.model)
                case .shortcuts: ShortcutsTab(shortcuts: state.shortcuts)
                case .mirror: MirrorTab(mirror: state.mirror)
                }
            }
            .padding(.horizontal, floating ? 18 : 24)
            .padding(.top, 4)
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
        VStack(spacing: 8) {
            // A blocked agent always comes first, whatever the layout.
            if settings.agentApprovals {
                ForEach(inbox.approvals) { request in ApprovalCard(request: request, inbox: inbox) }
            }
            ForEach(settings.homeOrder.filter { settings.isOnHome($0) }) { module in
                self.module(module)
            }
            if settings.homeOrder.allSatisfy({ !settings.isOnHome($0) }) && inbox.approvals.isEmpty {
                Button { state.openSettings() } label: {
                    Label("Home is empty. Choose what goes here in Settings.", systemImage: "square.grid.2x2")
                        .font(.system(size: 11)).foregroundStyle(style.tertiary)
                }
                .buttonStyle(.plain).frame(height: 30)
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

struct RowBackground: ViewModifier {
    @Environment(\.islandStyle) private var style
    func body(content: Content) -> some View {
        content.padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.surface))
    }
}

struct UpNextRow: View {
    @Environment(\.islandStyle) private var style
    let event: UpcomingEvent
    let calendar: CalendarMonitor

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(nsColor: event.color)).frame(width: 3, height: 18)
            Text(event.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(style.text).lineLimit(1)
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                Text("\(event.start.formatted(date: .omitted, time: .shortened)) · \(Format.until(event.start, now: ctx.date))")
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(style.text.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let url = event.joinURL {
                Button { NSWorkspace.shared.open(url) } label: {
                    Text("Join").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 10).frame(height: 20).background(Capsule().fill(Color.green))
                }
                .buttonStyle(PressScaleStyle())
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").font(.system(size: 11)).foregroundStyle(.orange)
                Text(request.source ?? "Permission request").font(.system(size: 11, weight: .semibold)).foregroundStyle(style.secondary)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text("terminal in \(max(0, Int(request.expires.timeIntervalSince(ctx.date))))s")
                        .font(.system(size: 10).monospacedDigit()).foregroundStyle(style.tertiary)
                }
            }
            Text(request.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(style.text).lineLimit(2)
            if let detail = request.detail, detail != request.title {
                Text(detail).font(.system(size: 11, design: .monospaced)).foregroundStyle(style.secondary).lineLimit(2)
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
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium)).foregroundStyle(style.secondary).padding(.horizontal, 6)
                .help(request.location != nil ? "Answer in the terminal, and switch to it" : "Answer in the terminal")
                Button { inbox.answer(request, allow: false) } label: {
                    Text("Deny").font(.system(size: 11, weight: .semibold)).foregroundStyle(.red)
                        .padding(.horizontal, 12).frame(height: 22).background(Capsule().strokeBorder(Color.red.opacity(0.6)))
                }
                .buttonStyle(PressScaleStyle())
                Button { inbox.answer(request, allow: true) } label: {
                    Text("Allow").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 12).frame(height: 22).background(Capsule().fill(Color.green))
                }
                .buttonStyle(PressScaleStyle())
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.35)))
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
        .modifier(RowBackground())
        .onAppear { quick.refreshMic(); quick.refreshOutputs() }
    }

    @ViewBuilder
    private func action(_ item: QuickActionItem) -> some View {
        switch item {
        case .keepAwake:
            chip(quick.isAwake ? "cup.and.saucer.fill" : "cup.and.saucer", awakeLabel, on: quick.isAwake) { quick.toggleAwake() }
                .contextMenu {
                    Button("Keep awake for 15 minutes") { quick.keepAwake(for: 15 * 60) }
                    Button("Keep awake for 1 hour") { quick.keepAwake(for: 3600) }
                    Button("Keep awake for 2 hours") { quick.keepAwake(for: 7200) }
                    Button("Keep awake for 4 hours") { quick.keepAwake(for: 4 * 3600) }
                    Button("Until I turn it off") { quick.keepAwake(for: nil) }
                    if quick.isAwake { Divider(); Button("Turn off") { quick.stopAwake() } }
                }
                .help("Keep the Mac awake. Right-click for a duration.")
        case .mic:
            chip(quick.micMuted ? "mic.slash.fill" : "mic.fill", quick.micMuted ? "Muted" : "Mic", on: quick.micMuted, tint: .red) { quick.toggleMic() }
                .help("Mute the microphone in every app")
        case .colour:
            chip("eyedropper", "Colour", on: false) { quick.pickColor() }
                .help("Pick a colour on screen; its hex is copied")
        case .output:
            Menu {
                ForEach(quick.outputs) { device in
                    Button { quick.setOutput(device) } label: {
                        if device.id == quick.currentOutput { Label(device.name, systemImage: "checkmark") } else { Text(device.name) }
                    }
                }
            } label: {
                Label("Output", systemImage: "hifispeaker.fill").font(.system(size: 11, weight: .medium))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.horizontal, 8).frame(height: 22)
            .background(Capsule().fill(style.surface))
            .help("Sound output: \(currentOutputName)")
        case .lock:
            chip("lock.fill", "Lock", on: false) { quick.lockScreen() }.help("Lock the screen")
        case .screenshot:
            chip("camera.viewfinder", "Capture", on: false) { quick.screenshot() }.help("Open the Screenshot tool")
        case .sleepDisplay:
            chip("moon.zzz.fill", "Sleep", on: false) { quick.sleepDisplay() }.help("Turn the display off")
        case .darkMode:
            chip("circle.lefthalf.filled", "Dark", on: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua) {
                quick.toggleDarkMode()
            }
            .help("Switch between Light and Dark")
        }
    }

    private var awakeLabel: String {
        guard let until = quick.awakeUntil else { return "Awake" }
        if until == .distantFuture { return "On" }
        return until.formatted(date: .omitted, time: .shortened)
    }

    private var currentOutputName: String {
        let name = quick.outputs.first { $0.id == quick.currentOutput }?.name ?? "Output"
        return name.count > 14 ? String(name.prefix(13)) + "…" : name
    }

    private func chip(_ symbol: String, _ label: String, on: Bool, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).font(.system(size: 11, weight: .medium))
                .foregroundStyle(on ? (tint ?? style.accent) : style.text)
                .padding(.horizontal, 8).frame(height: 22)
                .background(Capsule().fill(on ? (tint ?? style.accent).opacity(0.2) : style.surface))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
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
                    Text(event.start.formatted(date: .omitted, time: .shortened)).font(.system(size: 10.5, weight: .semibold).monospacedDigit())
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
                        Text(Self.time(ctx.date, zone)).font(.system(size: 11.5, weight: .semibold).monospacedDigit()).foregroundStyle(style.text)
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
                            Text(drive.name).font(.system(size: 11, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                            Image(systemName: "eject.fill").font(.system(size: 9)).foregroundStyle(style.secondary)
                        }
                        .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(style.surface))
                    }
                    .buttonStyle(PressScaleStyle())
                    .help("Eject \(drive.name)")
                }
                Spacer(minLength: 0)
            }
            .modifier(RowBackground())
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
    @ObservedObject var downloads: DownloadsMonitor
    let shelf: ShelfModel

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 12)).foregroundStyle(.blue)
            ForEach(downloads.recent, id: \.self) { url in
                DownloadChip(url: url, downloads: downloads, shelf: shelf, truncation: Self.truncation(for: url, among: downloads.recent))
            }
            Spacer(minLength: 0)
        }
        .modifier(RowBackground())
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
            Text(url.lastPathComponent).font(.system(size: 11, weight: .medium)).foregroundStyle(style.text.opacity(0.9))
                .lineLimit(1).truncationMode(truncation)
        }
        .padding(.horizontal, 7).frame(maxWidth: 156, minHeight: 22)
        .background(Capsule().fill(hover ? style.surfaceHover : style.surface))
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
            Text(task.title).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
            Spacer()
            if hover, let location = task.location {
                if isAgent && location.canSendKeys {
                    Button { TerminalFocus.sendEscape(location) } label: {
                        Image(systemName: "stop.circle").font(.system(size: 12)).foregroundStyle(style.secondary)
                    }
                    .buttonStyle(.plain).help("Interrupt: press Esc in its terminal")
                }
                Button { TerminalFocus.focus(location) } label: {
                    Image(systemName: "arrow.up.forward.app").font(.system(size: 12)).foregroundStyle(style.secondary)
                }
                .buttonStyle(.plain).help("Switch to its terminal")
            }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(Format.clock(ctx.date.timeIntervalSince(task.started))).font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(style.accent)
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
                Text("Timer").font(.system(size: 12, weight: .medium)).foregroundStyle(style.text)
                Spacer()
                Text(Format.clock(timer.remaining(at: ctx.date))).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.accent)
                Button { timer.isRunning ? timer.pause() : timer.resume() } label: {
                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill").font(.system(size: 10)).foregroundStyle(style.text).frame(width: 20, height: 20)
                }
                .buttonStyle(PressScaleStyle())
            }
        }
        .modifier(RowBackground())
    }
}

// MARK: Timer

enum TimerMode: String, CaseIterable { case timer = "Timer", pomodoro = "Pomodoro", stopwatch = "Stopwatch" }

struct TimerTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var timer: TimerModel
    @ObservedObject var stopwatch: StopwatchModel
    @State private var mode: TimerMode = .timer
    private let presets: [(String, TimeInterval)] = [("1m", 60), ("5m", 300), ("10m", 600), ("25m", 1500), ("45m", 2700)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(TimerMode.allCases, id: \.self) { m in
                    Button { mode = m } label: {
                        Text(m.rawValue).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(mode == m ? style.text : style.tertiary)
                            .padding(.horizontal, 9).frame(height: 20)
                            .background(Capsule().fill(mode == m ? style.surfaceHover : .clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            switch mode {
            case .timer: timerView
            case .pomodoro: pomodoroView
            case .stopwatch: stopwatchView
            }
        }
        .onAppear {
            // Open on whatever is running.
            if timer.pomodoro != nil { mode = .pomodoro } else if stopwatch.isActive && !timer.isActive { mode = .stopwatch }
        }
    }

    // MARK: Timer

    private var timerView: some View {
        HStack(spacing: 16) {
            ring(progress: timer.isActive && timer.pomodoro == nil ? nil : 0, label: timer.pomodoro == nil && timer.isActive ? nil : "--:--", color: style.accent)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.0) { preset in
                        pill(preset.0, tint: style.accent) { timer.start(preset.1) }
                    }
                }
                HStack(spacing: 6) {
                    control("plus", "1 min", enabled: timer.isActive) { timer.add(60) }
                    control(timer.isRunning ? "pause.fill" : "play.fill", timer.isRunning || !timer.isActive ? "Pause" : "Resume", enabled: timer.isActive) {
                        timer.isRunning ? timer.pause() : timer.resume()
                    }
                    control("xmark", "Cancel", enabled: timer.isActive) { timer.cancel() }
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
            ring(progress: step == nil ? 0 : nil, label: step == nil ? "25:00" : nil, color: tint)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(step?.phase.label ?? "Focus sessions").font(.system(size: 13, weight: .semibold)).foregroundStyle(style.text)
                    HStack(spacing: 4) {
                        ForEach(1...PomodoroRules.rounds, id: \.self) { r in
                            Circle().fill(r <= (step?.round ?? 0) ? tint : style.track).frame(width: 6, height: 6)
                        }
                    }
                }
                Text("25 min focus, 5 min break, 15 after every fourth.").font(.system(size: 10.5)).foregroundStyle(style.tertiary)
                HStack(spacing: 6) {
                    if step == nil {
                        control("play.fill", "Start", enabled: true) { timer.startPomodoro() }
                    } else {
                        control(timer.isRunning ? "pause.fill" : "play.fill", timer.isRunning ? "Pause" : "Resume", enabled: true) {
                            timer.isRunning ? timer.pause() : timer.resume()
                        }
                        control("forward.end.fill", "Skip", enabled: true) { timer.skipPhase() }
                        control("stop.fill", "Stop", enabled: true) { timer.cancel() }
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
                    .foregroundStyle(stopwatch.isActive ? style.text : style.tertiary)
            }
            .frame(minWidth: 150, alignment: .leading)
            HStack(spacing: 6) {
                control(stopwatch.isRunning ? "pause.fill" : "play.fill", stopwatch.isRunning ? "Pause" : (stopwatch.isActive ? "Resume" : "Start"), enabled: true) { stopwatch.toggle() }
                control("arrow.counterclockwise", "Reset", enabled: stopwatch.isActive) { stopwatch.reset() }
            }
            Spacer(minLength: 0)
        }
        .frame(height: 64)
    }

    static func precise(_ s: TimeInterval) -> String {
        let t = max(0, s)
        let tenths = Int((t * 10).rounded(.down)) % 10
        return Format.clock(t) + ".\(tenths)"
    }

    // MARK: Pieces

    /// `progress` nil means "live from the timer"; `label` nil shows the remaining time.
    private func ring(progress: Double?, label: String?, color: Color) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            ZStack {
                ProgressRing(progress: progress ?? timer.progress(at: ctx.date), color: color, lineWidth: 5)
                Text(label ?? Format.clock(timer.remaining(at: ctx.date)))
                    .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(label == nil ? style.text : style.tertiary)
            }
        }
        .frame(width: 66, height: 66)
    }

    private func pill(_ text: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 42, height: 24).background(Capsule().fill(tint.opacity(0.18)))
        }
        .buttonStyle(PressScaleStyle())
    }

    private func control(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(style.text)
                .padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(style.surfaceHover))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

// MARK: Shelf

struct ShelfTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var shelf: ShelfModel
    @ObservedObject var model: IslandModel

    var body: some View {
        if shelf.items.isEmpty {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(model.dropTargeted ? Color.blue : style.tertiary)
                .overlay {
                    VStack(spacing: 4) {
                        Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 20))
                        Text("Drop files on the notch to keep them here").font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(model.dropTargeted ? Color.blue : style.secondary)
                }
                .frame(height: 92)
        } else {
            HStack(alignment: .top, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(shelf.items, id: \.self) { url in ShelfItem(url: url, shelf: shelf) }
                    }
                }
                .frame(height: 92)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(model.dropTargeted ? Color.blue : Color.clear, lineWidth: 1.5))
                VStack(spacing: 6) {
                    side("dot.radiowaves.left.and.right", "AirDrop") { shelf.airDrop(shelf.items) }
                    side("folder", "Reveal") { shelf.reveal(shelf.items) }
                    side("trash", "Clear") { shelf.clear() }
                }
            }
        }
    }

    private func side(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(style.text)
                .frame(width: 84, height: 26, alignment: .leading).padding(.leading, 8)
                .background(Capsule().fill(style.surfaceHover))
        }
        .buttonStyle(PressScaleStyle())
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
            Text(url.lastPathComponent).font(.system(size: 10, weight: .medium)).foregroundStyle(style.text.opacity(0.85))
                .lineLimit(2).minimumScaleFactor(0.85).truncationMode(.middle).multilineTextAlignment(.center).frame(width: 80)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hover ? style.surface : Color.clear))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(style.text.opacity(0.8))
                }
                .buttonStyle(.plain)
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

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                if notes.text.isEmpty {
                    // Same font and origin as the editor's first line (its text view pads lines by 5 pt),
                    // so the placeholder sits exactly where typing starts.
                    Text("Jot something down. It stays here until you clear it.")
                        .font(.system(size: 12.5)).foregroundStyle(style.tertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $notes.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(style.text)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    .onExitCommand { focused = false; model.expanded = false; model.tab = .home }
            }
            .padding(.horizontal, 6).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.surface))
            .frame(height: 92)
            HStack(spacing: 8) {
                Text("\(notes.text.count) characters").font(.system(size: 10)).foregroundStyle(style.tertiary)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(notes.text, forType: .string)
                }
                .disabled(notes.text.isEmpty)
                Button("Clear") { notes.text = "" }.disabled(notes.text.isEmpty)
            }
            .font(.system(size: 11, weight: .medium))
            .buttonStyle(.plain)
            .foregroundStyle(style.secondary)
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}

// MARK: Shortcuts

struct ShortcutsTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var shortcuts: ShortcutsModel
    @SwiftUI.FocusState private var searching: Bool
    private let columns = [GridItem(.adaptive(minimum: 128), spacing: 6)]

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(style.tertiary)
                TextField("Search shortcuts", text: $shortcuts.query)
                    .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(style.text)
                    .focused($searching)
                    .onSubmit { if let first = shortcuts.filtered.first { shortcuts.run(first) } }
                Button { shortcuts.load(force: true) } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold)).foregroundStyle(style.secondary)
                }
                .buttonStyle(.plain).help("Reload the list")
            }
            .padding(.horizontal, 10).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.surface))
            if shortcuts.names.isEmpty {
                Text("No shortcuts yet. Make some in the Shortcuts app.").font(.system(size: 11)).foregroundStyle(style.tertiary)
                    .frame(maxWidth: .infinity).frame(height: 70)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(shortcuts.filtered, id: \.self) { name in
                            Button { shortcuts.run(name) } label: {
                                HStack(spacing: 6) {
                                    if shortcuts.running == name { Spinner(color: style.accent).frame(width: 10, height: 10) }
                                    else { Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Self.tint(name)) }
                                    Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 9).frame(height: 26)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.surface))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                    }
                }
                .frame(height: 70)
            }
        }
        .onAppear { shortcuts.load(); DispatchQueue.main.async { searching = true } }
    }

    /// A stable colour per shortcut, like the Shortcuts app's tiles.
    static func tint(_ name: String) -> Color {
        let palette: [Color] = [.pink, .orange, .yellow, .green, .teal, .blue, .indigo, .purple]
        return palette[abs(name.unicodeScalars.reduce(0) { $0 &* 31 &+ Int($1.value) }) % palette.count]
    }
}

// MARK: Clipboard

struct ClipboardTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var clipboard: ClipboardMonitor

    var body: some View {
        if clipboard.items.isEmpty {
            VStack(spacing: 4) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 20))
                Text("Your last 20 copies appear here. Avoid copying secrets.").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(style.text.opacity(0.5))
            .frame(maxWidth: .infinity).frame(height: 104)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(clipboard.items) { item in ClipRow(item: item, clipboard: clipboard) }
                }
            }
            .frame(height: 118)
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
            Text(item.preview).font(.system(size: 12)).foregroundStyle(style.text).lineLimit(1)
            Spacer(minLength: 6)
            if copied {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
            } else if hover {
                if let action = smartAction {
                    iconButton(action.symbol, help: action.help, action: action.run)
                }
                iconButton(item.pinned ? "pin.slash.fill" : "pin.fill", help: item.pinned ? "Unpin" : "Pin: keep it, even after Clear") {
                    clipboard.togglePin(item)
                }
                iconButton("xmark", help: "Remove") { clipboard.remove(item) }
            } else if item.pinned {
                Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(style.accent)
            } else {
                Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .font(.system(size: 10)).foregroundStyle(style.text.opacity(0.4))
            }
            if let icon = item.sourceIcon { Image(nsImage: icon).resizable().frame(width: 14, height: 14).opacity(0.8) }
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hover ? style.surfaceHover : style.surface))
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

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(style.secondary)
                .frame(width: 18, height: 18).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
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
            Image(systemName: item.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(style.text.opacity(0.7))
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
            Circle().inset(by: lineWidth / 2).stroke(color.opacity(0.3), lineWidth: lineWidth)
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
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
                ZStack { style.surface; Image(systemName: "music.note").foregroundStyle(style.text.opacity(0.7)) }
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

struct MusicPlayer: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var lyrics: LyricsModel
    var showLyrics: Bool
    @State private var scrub: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ArtworkView(image: nowPlaying.artwork, icon: nowPlaying.appIcon, corner: 12)
                .frame(width: 78, height: 78)
                .onTapGesture { nowPlaying.openPlayerApp() }
            VStack(alignment: .leading, spacing: 3) {
                Text(nowPlaying.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(style.text).lineLimit(1)
                Text(nowPlaying.artist).font(.system(size: 12)).foregroundStyle(style.text.opacity(0.6)).lineLimit(1)
                if showLyrics && !lyrics.lines.isEmpty { lyricLine.padding(.top, 3) }
                progress.padding(.top, 6)
                controls.padding(.top, 2)
            }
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
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(style.accent)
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
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(style.track)
                        Capsule().fill(style.accent).frame(width: g.size.width * min(elapsed / duration, 1))
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in scrub = min(max(v.location.x / g.size.width, 0), 1) * duration }
                        .onEnded { _ in if let s = scrub { nowPlaying.seek(to: s) }; scrub = nil })
                }
                .frame(height: 4)
                HStack {
                    Text(Format.clock(elapsed))
                    Spacer()
                    Text(nowPlaying.duration > 0 ? "-" + Format.clock(nowPlaying.duration - elapsed) : "")
                }
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(style.text.opacity(0.5))
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            // Shuffle and repeat sit at the edges, dimmed when off, like the Music app.
            button("shuffle", size: 12, tint: nowPlaying.shuffleOn == true ? style.accent : style.text.opacity(0.55),
                   help: nowPlaying.shuffleOn == true ? "Shuffle is on" : "Shuffle") { nowPlaying.toggleShuffle() }
            Spacer()
            HStack(spacing: 18) {
                button("gobackward.10", size: 14, help: "Back 10 seconds") { nowPlaying.skip(by: -10) }
                    .disabled(nowPlaying.duration <= 0)
                button("backward.fill", size: 15, help: "Previous") { nowPlaying.send(.previous) }
                button(nowPlaying.isPlaying ? "pause.fill" : "play.fill", size: 20, help: nowPlaying.isPlaying ? "Pause" : "Play") {
                    nowPlaying.send(.togglePlayPause)
                }
                button("forward.fill", size: 15, help: "Next") { nowPlaying.send(.next) }
                button("goforward.10", size: 14, help: "Forward 10 seconds") { nowPlaying.skip(by: 10) }
                    .disabled(nowPlaying.duration <= 0)
            }
            Spacer()
            button(nowPlaying.repeatMode == .one ? "repeat.1" : "repeat", size: 12,
                   tint: [.one, .all].contains(nowPlaying.repeatMode) ? style.accent : style.text.opacity(0.55),
                   help: nowPlaying.repeatMode == .one ? "Repeating this song" : nowPlaying.repeatMode == .all ? "Repeating all" : "Repeat") {
                nowPlaying.cycleRepeat()
            }
        }
    }

    private func button(_ symbol: String, size: CGFloat, tint: Color? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).foregroundStyle(tint ?? style.text).frame(width: 30, height: 26)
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
    var body: some View {
        TimelineView(.periodic(from: .now, by: settings.clockSeconds ? 1 : 60)) { ctx in
            HStack(alignment: .firstTextBaseline) {
                Text(ctx.date, format: settings.clockSeconds ? .dateTime.hour().minute().second() : .dateTime.hour().minute())
                    .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(-0.8)
                    .foregroundStyle(style.text)
                Text(ctx.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(style.text.opacity(0.6))
                Spacer()
                if let focus, focus.active {
                    Label(focus.name, systemImage: focus.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(.purple)
                }
            }
        }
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
