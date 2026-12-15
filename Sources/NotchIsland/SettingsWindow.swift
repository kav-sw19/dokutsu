import AppKit
import SwiftUI

/// The settings window, opened from the menu bar item.
final class SettingsWindowController {
    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?
    private var lastReopen = Date.distantPast

    func show(pane: SettingsPane? = nil) {
        if let pane { SettingsNavigation.shared.pane = pane }
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(settings: .shared))
            let w = NSWindow(contentViewController: host)
            w.title = "NotchIsland"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 780, height: 600))
            w.center()
            window = w
            // Back to a menu bar-only app once Settings closes.
            closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                NSApp.setActivationPolicy(.accessory)
            }
        }
        // The split view sets the title as panes change; set it for the first one too.
        window?.title = (SettingsNavigation.shared.pane ?? .general).label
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
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, home, island, popups, advanced
    var id: String { rawValue }
    var label: String { self == .popups ? "Pop-ups" : rawValue.capitalized }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        case .home: "house"
        case .island: "capsule.tophalf.filled"
        case .popups: "bell.badge"
        case .advanced: "wrench.and.screwdriver"
        }
    }
}

/// Which pane is showing; shared so the window can be opened on a given pane.
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var pane: SettingsPane? = .general
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject private var nav = SettingsNavigation.shared
    private var pane: SettingsPane? { nav.pane }

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $nav.pane) { p in
                Label(p.label, systemImage: p.symbol).tag(p)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            Group {
                switch pane ?? .general {
                case .general: GeneralPane(settings: settings)
                case .appearance: AppearancePane(settings: settings)
                case .home: HomePane(settings: settings)
                case .island: IslandPane(settings: settings)
                case .popups: PopupsPane(settings: settings)
                case .advanced: AdvancedPane(settings: settings)
                }
            }
            .formStyle(.grouped)
            .navigationTitle((pane ?? .general).label)
        }
        .frame(width: 780, height: 600)
    }
}

// MARK: - General

struct GeneralPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    ForEach([Preset.minimal, .normal, .advanced]) { p in
                        PresetCard(preset: p, selected: settings.preset == p) { settings.apply(p) }
                    }
                }
                .padding(.vertical, 4)
                if settings.preset == .custom {
                    Label("Custom: you've changed switches since picking a preset. Pick one above to reset them.", systemImage: Preset.custom.symbol)
                        .font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                Text("How much should the island do?")
            }
            Section("Behaviour") {
                Toggle("Open on hover", isOn: $settings.expandOnHover)
                LabeledContent("Hover delay") {
                    HStack {
                        Slider(value: $settings.hoverDelay, in: 0.05...0.6, step: 0.05).frame(width: 180)
                        Text("\(Int(settings.hoverDelay * 1000)) ms").monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                    }
                }
                .disabled(!settings.expandOnHover)
                Toggle("Quiet while an app is full screen", isOn: $settings.quietInFullScreen)
                Toggle("Trackpad haptics on island buttons", isOn: $settings.haptics)
                Toggle("Show seconds on the clock", isOn: $settings.clockSeconds)
                Toggle("Launch at login", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
            }
            Section("Screen") {
                Toggle("Round the bottom screen corners", isOn: $settings.roundedCorners)
                Toggle("Hide the island from screenshots and screen sharing", isOn: $settings.hideFromCapture)
            }
            UpdatesSection(updater: .shared)
        }
    }
}

struct UpdatesSection: View {
    @ObservedObject var updater: Updater

