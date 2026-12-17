import AppKit
import Combine
import NotchCore
import SwiftUI

/// The settings window, opened from the cog, the menu bar item or by opening the app again.
final class SettingsWindowController {
    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?
    private var focusObservers: [NSObjectProtocol] = []
    private var paneObserver: AnyCancellable?
    private var lastReopen = Date.distantPast

    func close() { window?.close() }

    func show(pane: SettingsPane? = nil) {
        if let pane { SettingsNavigation.shared.pane = pane }
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(settings: .shared))
            // Only the minimum comes from SwiftUI, so the window can be resized freely above it.
            host.sizingOptions = [.minSize]
            let w = NSWindow(contentViewController: host)
            w.title = "Dōkutsu"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: SettingsView.idealSize.width, height: SettingsView.idealSize.height))
            place(w)
            window = w
            closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                IslandPreview.shared.end()
                // Back to a menu bar-only app once Settings closes.
                NSApp.setActivationPolicy(.accessory)
            }
            // Let the island go while you're in another app; hold it again when you come back.
            let center = NotificationCenter.default
            focusObservers = [
                center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak w] _ in
                    if w?.isVisible == true { IslandPreview.shared.resume() }
                },
                center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in IslandPreview.shared.pause() },
            ]
            // The island follows the pane: open for looks and layout, closed for pop-ups.
            paneObserver = SettingsNavigation.shared.$pane.sink { [weak self] pane in
                IslandPreview.shared.follow(pane ?? .start)
                self?.window?.title = (pane ?? .start).label
            }
        }
        IslandPreview.shared.begin()
        IslandPreview.shared.follow(SettingsNavigation.shared.pane ?? .start)
        window?.title = (SettingsNavigation.shared.pane ?? .start).label
        // A menu bar-only app is often refused focus, which leaves the window inactive: grey switches and
        // sidebar. While Settings is open, be a regular app (Dock icon, ⌘-Tab) so it can become active.
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // macOS can refuse an app's own request to come forward. Launch Services' "open" can make it active,
        // like a Dock click; it arrives as a reopen, which shows this window again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard !NSApp.isActive, Date().timeIntervalSince(self.lastReopen) > 2 else { return }
            self.lastReopen = Date()
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
        }
    }

    /// Centred, but below the open island so the live preview isn't covered: shorter if needed, down to the minimum.
    private func place(_ w: NSWindow) {
        w.center()
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let maxTop = screen.frame.maxY - 340
        var frame = w.frame
        frame.origin.x = screen.frame.midX - frame.width / 2
        if frame.maxY > maxTop {
            frame.size.height = max(SettingsView.minSize.height, min(frame.height, maxTop - visible.minY))
            frame.origin.y = max(visible.minY, maxTop - frame.height)
        }
        w.setFrame(frame, display: false)
    }
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case start, look, home, tabs, popups, behaviour, advanced
    var id: String { rawValue }

    var label: String {
        switch self {
        case .start: "Start"
        case .look: "Look"
        case .home: "Home"
        case .tabs: "Tabs"
        case .popups: "Pop-ups"
        case .behaviour: "Behaviour"
        case .advanced: "Advanced"
        }
    }

    /// One line under the name in the sidebar, so you know where things are before you click.
    var subtitle: String {
        switch self {
        case .start: "Set up in three steps"
        case .look: "Theme, shape and size"
        case .home: "The first tab: rows and order"
        case .tabs: "Shelf, clipboard, notes, to-do"
        case .popups: "On the closed island"
        case .behaviour: "Opening, shortcut, full screen"
        case .advanced: "Updates, reset, developer tools"
        }
    }

    var symbol: String {
        switch self {
        case .start: "sparkles"
        case .look: "paintpalette"
        case .home: "house"
        case .tabs: "square.grid.2x2"
        case .popups: "bell.badge"
        case .behaviour: "cursorarrow.motionlines"
        case .advanced: "gearshape.2"
        }
    }

    /// Whether the live preview shows the open island (true) or the closed one, where pop-ups appear.
    var previewsOpenIsland: Bool { self != .popups }
}

/// Which pane is showing; shared so the window can be opened on a given pane.
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var pane: SettingsPane? = .start
    /// What the search field holds; while it's not empty the sidebar lists matching settings.
    @Published var query = ""
    /// The section a search result points at: scrolled to and briefly highlighted.
    @Published var highlightedSection: String?
    @Published var scrollRequest = 0
    private var clearWork: DispatchWorkItem?

    func open(_ entry: SettingsEntry) {
        pane = entry.pane
        highlightedSection = entry.section
        // After the pane has drawn, ask it to scroll; then let the highlight fade.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { self.scrollRequest += 1 }
        clearWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.highlightedSection = nil }
        clearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }
}

struct SettingsView: View {
    static let minSize = CGSize(width: 820, height: 620)
    static let idealSize = CGSize(width: 820, height: 720)
    @ObservedObject var settings: Settings
    @ObservedObject private var nav = SettingsNavigation.shared
    private var pane: SettingsPane { nav.pane ?? .start }

    var body: some View {
        NavigationSplitView {
            Group {
                if nav.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    paneList
                } else {
                    SettingsSearchResults(query: nav.query) { nav.open($0) }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { sidebarBrand }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if settings.showSupportLink { sidebarSupportLink }
            }
            .searchable(text: $nav.query, placement: .sidebar, prompt: "Search settings")
            .navigationSplitViewColumnWidth(230)
        } detail: {
            ScrollViewReader { proxy in
                detail
                    .onChange(of: nav.scrollRequest) {
                        guard let section = nav.highlightedSection else { return }
                        withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(SearchAnchor.scrollID(section), anchor: .top) }
                    }
            }
        }
        .frame(minWidth: Self.minSize.width, idealWidth: Self.idealSize.width,
               minHeight: Self.minSize.height, idealHeight: Self.idealSize.height)
    }

    private var sidebarBrand: some View {
        HStack(spacing: 10) {
            SettingsSeal()
            VStack(alignment: .leading, spacing: 1) {
                Text("Dōkutsu").font(.callout.weight(.semibold))
                Text("洞窟").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var sidebarSupportLink: some View {
        KoFiLink {
            Label("Support on Ko-fi", systemImage: "cup.and.saucer")
        }
        .help("Buy the developer a coffee on Ko-fi")
        .accessibilityLabel("Buy the developer a coffee on Ko-fi")
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var paneList: some View {
            List(SettingsPane.allCases, selection: $nav.pane) { p in
                HStack(spacing: 10) {
                    Image(systemName: p.symbol).font(.system(size: 14)).frame(width: 20).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.label)
                        Text(p.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.vertical, 3)
                .tag(p)
            }
    }

    private var detail: some View {
            Group {
                switch pane {
                case .start: StartPane(settings: settings)
                case .look: LookPane(settings: settings)
                case .home: HomePane(settings: settings)
                case .tabs: TabsPane(settings: settings)
                case .popups: PopupsPane(settings: settings)
                case .behaviour: BehaviourPane(settings: settings)
                case .advanced: AdvancedPane(settings: settings)
                }
            }
            .formStyle(.grouped)
            // A translucent bar the pane scrolls under, rather than a strip that cuts rows off.
            .safeAreaInset(edge: .bottom, spacing: 0) { PreviewBar(settings: settings, preview: .shared, pane: pane) }
            .navigationTitle(pane.label)
    }
}

private struct KoFiLink<Label: View>: View {
    @ViewBuilder let label: () -> Label

    var body: some View {
        Link(destination: URL(string: "https://ko-fi.com/kav19")!) {
            label().font(.caption).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .environment(\.openURL, OpenURLAction { url in
            NSWorkspace.shared.open(url) ? .handled : .discarded
        })
    }
}

private struct SettingsSeal: View {
    private static let image = Bundle.main.url(forResource: "Seal", withExtension: "png").flatMap(NSImage.init(contentsOf:))

    var body: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
        }
    }
}

/// Along the bottom of every pane: the live preview switch and what the island is showing.
struct PreviewBar: View {
    @ObservedObject var settings: Settings
    @ObservedObject var preview: IslandPreview
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 12) {
            Toggle(isOn: Binding(get: { settings.keepIslandOpenInSettings }, set: { on in
                settings.keepIslandOpenInSettings = on
                on ? preview.begin() : preview.end()
            })) {
                Text("Live preview").font(.callout)
            }
            .toggleStyle(.switch).controlSize(.small)
            .help("Keeps the island open while Settings is open, so you see each change on the notch as you make it.")
            if settings.keepIslandOpenInSettings {
                Text(pane.previewsOpenIsland ? "The island above changes as you go" : "Press Show to try a pop-up")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if settings.keepIslandOpenInSettings {
                Picker("Island", selection: $preview.open) {
                    Text("Open").tag(true)
                    Text("Closed").tag(false)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 140)
                .accessibilityLabel("Island")
            } else {
                Text("Hover over the notch to see changes").font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.bar)
    }
}

/// Accessibility access, which replacing Apple's pop-ups and showing Caps Lock need.
enum AccessibilityAccess {
    /// Shows macOS's prompt, which leads to Privacy & Security in System Settings.
    static func request() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

extension View {
    /// Keeps `trusted` up to date: access is granted in System Settings, so check again on coming back.
    func trackingAccessibility(_ trusted: Binding<Bool>) -> some View {
        onAppear { trusted.wrappedValue = AXIsProcessTrusted() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                trusted.wrappedValue = AXIsProcessTrusted()
            }
    }
}

/// A button that copies text and says "Copied" for two seconds.
struct CopyButton: View {
    let title: String
    let text: String
    @State private var copies = 0
    @State private var copied = false

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            copies += 1
            let copy = copies
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copies == copy { copied = false } }
        } label: {
            if copied { Label("Copied", systemImage: "checkmark") } else { Text(title) }
        }
    }
}

// MARK: - Start

struct StartPane: View {
    @ObservedObject var settings: Settings
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    /// A preset waiting for confirmation, because picking it would replace your own mix of switches.
    @State private var replacing: Preset?
    private let nav = SettingsNavigation.shared

    var body: some View {
        Form {
            if !welcomeSeen {
                Section {
                    WelcomeCard(settings: settings) { withAnimation { welcomeSeen = true } }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            Section {
                HStack(spacing: 10) {
                    ForEach([Preset.minimal, .normal, .advanced]) { p in
                        PresetCard(preset: p, selected: settings.preset == p) {
                            if settings.preset == .custom { replacing = p } else { settings.apply(p) }
                        }
                    }
                }
                .padding(.vertical, 4)
                if settings.preset == .custom {
                    Label("Custom: you've changed some switches. Pick a preset to start again.", systemImage: Preset.custom.symbol)
                        .font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                StepHeader(number: 1, title: "How much should the island do?")
            } footer: {
                Text("To-do, Mirror and extra Home rows are separate. Turn them on in Tabs and Home.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                ThemeStrip(settings: settings)
                Button("More themes, shapes and sizes…") { nav.pane = .look }.buttonStyle(.link)
            } header: {
                StepHeader(number: 2, title: "Pick a look")
            }

            Section {
                ShortcutRow(symbol: SettingsPane.home.symbol, title: "Arrange the Home tab", detail: "Music, meetings, timer and more, in your order") { nav.pane = .home }
                ShortcutRow(symbol: SettingsPane.tabs.symbol, title: "Turn tabs on or off", detail: "Shelf, clipboard, notes, to-do, Mirror") { nav.pane = .tabs }
                ShortcutRow(symbol: SettingsPane.popups.symbol, title: "Choose your pop-ups", detail: "Volume, AirPods, charger, live activities…") { nav.pane = .popups }
            } header: {
                StepHeader(number: 3, title: "Choose what you see")
            }

            Section {
                Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                Toggle("Open when the pointer rests on the notch", isOn: $settings.expandOnHover)
            } header: { SearchAnchor("Basics") }
        }
        .confirmationDialog("Replace your switches with \(replacing?.label ?? "")?",
                            isPresented: Binding(get: { replacing != nil }, set: { if !$0 { replacing = nil } }),
                            presenting: replacing) { p in
            Button("Replace") { settings.apply(p) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your look and Home order stay the same.")
        }
    }
}

/// First launch: what the island is, how to open it, and the Accessibility access it needs. Shown until Got it.
struct WelcomeCard: View {
    @ObservedObject var settings: Settings
    let dismiss: () -> Void
    @State private var trusted = AXIsProcessTrusted()

    private var introduction: String {
        var ways = settings.expandOnHover ? ["hover over the notch", "click it"] : ["click the notch"]
        if let shortcut = settings.openShortcut?.display { ways.append("press \(shortcut)") }
        let open = ways.count > 2 ? ways.dropLast().joined(separator: ", ") + ", or " + ways.last! : ways.joined(separator: " or ")
        let island = settings.keepIslandOpenInSettings
            ? "That's your island, open above this window. It usually stays tucked into the notch."
            : "Your island lives in the notch at the top of the screen."
        return "\(island) To open it, \(open). The cog on the island brings you back here."
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "capsule.tophalf.filled").font(.system(size: 28)).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SettingsSeal()
                    Text("Welcome to Dōkutsu").font(.title3.weight(.semibold))
                }
                Text(introduction).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if settings.replaceSystemHUD && !trusted {
                    HStack {
                        Text("To replace Apple's volume and brightness pop-ups, Dōkutsu needs Accessibility access.")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Allow…") { AccessibilityAccess.request() }.controlSize(.small)
                    }
                    .padding(.top, 2)
                }
                HStack {
                    Spacer()
                    Button("Got it", action: dismiss).buttonStyle(.borderedProminent).controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.accentColor.opacity(0.08)))
        .trackingAccessibility($trusted)
    }
}

struct StepHeader: View {
    let number: Int
    let title: String
    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 18, height: 18).background(Circle().fill(Color.accentColor))
            SearchAnchor(title).font(.headline).foregroundStyle(.primary)
        }
    }
}