    var body: some View {
        Section("Updates") {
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

// MARK: - Appearance

struct AppearancePane: View {
    @ObservedObject var settings: Settings
    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    var body: some View {
        Form {
            Section {
                ThemePreview().environment(\.islandStyle, settings.style).fontDesign(settings.style.fontDesign)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            Section("Theme") {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(settings.allThemes) { theme in
                        ThemeCard(theme: theme, selected: settings.themeID == theme.id) { settings.themeID = theme.id }
                            .contextMenu {
                                Button("Duplicate") { settings.duplicate(theme) }
                                if !theme.builtIn { Button("Delete", role: .destructive) { settings.delete(theme) } }
                            }
                    }
                    Button { settings.duplicate(settings.theme) } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(.secondary)
                                .overlay(Image(systemName: "plus").font(.title3).foregroundStyle(.secondary))
                                .frame(height: 58)
                            Text("New from current").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)
            }
            if !settings.theme.builtIn {
                ThemeEditor(settings: settings, theme: settings.theme)
            }
            Section("Details") {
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
                Picker("Font", selection: $settings.fontStyle) {
                    ForEach(FontStyle.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Size", selection: $settings.islandSize) {
                    ForEach(IslandSize.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Motion", selection: $settings.motion) {
                    ForEach(MotionFeel.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Open island", selection: $settings.expandedStyle) {
                        ForEach(ExpandedStyle.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(settings.expandedStyle.blurb).font(.caption).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Collapsed island", selection: $settings.collapsedLook) {
                        ForEach(CollapsedLook.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(settings.collapsedLook.blurb).font(.caption).foregroundStyle(.secondary)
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
            ColorPicker("Background", selection: binding(\.background), supportsOpacity: true)
            ColorPicker("Text", selection: binding(\.text), supportsOpacity: false)
            ColorPicker("Accent", selection: binding(\.accent), supportsOpacity: false)
            Toggle("Liquid Glass", isOn: Binding(get: { theme.glass }, set: { var t = theme; t.glass = $0; settings.update(t) }))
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
                    if theme.glass { RoundedRectangle(cornerRadius: 10).fill(.ultraThinMaterial) }
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.background.color)
                    HStack(spacing: 6) {
                        Text("Aa").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.text.color)
                        Circle().fill(theme.accent.color).frame(width: 12, height: 12)
                    }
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
                style.theme.background.color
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
                        Text("16:12").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(style.accent)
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
                Text("0:42").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(style.accent)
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

/// Control Centre-style: choose what's on the Home tab and in which order, and which quick actions show.
struct HomePane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                ForEach(Array(settings.homeOrder.enumerated()), id: \.element) { index, module in
                    HStack(spacing: 10) {
                        Image(systemName: module.symbol).font(.system(size: 14)).frame(width: 22)
                            .foregroundStyle(settings.isOnHome(module) ? Color.accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(module.label)
                            Text(module.blurb).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        reorder(up: index > 0, down: index < settings.homeOrder.count - 1,
                                moveUp: { settings.move(module, by: -1) }, moveDown: { settings.move(module, by: 1) })
                        Toggle("", isOn: Binding(get: { settings.isOnHome(module) }, set: { settings.setOnHome(module, $0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                    .opacity(settings.isOnHome(module) ? 1 : 0.6)
                }
            } header: {
                Text("On the Home tab, top to bottom")
            } footer: {
                Text("Claude Code permission requests always appear at the top while they wait. Rows with nothing to show (no meeting, no drive) stay hidden.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if settings.homeShowWorldClock {
                Section("World clock cities (up to four show)") {
                    ForEach(WorldClock.cities, id: \.zone) { city in
                        Toggle(city.name, isOn: Binding(get: { settings.worldClocks.contains(city.zone) }, set: { on in
                            if on { if !settings.worldClocks.contains(city.zone) { settings.worldClocks.append(city.zone) } }
                            else { settings.worldClocks.removeAll { $0 == city.zone } }
                        }))
                    }
                }
            }

            Section("Quick actions") {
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
                        Toggle("", isOn: Binding(get: { enabled != nil }, set: { settings.setQuickAction(item, $0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                }
            }
            .disabled(!settings.quickActions)

            Section {
                Button("Reset to the default layout") {
                    settings.homeOrder = HomeModule.allCases
                    for m in [HomeModule.agenda, .worldClock, .macBattery, .systemStats] { settings.setOnHome(m, false) }
                    settings.quickActionItems = QuickActionItem.defaults
                    settings.homeShowMedia = true
                    settings.homeShowTasks = true
                    settings.homeShowTimer = true
                }
            }
        }
    }

    private func reorder(up: Bool, down: Bool, moveUp: @escaping () -> Void, moveDown: @escaping () -> Void) -> some View {
        HStack(spacing: 2) {
            Button(action: moveUp) { Image(systemName: "chevron.up").frame(width: 18, height: 18) }.disabled(!up)
            Button(action: moveDown) { Image(systemName: "chevron.down").frame(width: 18, height: 18) }.disabled(!down)
        }
        .buttonStyle(.borderless)
        .help("Move up or down")
    }
}

// MARK: - Island

struct IslandPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Music") {
                Toggle("Now Playing", isOn: $settings.nowPlayingEnabled)
                Toggle("Synced lyrics", isOn: $settings.lyricsEnabled).disabled(!settings.nowPlayingEnabled)
                Toggle("Show the current lyric in the collapsed island", isOn: $settings.collapsedLyrics)
                    .disabled(!settings.nowPlayingEnabled || !settings.lyricsEnabled)
                Toggle("Scroll for volume, swipe the player to skip", isOn: $settings.scrollGestures)
            }
            Section("Home tab") {
                Button("Arrange the Home tab…") { SettingsNavigation.shared.pane = .home }
            }
            Section("Tabs") {
                Toggle("Shelf: drop files on the notch", isOn: $settings.shelfEnabled)
                Toggle("Clipboard history", isOn: $settings.clipboardEnabled)
                Toggle("Notes", isOn: $settings.notesEnabled)
                Toggle("Shortcuts", isOn: $settings.shortcutsEnabled)
            }
            Section("Live activities") {
                Toggle("Mic and camera dots", isOn: $settings.privacyDots)
                Toggle("New screenshots, ready to drag", isOn: $settings.screenshotShelf)
                Toggle("USB drives, with Eject", isOn: $settings.driveEject)
                Toggle("Claude Code approvals", isOn: $settings.agentApprovals)
            }
        }
    }
}

// MARK: - Pop-ups

struct PopupsPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section("Keys") {
                Toggle("Volume", isOn: $settings.showVolumeHUD)
                Toggle("Brightness", isOn: $settings.showBrightnessHUD)
                Toggle("Hide Apple's volume and brightness pop-ups", isOn: $settings.replaceSystemHUD)
                    .disabled(!settings.showVolumeHUD && !settings.showBrightnessHUD)
                Toggle("Caps Lock", isOn: $settings.showCapsLockHUD)
                if (settings.showCapsLockHUD || settings.replaceSystemHUD) && !AXIsProcessTrusted() {
                    HStack {
                        Label("These need Accessibility access.", systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                        Spacer()
                        Button("Allow…") {
                            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
                        }
                    }
                }
            }
            Section("Devices") {
                Toggle("AirPods connected", isOn: $settings.showAirPodsHUD)
                Toggle("Charger plugged in or out", isOn: $settings.chargerHUD)
                Picker("Say when charged to", selection: $settings.fullChargeLevel) {
                    Text("Off").tag(0)
                    ForEach([80, 85, 90, 95, 100], id: \.self) { Text("\($0)%").tag($0) }
                }
            }
            Section("Everything else") {
                Toggle("Something copied", isOn: $settings.clipboardHUD).disabled(!settings.clipboardEnabled)
                Toggle("Download finished", isOn: $settings.downloadsHUD)
                Toggle("Network and VPN changes", isOn: $settings.networkHUD)
                Toggle("Focus on or off", isOn: $settings.showFocusHUD)
            }
        }
    }
}

// MARK: - Advanced

struct AdvancedPane: View {
    @ObservedObject var settings: Settings
    @State private var copied = false
    @State private var copiedHooks = false
    private var cliPath: String { Bundle.main.bundlePath + "/Contents/MacOS/notchctl" }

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
            Section("notchctl") {
                Text("Lets scripts, CI and coding agents post to the notch: `notchctl run -- make`, `notchctl notify \"Deployed\"`.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Text(cliInstall).font(.system(.caption, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(copied ? "Copied" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(cliInstall, forType: .string)
                        copied = true
                    }
                }
            }
            Section("Claude Code") {
                Text("Shows Claude working in the notch, says when it needs you, and lets you Allow or Deny its permission requests from the notch. Unanswered requests go back to the terminal after 60 seconds.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Text("Paste into ~/.claude/settings.json (merge with any hooks you already have).").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(copiedHooks ? "Copied" : "Copy hooks") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(claudeHooks, forType: .string)
                        copiedHooks = true
                    }
                }
            }
            Section("Reset") {
                Button("Back to the Normal preset") { settings.apply(.normal) }
                Button("Back to the Midnight theme and default look") {
                    settings.themeID = Theme.midnight.id
                    settings.accentHex = ""
                    settings.fontStyle = .system
                    settings.islandSize = .regular
                    settings.motion = .smooth
                    settings.hoverDelay = 0.12
                }
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                Link("github.com/kav-sw19/notch-island", destination: URL(string: "https://github.com/kav-sw19/notch-island")!)
            }
        }
    }
}