/// A row that takes you to another pane.
struct ShortcutRow: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The first few themes in one row, for the Start pane.
struct ThemeStrip: View {
    @ObservedObject var settings: Settings
    var body: some View {
        let themes = Array(settings.allThemes.prefix(5))
        HStack(spacing: 10) {
            ForEach(themes) { theme in
                ThemeCard(theme: theme, selected: settings.themeID == theme.id) { settings.themeID = theme.id }
            }
        }
        .padding(.vertical, 4)
    }
}

struct UpdatesSection: View {
    @ObservedObject var updater: Updater

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    SettingsSeal()
                    Text("Dōkutsu").font(.headline)
                }
                Text("洞窟 · Japanese for cave").font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Check for updates automatically", isOn: $updater.automaticChecks)
            Toggle("Download and install them in the background", isOn: $updater.automaticDownloads)
                .disabled(!updater.automaticChecks)
            LabeledContent {
                Button("Check Now") { updater.checkNow() }.disabled(!updater.canCheck)
            } label: {
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                if let last = updater.lastCheck {
                    Text("Last checked \(last.formatted(.relative(presentation: .named)))")
                }
            }
            Link("github.com/kav-sw19/dokutsu", destination: URL(string: "https://github.com/kav-sw19/dokutsu")!)
        } header: { SearchAnchor("Updates") }
    }
}

// MARK: - Behaviour

struct BehaviourPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Open when the pointer rests on the notch", isOn: $settings.expandOnHover)
                LabeledContent("Delay before opening") {
                    HStack {
                        Slider(value: $settings.hoverDelay, in: 0.05...0.6, step: 0.05).frame(width: 180)
                        Text("\(Int(settings.hoverDelay * 1000)) ms").monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                    }
                }
                .disabled(!settings.expandOnHover)
                LabeledContent {
                    ShortcutRecorder(combo: $settings.openShortcut)
                } label: {
                    Text("Keyboard shortcut")
                    Text("Opens and closes the island from anywhere. Esc closes it, and the arrow keys switch tabs.")
                }
                Toggle("Scroll over the island for volume, swipe to skip", isOn: $settings.scrollGestures)
            } header: {
                SearchAnchor("Opening and gestures")
            } footer: {
                Text("Clicking the notch always opens it, even with these off.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(isOn: $settings.quietInFullScreen) {
                    Text("Stay quiet while an app is full screen")
                    Text("Still shows volume, timers and Claude Code approvals.")
                }
                Toggle(isOn: $settings.keepAwakeOnLaunch) {
                    Text("Keep the Mac awake from launch")
                    Text("Turns on Keep Awake whenever Dōkutsu starts. A session that's on when Dōkutsu quits or updates comes back by itself either way.")
                }
                Toggle("Trackpad haptics on island buttons", isOn: $settings.haptics)
            } header: { SearchAnchor("While you work") }
            Section {
                Toggle("Round the bottom corners of the screen", isOn: $settings.roundedCorners)
                Toggle(isOn: $settings.hideFromCapture) {
                    Text("Hide the island from screenshots and screen sharing")
                    Text("Some apps can still capture it.")
                }
            } header: { SearchAnchor("Screen and privacy") }
        }
    }
}

struct PresetCard: View {
    let preset: Preset
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: preset.symbol).font(.title2).foregroundStyle(selected ? Color.accentColor : .secondary)
                Text(preset.label).font(.headline)
                Text(preset.blurb).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Look

struct LookPane: View {
    @ObservedObject var settings: Settings
    @ObservedObject private var preview = IslandPreview.shared
    @State private var more = false
    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    private func card(_ theme: Theme) -> some View {
        ThemeCard(theme: theme, selected: settings.themeID == theme.id) { settings.themeID = theme.id }
            .contextMenu {
                Button("Duplicate") { settings.duplicate(theme) }
                if !theme.builtIn { Button("Delete", role: .destructive) { settings.delete(theme) } }
            }
    }

    var body: some View {
        Form {
            if !settings.keepIslandOpenInSettings {
                Section {
                    ThemePreview().environment(\.islandStyle, settings.style).fontDesign(settings.style.fontDesign)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
            Section {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(settings.allThemes.filter { $0.scene == nil }) { card($0) }
                    Button { settings.duplicate(settings.theme) } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(.secondary)
                                .overlay(Image(systemName: "plus").font(.title3).foregroundStyle(.secondary))
                                .frame(height: 58)
                            Text("Make your own").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Copies the current theme so you can change its colours")
                }
                .padding(.vertical, 4)
            } header: {
                SearchAnchor("Theme")
            } footer: {
                Text("Right-click a theme to duplicate or delete it.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(settings.allThemes.filter { $0.scene != nil }) { card($0) }
                }
                .padding(.vertical, 4)
            } header: {
                SearchAnchor("Scenes")
            } footer: {
                Text("A picture fills the open island. The closed island stays black so it blends with the camera.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if settings.theme.glass {
                GlassTransparencyNote()
            }
            if !settings.theme.builtIn {
                ThemeEditor(settings: settings, theme: settings.theme)
            }
            Section {
                ChoiceRow(title: "When open", selection: $settings.expandedStyle, blurb: settings.expandedStyle.blurb) { $0.label }
                    .onChange(of: settings.expandedStyle) { preview.open = true }
                ChoiceRow(title: "When closed", selection: $settings.collapsedLook, blurb: settings.collapsedLook.blurb) { $0.label }
                    .onChange(of: settings.collapsedLook) { preview.open = false }
                ChoiceRow(title: "Size", selection: $settings.islandSize, blurb: nil) { $0.label }
                    .onChange(of: settings.islandSize) { preview.open = true }
            } header: { SearchAnchor("Shape and size") }
            Section {
                DisclosureGroup("Accent colour, font and motion", isExpanded: $more) {
                    LabeledContent("Accent") {
                        HStack {
                            Picker("", selection: Binding(get: { settings.accentHex.isEmpty ? "theme" : "custom" },
                                                          set: { settings.accentHex = $0 == "theme" ? "" : (settings.accentHex.isEmpty ? "FF375F" : settings.accentHex) })) {
                                Text("Theme's").tag("theme")
                                Text("Custom").tag("custom")
                            }
                            .labelsHidden().pickerStyle(.segmented).frame(width: 160)
                            if !settings.accentHex.isEmpty {
                                ColorPicker("", selection: Binding(get: { RGBA(hex: settings.accentHex).color },
                                                                   set: { settings.accentHex = Self.hex(RGBA($0)) }), supportsOpacity: false)
                                    .labelsHidden()
                            }
                        }
                    }
                    ChoiceRow(title: "Font", selection: $settings.fontStyle, blurb: nil) { $0.label }
                    ChoiceRow(title: "Motion", selection: $settings.motion, blurb: nil) { $0.label }
                }
            }
        }
    }

    static func hex(_ c: RGBA) -> String {
        String(format: "%02X%02X%02X", Int(c.r * 255), Int(c.g * 255), Int(c.b * 255))
    }
}

/// Edits a custom theme in place; changes show in the preview and on the island immediately.
struct ThemeEditor: View {
    @ObservedObject var settings: Settings
    let theme: Theme

    private func binding(_ path: WritableKeyPath<Theme, RGBA>) -> Binding<Color> {
        Binding(get: { theme[keyPath: path].color }, set: { var t = theme; t[keyPath: path] = RGBA($0); settings.update(t) })
    }

    var body: some View {
        Section("Edit “\(theme.name)”") {
            TextField("Name", text: Binding(get: { theme.name }, set: { var t = theme; t.name = $0; settings.update(t) }))
            if theme.scene == nil {
                ColorPicker("Background", selection: binding(\.background), supportsOpacity: true)
                if !theme.glass { ColorPicker("Text", selection: binding(\.text), supportsOpacity: false) }
                Toggle("Liquid Glass", isOn: Binding(get: { theme.glass }, set: { var t = theme; t.glass = $0; settings.update(t) }))
            }
            ColorPicker("Accent", selection: binding(\.accent), supportsOpacity: false)
            Button("Delete Theme", role: .destructive) { settings.delete(theme) }
        }
    }
}

struct ThemeCard: View {
    let theme: Theme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    if theme.glass {
                        // A little colour with the material, so the card reads as glass rather than plain black.
                        // It sits on the material: macOS materials can blend with what's behind the window, not this view.
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .opacity(0.35)
                    }
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.background.color)
                    if let image = theme.sceneImage {
                        // The picture, right-anchored like on the island, with the same shading on the left.
                        GeometryReader { g in
                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                                .frame(width: g.size.width, height: g.size.height, alignment: .trailing).clipped()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        LinearGradient(colors: [.black.opacity(0.68), .black.opacity(0.62), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    HStack(spacing: 6) {
                        Text("Aa").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.scene != nil || theme.glass ? .white : theme.text.color)
                        Circle().fill(theme.accent.color).frame(width: 12, height: 12)
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, alignment: theme.scene == nil ? .center : .leading)
                }
                .frame(height: 58)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 2.5 : 1))
                Text(theme.name).font(.caption).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A static mock of the island in the chosen look.
struct ThemePreview: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject private var settings = Settings.shared

    @ViewBuilder private var previewPillTheme: some View {
        ZStack { if style.theme.glass { Rectangle().fill(.ultraThinMaterial) }; style.theme.background.color }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .top) {
                if style.theme.glass { Rectangle().fill(.ultraThinMaterial) }
                if style.theme.scene != nil { SceneBackground(theme: style.theme) } else { style.theme.background.color }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(["house.fill", "timer", "tray.full.fill", "doc.on.clipboard.fill"], id: \.self) { s in
                            Image(systemName: s).font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(s == "house.fill" ? style.accent : style.tertiary)
                                .frame(width: 24, height: 18)
                                .background(Capsule().fill(style.accent.opacity(s == "house.fill" ? 0.22 : 0)))
                        }
                        Spacer()
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("9:41").font(.system(size: 30, weight: .semibold)).foregroundStyle(style.text)
                        Text("Tuesday 15 December").font(.system(size: 12, weight: .medium)).foregroundStyle(style.secondary)
                    }
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5).fill(Color.blue).frame(width: 3, height: 16)
                        Text("Standup").font(.system(size: 12, weight: .semibold)).foregroundStyle(style.text)
                        Text("in 5m").font(.system(size: 11)).foregroundStyle(style.secondary)
                        Spacer()
                        Text("Join").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                            .padding(.horizontal, 10).frame(height: 20).background(Capsule().fill(Color.green))
                    }
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 9).fill(style.surface))
                    HStack(spacing: 8) {
                        ProgressRing(progress: 0.35, color: style.accent, lineWidth: 2).frame(width: 13, height: 13)
                        Text("Timer").font(.system(size: 12, weight: .medium)).foregroundStyle(style.text)
                        Spacer()
                        Text("16:12").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.accentText)
                    }
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 9).fill(style.surface))
                }
                .padding(.horizontal, 18).padding(.top, 10)
            }
            .frame(width: 380 * settings.islandSize.widthScale, height: 168)
            .clipShape(NotchShape(topRadius: 12, bottomRadius: 26))
            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)

            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Spinner(color: style.accent).frame(width: 11, height: 11)
                    Text("swift build").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(settings.collapsedLook == .theme ? style.text : .white)
                }
                Spacer()
                Text("0:42").font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(settings.collapsedLook == .theme ? style.accentText : .white)
            }
            .padding(.horizontal, 12).frame(width: 300, height: 28)
            .background(settings.collapsedLook == .theme ? AnyView(previewPillTheme) : AnyView(Color.black))
            .overlay(alignment: .center) {
                // The camera notch stays black in the middle whatever the look.
                if settings.collapsedLook == .theme { Color.black.frame(width: 110) }
            }
            .clipShape(NotchShape(topRadius: 5, bottomRadius: 12))
            .overlay {
                if settings.collapsedLook == .accent {
                    NotchShape(topRadius: 5, bottomRadius: 12).stroke(style.accent.opacity(0.85), lineWidth: 1.5)
                        .shadow(color: style.accent.opacity(0.6), radius: 5)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [Color(white: 0.32), Color(white: 0.14)], startPoint: .top, endPoint: .bottom)))
    }
}

// MARK: - Home

/// Control Centre-style: what's on the Home tab and in which order, what you can add, and each row's options.
struct HomePane: View {
    @ObservedObject var settings: Settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmReset = false
    @State private var rowFrames: [HomeModule: CGRect] = [:]
    @State private var dropBounds = CGRect.null
    @State private var drag: HomeRowDrag?
    @State private var ignoreDragUntilEnd = false
    @State private var escapeMonitor: Any?
    @GestureState private var dragRecognized = false

    private enum ReorderSpace { case rows, viewport }
    private var reorderAnimation: Animation? { reduceMotion ? nil : Motion.curve(0.18) }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                showingSection(proxy)
                addSection
                MusicAndClockSection(settings: settings)
                quickActionsSection
                if settings.homeShowWeather {
                    WeatherSettings(settings: settings)
                }
                if settings.homeShowWorldClock {
                    Section {
                        ForEach(WorldClock.cities, id: \.zone) { city in
                            Toggle(city.name, isOn: Binding(get: { settings.worldClocks.contains(city.zone) }, set: { on in
                                if on { if !settings.worldClocks.contains(city.zone) { settings.worldClocks.append(city.zone) } }
                                else { settings.worldClocks.removeAll { $0 == city.zone } }
                            }))
                            .id(city.zone)
                        }
                    } header: { SearchAnchor("World clock cities (up to four show)") }
                }
                Section {
                    Button("Reset to the default layout") { confirmReset = true }
                }
            }
            .coordinateSpace(name: ReorderSpace.viewport)
        }
        .onChange(of: dragRecognized) { _, recognized in
            if !recognized {
                finishDrag()
                ignoreDragUntilEnd = false
            }
        }
        .onChange(of: settings.visibleHomeOrder) { _, shown in
            if let drag, drag.order != shown { cancelDrag() }
        }
        .onDisappear { finishDrag() }
        .confirmationDialog("Reset the Home layout?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { resetLayout() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Puts rows and quick actions back in their original order.")
        }
    }

    private func showingSection(_ proxy: ScrollViewProxy) -> some View {
        let shown = settings.visibleHomeOrder
        return Section {
            if shown.isEmpty {
                Text("Nothing on Home yet. Add rows below.").foregroundStyle(.secondary)
            } else {
                // One Form item so the dragged row can draw above all its siblings.
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element) { index, module in
                        showingRow(module, at: index, count: shown.count, proxy: proxy)
                    }
                }
                .coordinateSpace(name: ReorderSpace.rows)
                .onGeometryChange(for: CGRect.self) { geometry in
                    let bounds = CGRect(origin: .zero, size: geometry.size)
                    return bounds.intersection(geometry.bounds(of: .named(ReorderSpace.viewport)) ?? bounds)
                } action: { dropBounds = $0 }
            }
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                SearchAnchor("On Home, top to bottom")
                Text("Drag rows to reorder. Rows only show when there's something in them, like a meeting or a plugged-in drive.")
                    .font(.callout).fontWeight(.regular).foregroundStyle(.secondary).textCase(nil)
            }
        } footer: {
            Text("Claude Code permission requests always appear at the top while they wait.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func showingRow(_ module: HomeModule, at index: Int, count: Int, proxy: ScrollViewProxy) -> some View {
        let canMoveUp = index > 0
        let canMoveDown = index < count - 1
        let lifted = drag?.module == module
        let offset = drag?.offset(for: index) ?? 0
        return HStack(spacing: 10) {
            ModuleLabel(module: module, on: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
                .highPriorityGesture(reorderGesture(for: module))
                .accessibilityElement(children: .combine)
                .accessibilityActions {
                    if canMoveUp { Button("Move up") { settings.move(module, by: -1) } }
                    if canMoveDown { Button("Move down") { settings.move(module, by: 1) } }
                }
            if let target = Self.optionsAnchor(module) {
                Button { withAnimation { proxy.scrollTo(target, anchor: .top) } } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 18, height: 18)
                }
                .buttonStyle(.borderless)
                .help("Options")
            }
            reorder(up: canMoveUp, down: canMoveDown,
                    moveUp: { settings.move(module, by: -1) }, moveDown: { settings.move(module, by: 1) })
            Toggle(module.label, isOn: Binding(get: { settings.isOnHome(module) }, set: { on in
                withAnimation { settings.setOnHome(module, on) }
            }))
            .labelsHidden().toggleStyle(.switch)
        }
        .overlay(alignment: .bottom) {
            if canMoveDown && !lifted { Divider().allowsHitTesting(false) }
        }
        .background {
            if lifted {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .padding(.horizontal, -5)
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            }
        }
        .scaleEffect(lifted && !reduceMotion ? 1.015 : 1)
        .offset(y: offset)
        .animation(lifted ? nil : reorderAnimation, value: offset)
        .background {
            // Measure the layout slot, not the translated row.
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ReorderSpace.rows)) } action: {
                rowFrames[module] = $0
            }
            .allowsHitTesting(false)
        }
        .zIndex(lifted ? 1 : 0)
    }

    private func reorderGesture(for module: HomeModule) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(ReorderSpace.rows))
            .updating($dragRecognized) { _, recognized, _ in recognized = true }
            .onChanged { value in
                guard !ignoreDragUntilEnd else { return }
                if drag == nil {
                    let order = settings.visibleHomeOrder
                    let frames = order.compactMap { rowFrames[$0] }
                    guard order.count > 1, frames.count == order.count,
                          let sourceIndex = order.firstIndex(of: module) else { return }
                    drag = HomeRowDrag(order: order, frames: frames, sourceIndex: sourceIndex)
                    escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                        guard event.keyCode == 53 else { return event } // Escape, regardless of which control has focus.
                        cancelDrag()
                        return nil
                    }
                }
                if drag?.module == module { drag?.translation = value.translation.height }
            }
            .onEnded { value in
                ignoreDragUntilEnd = false
                guard var drag, drag.module == module else { return }
                drag.translation = value.translation.height
                let commit = dropBounds.contains(value.location) && drag.order == settings.visibleHomeOrder
                finishDrag(toInsertionIndex: commit ? drag.insertionIndex : nil)
            }
    }

    private func cancelDrag() {
        ignoreDragUntilEnd = true
        finishDrag()
    }

    private func finishDrag(toInsertionIndex insertionIndex: Int? = nil) {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
        guard let drag else { return }
        withAnimation(reorderAnimation) {
            self.drag = nil
            if let insertionIndex { settings.move(drag.module, toInsertionIndex: insertionIndex) }
        }
    }

    /// The rows that are off. Turning one on puts it last on Home.
    @ViewBuilder private var addSection: some View {
        let hidden = HomeModule.allCases.filter { !settings.isOnHome($0) }
        if !hidden.isEmpty {
            Section {
                ForEach(hidden) { module in
                    HStack(spacing: 10) {
                        ModuleLabel(module: module, on: false)
                        Spacer()
                        Toggle(module.label, isOn: Binding(get: { settings.isOnHome(module) }, set: { on in
                            if on { withAnimation { settings.addToHome(module) } }
                        }))
                        .labelsHidden().toggleStyle(.switch)
                    }
                }
            } header: { SearchAnchor("Add to Home") }
        }
    }

    private var quickActionsSection: some View {
        Section {
            ForEach(QuickActionItem.allCases) { item in
                let enabled = settings.quickActionItems.firstIndex(of: item)
                HStack(spacing: 10) {
                    Image(systemName: item.symbol).frame(width: 22).foregroundStyle(enabled != nil ? Color.accentColor : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.label)
                        if let note = item.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if let i = enabled {
                        reorder(up: i > 0, down: i < settings.quickActionItems.count - 1,
                                moveUp: { settings.moveQuickAction(item, by: -1) }, moveDown: { settings.moveQuickAction(item, by: 1) })
                    }
                    Toggle(item.label, isOn: Binding(get: { enabled != nil }, set: { settings.setQuickAction(item, $0) }))
                        .labelsHidden().toggleStyle(.switch)
                }
                .id(item)
            }
        } header: { SearchAnchor("Quick actions") }
        .disabled(!settings.quickActions)
    }

    /// Where a row's Options button scrolls to: the first row of its settings further down; nil if it has none.
    private static func optionsAnchor(_ module: HomeModule) -> AnyHashable? {
        switch module {
        case .media: MusicAndClockSection.anchor
        case .quickActions: QuickActionItem.allCases[0]
        case .weather: WeatherSettings.anchor
        case .worldClock: WorldClock.cities.first.map { AnyHashable($0.zone) }
        default: nil
        }
    }

    private func resetLayout() {
        settings.homeOrder = HomeModule.allCases
        for m in [HomeModule.agenda, .worldClock, .macBattery, .systemStats, .weather, .todo] { settings.setOnHome(m, false) }
        settings.quickActionItems = QuickActionItem.defaults
        settings.homeShowMedia = true
        settings.homeShowTasks = true
        settings.homeShowTimer = true
    }

    private func reorder(up: Bool, down: Bool, moveUp: @escaping () -> Void, moveDown: @escaping () -> Void) -> some View {
        HStack(spacing: 2) {
            Button(action: moveUp) { Image(systemName: "chevron.up").frame(width: 18, height: 18) }
                .disabled(!up).accessibilityLabel("Move up")
            Button(action: moveDown) { Image(systemName: "chevron.down").frame(width: 18, height: 18) }
                .disabled(!down).accessibilityLabel("Move down")
        }
        .buttonStyle(.borderless)
        .help("Move up or down")
    }
}

private struct HomeRowDrag {
    let order: [HomeModule]
    let frames: [CGRect]
    let sourceIndex: Int
    var translation: CGFloat = 0

    var module: HomeModule { order[sourceIndex] }
    var insertionIndex: Int { HomeOrder.insertionIndex(in: frames, moving: sourceIndex, by: translation) ?? sourceIndex }

    func offset(for index: Int) -> CGFloat {
        if index == sourceIndex { return translation }
        let height = frames[sourceIndex].height
        if index < sourceIndex, index >= insertionIndex { return height }
        if index > sourceIndex, index < insertionIndex { return -height }
        return 0
    }
}

/// A Home row's icon, name and one-line description.
struct ModuleLabel: View {
    let module: HomeModule
    let on: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: module.symbol).font(.system(size: 14)).frame(width: 22)
                .foregroundStyle(on ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(module.label)
                Text(module.blurb).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// The player, lyrics and clock: on Home, and on the closed island.
struct MusicAndClockSection: View {
    static let anchor = "musicAndClock"
    @ObservedObject var settings: Settings

    var body: some View {
        Section {
            Toggle("Show what's playing (Home and the closed island)", isOn: $settings.nowPlayingEnabled)
                .id(Self.anchor)
            Toggle("Synced lyrics", isOn: $settings.lyricsEnabled).disabled(!settings.nowPlayingEnabled)
            Toggle("Current lyric on the closed island", isOn: $settings.collapsedLyrics)
                .disabled(!settings.nowPlayingEnabled || !settings.lyricsEnabled)
            Toggle("Show seconds on the clock", isOn: $settings.clockSeconds)
        } header: {
            SearchAnchor("Music and clock")
        } footer: {
            Text("Lyrics look up the song and artist on lrclib.net.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Tabs

struct TabsPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Shelf: drop files on the notch", isOn: $settings.shelfEnabled)
                Toggle("Clipboard history", isOn: $settings.clipboardEnabled)
                Toggle("Notes", isOn: $settings.notesEnabled)
                Toggle("To-do list", isOn: $settings.todoEnabled)
                Toggle("Mirror: check your camera before a call", isOn: $settings.mirrorEnabled)
            } header: {
                SearchAnchor("Tabs")
            } footer: {
                Text("Each one adds a tab along the top of the open island.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Pop-ups

/// A pop-up switch with a button that shows an example on the notch. Switches line up on the right, as elsewhere.
struct PopupRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool
    let sample: IslandPreview.Sample

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let caption { Text(caption).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Button("Show") { IslandPreview.shared.show(sample) }
                .controlSize(.small)
                .help("Show an example on the notch")
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
    }
}

struct PopupsPane: View {
    @ObservedObject var settings: Settings
    @State private var trusted = AXIsProcessTrusted()

    var body: some View {
        Form {
            Section {
                Toggle("Mic and camera in use", isOn: $settings.privacyDots)
                Toggle("New screenshots, ready to drag", isOn: $settings.screenshotShelf)
                Toggle(isOn: $settings.driveEject) {
                    Text("USB drives, with Eject")
                    Text("Same switch as on Home.")
                }
                Toggle("Claude Code approvals", isOn: $settings.agentApprovals)
            } header: {
                SearchAnchor("Live activities")
            } footer: {
                Text("These stay while they last. Timers and running tasks always show.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                PopupRow(title: "Volume", isOn: $settings.showVolumeHUD, sample: .volume)
                PopupRow(title: "Brightness", isOn: $settings.showBrightnessHUD, sample: .brightness)
                PopupRow(title: "Keyboard backlight", isOn: $settings.showKeyboardLightHUD, sample: .keyboardLight)
                PopupRow(title: "Caps Lock", isOn: $settings.showCapsLockHUD, sample: .capsLock)
                Toggle("Replace Apple's volume, brightness and keyboard pop-ups", isOn: $settings.replaceSystemHUD)
                    .disabled(!settings.showVolumeHUD && !settings.showBrightnessHUD)
                if (settings.showCapsLockHUD || settings.replaceSystemHUD) && !trusted {
                    HStack {
                        Label("Needs Accessibility access to replace Apple's pop-ups and show Caps Lock.", systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(.orange)
                        Spacer()
                        Button("Allow…") { AccessibilityAccess.request() }
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pop-ups appear on the closed island for a moment when something changes. Press Show to try one.")
                        .font(.callout).fontWeight(.regular).foregroundStyle(.secondary).textCase(nil)
                        .fixedSize(horizontal: false, vertical: true)
                    SearchAnchor("Keys")
                }
            }
            Section {
                PopupRow(title: "AirPods connected", isOn: $settings.showAirPodsHUD, sample: .airPods)
                PopupRow(title: "Charger plugged in or out", isOn: $settings.chargerHUD, sample: .charger)
                HStack {
                    Text("Tell me when charged to")
                    Spacer()
                    Button("Show") { IslandPreview.shared.show(.charged) }
                        .controlSize(.small)
                        .help("Show an example on the notch")
                    Picker("Tell me when charged to", selection: $settings.fullChargeLevel) {
                        Text("Off").tag(0)
                        ForEach([80, 85, 90, 95, 100], id: \.self) { Text("\($0)%").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
            } header: { SearchAnchor("Devices") }
            Section {
                PopupRow(title: "Something copied", caption: settings.clipboardEnabled ? nil : "Turn on Clipboard history in Tabs first.",
                         isOn: $settings.clipboardHUD, sample: .copied)
                    .disabled(!settings.clipboardEnabled)
                PopupRow(title: "Download finished", isOn: $settings.downloadsHUD, sample: .download)
                PopupRow(title: "Network and VPN changes", isOn: $settings.networkHUD, sample: .network)
                PopupRow(title: "Focus on or off", isOn: $settings.showFocusHUD, sample: .focus)
            } header: { SearchAnchor("Everything else") }
        }
        .trackingAccessibility($trusted)
    }
}

// MARK: - Advanced

struct AdvancedPane: View {
    @ObservedObject var settings: Settings
    @State private var confirmSwitches = false
    @State private var confirmLook = false
    /// Resolved, so a copy opened through the Isola.app link left by the rename shows the Dokutsu.app path.
    private var cliPath: String { Bundle.main.bundleURL.resolvingSymlinksInPath().path + "/Contents/MacOS/notchctl" }

    private var cliInstall: String {
        let path = cliPath.replacingOccurrences(of: "'", with: "'\\''")
        return "mkdir -p ~/.local/bin && ln -s '\(path)' ~/.local/bin/notchctl"
    }

    /// One adapter command for every event; PermissionRequest gets room for the 60 s wait.
    private var claudeHooks: String {
        let cmd = "\"\(cliPath)\" claude"
        func entry(_ timeout: Int? = nil) -> String {
            let t = timeout.map { ", \"timeout\": \($0)" } ?? ""
            return "[{ \"hooks\": [{ \"type\": \"command\", \"command\": \(String(reflecting: cmd))\(t) }] }]"
        }
        return """
        {
          "hooks": {
            "UserPromptSubmit": \(entry()),
            "Stop": \(entry()),
            "Notification": \(entry()),
            "PermissionRequest": \(entry(75))
          }
        }
        """
    }

    var body: some View {
        Form {
            UpdatesSection(updater: .shared)
            Section {
                Toggle("Show Ko-fi link in Settings", isOn: $settings.showSupportLink)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Dōkutsu is free. If it helps you, you can buy me a coffee.")
                        .font(.caption).foregroundStyle(.secondary)
                    KoFiLink { Text("Ko-fi").underline() }
                }
            } header: { SearchAnchor("Support") }
            Section {
                Text("Lets scripts, CI and coding agents post to the notch: `notchctl run -- make`, `notchctl notify \"Deployed\"`.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Text(cliInstall).font(.system(.caption, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    CopyButton(title: "Copy", text: cliInstall)
                }
            } header: { SearchAnchor("notchctl") }
            Section {
                Text("Shows Claude working in the notch, says when it needs you, and lets you Allow or Deny its permission requests from the notch. Unanswered requests go back to the terminal after 60 seconds.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Text("Paste into ~/.claude/settings.json (merge with any hooks you already have).").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    CopyButton(title: "Copy hooks", text: claudeHooks)
                }
            } header: { SearchAnchor("Claude Code") }
            Section {
                Button("Back to the \(Preset.normal.label) preset") { confirmSwitches = true }
                Button("Back to the Midnight theme and default look") { confirmLook = true }
            } header: { SearchAnchor("Reset") }
        }
        .confirmationDialog("Reset tabs, pop-ups and activities?", isPresented: $confirmSwitches) {
            Button("Reset", role: .destructive) { settings.apply(.normal) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They go back to \(Preset.normal.label). Your look and Home order stay.")
        }
        .confirmationDialog("Reset the look?", isPresented: $confirmLook) {
            Button("Reset", role: .destructive) { resetLook() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Back to Midnight, system font, regular size and smooth motion. Your own themes are kept.")
        }
    }

    private func resetLook() {
        settings.themeID = Theme.midnight.id
        settings.accentHex = ""
        settings.fontStyle = .system
        settings.islandSize = .regular
        settings.motion = .smooth
        settings.hoverDelay = 0.12
    }
}

/// A labelled segmented choice with an optional line explaining the selected option.
struct ChoiceRow<Value: Hashable & CaseIterable & Identifiable>: View where Value.AllCases: RandomAccessCollection {
    let title: String
    @Binding var selection: Value
    let blurb: String?
    let label: (Value) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(title, selection: $selection) {
                ForEach(Value.allCases) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            if let blurb { Text(blurb).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// Click, then press the keys you want. Esc cancels; the × turns the shortcut off.
struct ShortcutRecorder: View {
    @Binding var combo: KeyCombo?
    @State private var recording = false
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        HStack(spacing: 6) {
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? "Type a shortcut…" : (combo?.display ?? "Off"))
                    .monospaced(!recording && combo != nil)
                    .frame(minWidth: 110)
            }
            .help(recording ? "Press keys with ⌘, ⌥ or ⌃. Esc cancels." : "Click to record a new shortcut")
            if combo != nil && !recording {
                Button { combo = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.borderless).help("Turn the shortcut off")
            } else if combo == nil && !recording {
                Button("Use ⌃⌥N") { combo = .default }.buttonStyle(.link)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        problem = nil
        recording = true
        HotKey.shared.register(nil) // so the old shortcut doesn't fire while you type the new one
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stop(); return nil } // Esc
            guard let new = KeyCombo(event: e) else {
                problem = "Add ⌘, ⌥ or ⌃"
                return nil
            }
            stop(register: false)
            combo = new
            if !HotKey.shared.register(new) { problem = "Another app uses that" }
            return nil
        }
    }

    private func stop(register: Bool = true) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording && register { HotKey.shared.register(combo) }
        recording = false
    }
}

/// Where the weather is for (search Open-Meteo's places, or follow the Mac's time zone) and which unit.
struct WeatherSettings: View {
    static let anchor = "weather"
    @ObservedObject var settings: Settings
    @State private var query = ""
    @State private var results: [WeatherPlace] = []
    @State private var searchWork: DispatchWorkItem?

    var body: some View {
        Section {
            LabeledContent("Place") {
                HStack {
                    Text(settings.weatherPlace.map { "\($0.name), \($0.detail)" } ?? "Your time zone's city")
                        .foregroundStyle(.secondary).lineLimit(1)
                    if settings.weatherPlace != nil {
                        Button("Use time zone") { settings.weatherPlace = nil; WeatherMonitor.shared.invalidate() }
                            .buttonStyle(.link)
                    }
                }
            }
            .id(Self.anchor)
            TextField("Search for a city", text: $query)
                .onChange(of: query) { search() }
            ForEach(results, id: \.self) { place in
                Button {
                    settings.weatherPlace = place
                    WeatherMonitor.shared.invalidate()
                    WeatherMonitor.shared.refreshIfStale()
                    query = ""
                    results = []
                } label: {
                    HStack {
                        Text(place.name)
                        Text(place.detail).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Picker("Temperature", selection: $settings.temperatureUnit) {
                Text("Automatic").tag(TemperatureUnit.auto)
                Text("°C").tag(TemperatureUnit.celsius)
                Text("°F").tag(TemperatureUnit.fahrenheit)
            }
            .pickerStyle(.segmented)
        } header: {
            SearchAnchor("Weather")
        } footer: {
            Text("From Open-Meteo. Only the city's position is sent; no location permission is needed.").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Waits for a pause in typing before searching.
    private func search() {
        searchWork?.cancel()
        let q = query
        let work = DispatchWorkItem { WeatherMonitor.search(q) { if query == q { results = $0 } } }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }
}


/// Liquid Glass can only be see-through when macOS allows transparency. With Reduce Transparency on, every
/// material is drawn solid (Dōkutsu included), so say so instead of leaving the glass theme looking broken.
struct GlassTransparencyNote: View {
    @State private var reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency

    var body: some View {
        Group {
            if reduced {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "circle.lefthalf.filled").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Liquid Glass is showing as solid").font(.callout.weight(.medium))
                            Text("Reduce Transparency is on in your Mac's Accessibility settings, so macOS draws every glass surface solid. Turn it off to see through the island.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button("Open Display Settings…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Display")!)
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        // Pick up the change when you come back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        }
    }
}
