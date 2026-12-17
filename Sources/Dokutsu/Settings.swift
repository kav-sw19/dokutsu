import AppKit
import Combine
import NotchCore
import ServiceManagement
import SwiftUI

/// How much the island does. Choosing one sets the feature switches; changing a switch afterwards makes it Custom.
enum Preset: String, CaseIterable, Identifiable {
    case minimal, normal, advanced, custom
    var id: String { rawValue }
    /// Shown in Settings; the raw values stay as they were so saved state and `preset:` keep working.
    var label: String {
        switch self {
        case .minimal: "Minimal"
        case .normal: "Everyday"
        case .advanced: "Everything"
        case .custom: "Custom"
        }
    }
    var blurb: String {
        switch self {
        case .minimal: "Music, plus volume, brightness, charger and AirPods pop-ups. Nothing else."
        case .normal: "Adds meetings, Shelf, clipboard, downloads, quick actions, lyrics and more pop-ups."
        case .advanced: "Everyday, plus Notes, screenshots on the Shelf and Claude Code approvals."
        case .custom: "Your own mix of switches."
        }
    }
    var symbol: String {
        switch self {
        case .minimal: "circle"
        case .normal: "circle.lefthalf.filled"
        case .advanced: "circle.fill"
        case .custom: "slider.horizontal.3"
        }
    }
}

/// User settings, stored in UserDefaults. Every feature can be switched off.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard
    private var applyingPreset = false
    private var loading = true

    // MARK: Behaviour
    @Published var expandOnHover: Bool { didSet { save("expandOnHover", expandOnHover) } }
    @Published var quietInFullScreen: Bool { didSet { save("quietInFullScreen", quietInFullScreen) } }
    @Published var roundedCorners: Bool { didSet { save("roundedCorners", roundedCorners) } }
    @Published var hideFromCapture: Bool { didSet { save("hideFromCapture", hideFromCapture) } }
    @Published var hoverDelay: Double { didSet { save("hoverDelay", hoverDelay) } }
    /// Battery level (80–100) at which to say "Charged, unplug now"; 0 is off.
    @Published var fullChargeLevel: Int { didSet { save("fullChargeLevel", fullChargeLevel) } }

    // MARK: Features (covered by presets)
    @Published var nowPlayingEnabled: Bool { didSet { feature("nowPlayingEnabled", nowPlayingEnabled) } }
    @Published var lyricsEnabled: Bool { didSet { feature("lyricsEnabled", lyricsEnabled) } }
    @Published var scrollGestures: Bool { didSet { feature("scrollGestures", scrollGestures) } }
    @Published var calendarEnabled: Bool { didSet { feature("calendarEnabled", calendarEnabled) } }
    @Published var shelfEnabled: Bool { didSet { feature("shelfEnabled", shelfEnabled) } }
    @Published var clipboardEnabled: Bool { didSet { feature("clipboardEnabled", clipboardEnabled) } }
    @Published var notesEnabled: Bool { didSet { feature("notesEnabled", notesEnabled) } }
    @Published var quickActions: Bool { didSet { feature("quickActions", quickActions) } }
    @Published var recentDownloads: Bool { didSet { feature("recentDownloads", recentDownloads) } }
    @Published var deviceBatteries: Bool { didSet { feature("deviceBatteries", deviceBatteries) } }
    @Published var screenshotShelf: Bool { didSet { feature("screenshotShelf", screenshotShelf) } }
    @Published var driveEject: Bool { didSet { feature("driveEject", driveEject) } }
    @Published var agentApprovals: Bool { didSet { feature("agentApprovals", agentApprovals) } }
    @Published var privacyDots: Bool { didSet { feature("privacyDots", privacyDots) } }
    @Published var clipboardHUD: Bool { didSet { feature("clipboardHUD", clipboardHUD) } }
    @Published var downloadsHUD: Bool { didSet { feature("downloadsHUD", downloadsHUD) } }
    @Published var chargerHUD: Bool { didSet { feature("chargerHUD", chargerHUD) } }
    @Published var networkHUD: Bool { didSet { feature("networkHUD", networkHUD) } }
    @Published var replaceSystemHUD: Bool { didSet { feature("replaceSystemHUD", replaceSystemHUD) } }
    @Published var showVolumeHUD: Bool { didSet { feature("showVolumeHUD", showVolumeHUD) } }
    @Published var showBrightnessHUD: Bool { didSet { feature("showBrightnessHUD", showBrightnessHUD) } }
    /// Keyboard backlight pop-up (Control Centre, or the backlight keys on MacBooks that have them).
    @Published var showKeyboardLightHUD: Bool { didSet { save("showKeyboardLightHUD", showKeyboardLightHUD) } }
    @Published var showCapsLockHUD: Bool { didSet { feature("showCapsLockHUD", showCapsLockHUD) } }
    @Published var showAirPodsHUD: Bool { didSet { feature("showAirPodsHUD", showAirPodsHUD) } }
    @Published var showFocusHUD: Bool { didSet { feature("showFocusHUD", showFocusHUD) } }

    @Published private(set) var preset: Preset

    // MARK: Home layout (not part of presets)
    @Published var homeShowMedia: Bool { didSet { save("homeShowMedia", homeShowMedia) } }
    @Published var homeShowTasks: Bool { didSet { save("homeShowTasks", homeShowTasks) } }
    @Published var homeShowTimer: Bool { didSet { save("homeShowTimer", homeShowTimer) } }
    @Published var homeShowAgenda: Bool { didSet { save("homeShowAgenda", homeShowAgenda) } }
    @Published var homeShowWorldClock: Bool { didSet { save("homeShowWorldClock", homeShowWorldClock) } }
    @Published var homeShowMacBattery: Bool { didSet { save("homeShowMacBattery", homeShowMacBattery) } }
    @Published var homeShowStats: Bool { didSet { save("homeShowStats", homeShowStats) } }
    /// Time zone identifiers for the world clock.
    @Published var worldClocks: [String] { didSet { save("worldClocks", worldClocks) } }
    // Behaviour extras, off by default.
    @Published var collapsedLyrics: Bool { didSet { save("collapsedLyrics", collapsedLyrics) } }
    @Published var clockSeconds: Bool { didSet { save("clockSeconds", clockSeconds) } }
    @Published var haptics: Bool { didSet { save("haptics", haptics) } }
    /// Opens and closes the island from anywhere; nil when turned off.
    @Published var openShortcut: KeyCombo? {
        didSet {
            defaults.set(openShortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: "openShortcut")
            HotKey.shared.register(openShortcut)
        }
    }
    /// The To-do tab, and its row on Home. Outside the presets, like the other later additions.
    @Published var todoEnabled: Bool { didSet { save("todoEnabled", todoEnabled) } }
    @Published var homeShowTodo: Bool { didSet { save("homeShowTodo", homeShowTodo) } }
    @Published var homeShowWeather: Bool { didSet { save("homeShowWeather", homeShowWeather) } }
    /// Where the weather is for; nil means the city in the Mac's time zone.
    @Published var weatherPlace: WeatherPlace? {
        didSet { defaults.set(weatherPlace.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: "weatherPlace") }
    }
    @Published var temperatureUnit: TemperatureUnit { didSet { save("temperatureUnit", temperatureUnit.rawValue) } }
    /// The Mirror tab (camera). Not part of the presets: it asks for the camera, so you choose it.
    @Published var mirrorEnabled: Bool { didSet { save("mirrorEnabled", mirrorEnabled) } }
    /// Keep Awake turns on every time Dōkutsu starts (like Caffeine's "activate at launch").
    @Published var keepAwakeOnLaunch: Bool { didSet { save("keepAwakeOnLaunch", keepAwakeOnLaunch) } }
    /// Settings holds the real island open so changes show on the notch as you make them.
    @Published var keepIslandOpenInSettings: Bool { didSet { save("keepIslandOpenInSettings", keepIslandOpenInSettings) } }
    @Published var homeOrder: [HomeModule] { didSet { save("homeOrder", homeOrder.map(\.rawValue)) } }
    @Published var quickActionItems: [QuickActionItem] { didSet { save("quickActionItems", quickActionItems.map(\.rawValue)) } }

    // MARK: Settings window
    @Published var showSupportLink: Bool { didSet { save("showSupportLink", showSupportLink) } }

    // MARK: Appearance
    @Published var themeID: String { didSet { save("themeID", themeID) } }
    @Published var customThemes: [Theme] { didSet { saveThemes() } }
    /// Hex accent that overrides the theme's; empty uses the theme's accent.
    @Published var accentHex: String { didSet { save("accentHex", accentHex) } }
    @Published var fontStyle: FontStyle { didSet { save("fontStyle", fontStyle.rawValue) } }
    @Published var islandSize: IslandSize { didSet { save("islandSize", islandSize.rawValue) } }
    @Published var motion: MotionFeel { didSet { save("motion", motion.rawValue) } }
    @Published var collapsedLook: CollapsedLook { didSet { save("collapsedLook", collapsedLook.rawValue) } }
    @Published var expandedStyle: ExpandedStyle { didSet { save("expandedStyle", expandedStyle.rawValue) } }

    /// The switches a preset sets, in display order.
    static let featureKeys: [ReferenceWritableKeyPath<Settings, Bool>] = [
        \.nowPlayingEnabled, \.lyricsEnabled, \.scrollGestures, \.calendarEnabled, \.shelfEnabled, \.clipboardEnabled,
        \.notesEnabled, \.quickActions, \.recentDownloads, \.deviceBatteries, \.screenshotShelf,
        \.driveEject, \.agentApprovals, \.privacyDots, \.clipboardHUD, \.downloadsHUD, \.chargerHUD, \.networkHUD,
        \.replaceSystemHUD, \.showVolumeHUD, \.showBrightnessHUD, \.showCapsLockHUD, \.showAirPodsHUD, \.showFocusHUD,
    ]

    /// Which switches are on in each preset (everything else is off).
    static func enabled(in preset: Preset) -> Set<ReferenceWritableKeyPath<Settings, Bool>> {
        let minimal: Set<ReferenceWritableKeyPath<Settings, Bool>> = [
            \.nowPlayingEnabled, \.replaceSystemHUD, \.showVolumeHUD, \.showBrightnessHUD, \.chargerHUD, \.showAirPodsHUD,
        ]
        let normal = minimal.union([
            \.scrollGestures, \.calendarEnabled, \.shelfEnabled, \.clipboardEnabled, \.quickActions, \.recentDownloads,
            \.deviceBatteries, \.driveEject, \.privacyDots, \.clipboardHUD, \.downloadsHUD, \.networkHUD, \.showCapsLockHUD,
            \.showFocusHUD, \.lyricsEnabled,
        ])
        switch preset {
        case .minimal: return minimal
        case .normal: return normal
        case .advanced, .custom: return Set(featureKeys)
        }
    }

    private init() {
        var registered: [String: Any] = [
            "expandOnHover": true, "quietInFullScreen": true, "roundedCorners": false, "hideFromCapture": false,
            "hoverDelay": 0.12, "fullChargeLevel": 0, "themeID": "midnight", "accentHex": "", "fontStyle": "system",
            "islandSize": "regular", "motion": "smooth", "collapsedLook": "black", "expandedStyle": "attached",
            "homeShowMedia": true, "homeShowTasks": true, "homeShowTimer": true,
            "homeShowAgenda": false, "homeShowWorldClock": false, "homeShowMacBattery": false, "homeShowStats": false,
            "worldClocks": ["America/New_York", "Asia/Tokyo"], "collapsedLyrics": false, "clockSeconds": false, "haptics": false, "keepIslandOpenInSettings": true,
            "showSupportLink": true,
        ]
        let normal = Self.enabled(in: .normal)
        for key in Self.featureKeys { registered[Self.name(key)] = normal.contains(key) }
        defaults.register(defaults: registered)

        expandOnHover = defaults.bool(forKey: "expandOnHover")
        quietInFullScreen = defaults.bool(forKey: "quietInFullScreen")
        roundedCorners = defaults.bool(forKey: "roundedCorners")
        hideFromCapture = defaults.bool(forKey: "hideFromCapture")
        hoverDelay = defaults.double(forKey: "hoverDelay")
        fullChargeLevel = defaults.integer(forKey: "fullChargeLevel")
        nowPlayingEnabled = defaults.bool(forKey: "nowPlayingEnabled")
        lyricsEnabled = defaults.bool(forKey: "lyricsEnabled")
        scrollGestures = defaults.bool(forKey: "scrollGestures")
        calendarEnabled = defaults.bool(forKey: "calendarEnabled")
        shelfEnabled = defaults.bool(forKey: "shelfEnabled")
        clipboardEnabled = defaults.bool(forKey: "clipboardEnabled")
        notesEnabled = defaults.bool(forKey: "notesEnabled")
        quickActions = defaults.bool(forKey: "quickActions")
        recentDownloads = defaults.bool(forKey: "recentDownloads")
        deviceBatteries = defaults.bool(forKey: "deviceBatteries")
        screenshotShelf = defaults.bool(forKey: "screenshotShelf")
        driveEject = defaults.bool(forKey: "driveEject")
        agentApprovals = defaults.bool(forKey: "agentApprovals")
        privacyDots = defaults.bool(forKey: "privacyDots")
        clipboardHUD = defaults.bool(forKey: "clipboardHUD")
        downloadsHUD = defaults.bool(forKey: "downloadsHUD")
        chargerHUD = defaults.bool(forKey: "chargerHUD")
        networkHUD = defaults.bool(forKey: "networkHUD")
        replaceSystemHUD = defaults.bool(forKey: "replaceSystemHUD")
        showVolumeHUD = defaults.bool(forKey: "showVolumeHUD")
        showBrightnessHUD = defaults.bool(forKey: "showBrightnessHUD")
        showKeyboardLightHUD = defaults.object(forKey: "showKeyboardLightHUD") as? Bool ?? true
        showCapsLockHUD = defaults.bool(forKey: "showCapsLockHUD")
        showAirPodsHUD = defaults.bool(forKey: "showAirPodsHUD")
        showFocusHUD = defaults.bool(forKey: "showFocusHUD")
        themeID = defaults.string(forKey: "themeID") ?? "midnight"
        customThemes = (defaults.data(forKey: "customThemes")).flatMap { try? JSONDecoder().decode([Theme].self, from: $0) } ?? []
        accentHex = defaults.string(forKey: "accentHex") ?? ""
        fontStyle = FontStyle(rawValue: defaults.string(forKey: "fontStyle") ?? "") ?? .system
        islandSize = IslandSize(rawValue: defaults.string(forKey: "islandSize") ?? "") ?? .regular
        motion = MotionFeel(rawValue: defaults.string(forKey: "motion") ?? "") ?? .smooth
        collapsedLook = CollapsedLook(rawValue: defaults.string(forKey: "collapsedLook") ?? "") ?? .black
        expandedStyle = ExpandedStyle(rawValue: defaults.string(forKey: "expandedStyle") ?? "") ?? .attached
        homeShowMedia = defaults.bool(forKey: "homeShowMedia")
        homeShowTasks = defaults.bool(forKey: "homeShowTasks")
        homeShowTimer = defaults.bool(forKey: "homeShowTimer")
        homeShowAgenda = defaults.bool(forKey: "homeShowAgenda")
        homeShowWorldClock = defaults.bool(forKey: "homeShowWorldClock")
        homeShowMacBattery = defaults.bool(forKey: "homeShowMacBattery")
        homeShowStats = defaults.bool(forKey: "homeShowStats")
        worldClocks = defaults.stringArray(forKey: "worldClocks") ?? []
        collapsedLyrics = defaults.bool(forKey: "collapsedLyrics")
        clockSeconds = defaults.bool(forKey: "clockSeconds")
        haptics = defaults.bool(forKey: "haptics")
        keepIslandOpenInSettings = defaults.bool(forKey: "keepIslandOpenInSettings")
        showSupportLink = defaults.bool(forKey: "showSupportLink")
        keepAwakeOnLaunch = defaults.bool(forKey: "keepAwakeOnLaunch")
        mirrorEnabled = defaults.bool(forKey: "mirrorEnabled")
        homeShowWeather = defaults.bool(forKey: "homeShowWeather")
        todoEnabled = defaults.bool(forKey: "todoEnabled")
        homeShowTodo = defaults.bool(forKey: "homeShowTodo")
        weatherPlace = defaults.data(forKey: "weatherPlace").flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) }
        temperatureUnit = TemperatureUnit(rawValue: defaults.string(forKey: "temperatureUnit") ?? "") ?? .auto
        // Not set yet: the default shortcut. Empty data: turned off.
        if let data = defaults.data(forKey: "openShortcut") {
            openShortcut = data.isEmpty ? nil : (try? JSONDecoder().decode(KeyCombo.self, from: data)) ?? .default
        } else {
            openShortcut = .default
        }
        // Saved order, plus any modules added since (at the end).
        let savedOrder = (defaults.stringArray(forKey: "homeOrder") ?? []).compactMap(HomeModule.init(rawValue:))
        homeOrder = savedOrder + HomeModule.allCases.filter { !savedOrder.contains($0) }
        quickActionItems = defaults.stringArray(forKey: "quickActionItems").map { $0.compactMap(QuickActionItem.init(rawValue:)) }
            ?? QuickActionItem.defaults
        preset = .custom
        loading = false
        preset = detectPreset()
    }

    // MARK: Presets

    func apply(_ preset: Preset) {
        guard preset != .custom else { return }
        applyingPreset = true
        let on = Self.enabled(in: preset)
        for key in Self.featureKeys { self[keyPath: key] = on.contains(key) }
        applyingPreset = false
        self.preset = preset
    }

    private func detectPreset() -> Preset {
        let current = Set(Self.featureKeys.filter { self[keyPath: $0] })
        return [Preset.minimal, .normal, .advanced].first { Self.enabled(in: $0) == current } ?? .custom
    }

    private func feature(_ key: String, _ value: Bool) {
        save(key, value)
        if !loading && !applyingPreset { preset = detectPreset() }
    }

    /// UserDefaults key for each feature switch.
    private static let names: [ReferenceWritableKeyPath<Settings, Bool>: String] = [
        \.nowPlayingEnabled: "nowPlayingEnabled", \.lyricsEnabled: "lyricsEnabled", \.scrollGestures: "scrollGestures",
        \.calendarEnabled: "calendarEnabled", \.shelfEnabled: "shelfEnabled", \.clipboardEnabled: "clipboardEnabled",
        \.notesEnabled: "notesEnabled", \.quickActions: "quickActions", \.recentDownloads: "recentDownloads",
        \.deviceBatteries: "deviceBatteries", \.screenshotShelf: "screenshotShelf",
        \.driveEject: "driveEject", \.agentApprovals: "agentApprovals", \.privacyDots: "privacyDots",
        \.clipboardHUD: "clipboardHUD", \.downloadsHUD: "downloadsHUD", \.chargerHUD: "chargerHUD",
        \.networkHUD: "networkHUD", \.replaceSystemHUD: "replaceSystemHUD", \.showVolumeHUD: "showVolumeHUD",
        \.showBrightnessHUD: "showBrightnessHUD", \.showCapsLockHUD: "showCapsLockHUD",
        \.showAirPodsHUD: "showAirPodsHUD", \.showFocusHUD: "showFocusHUD",
    ]

    private static func name(_ key: ReferenceWritableKeyPath<Settings, Bool>) -> String { names[key] ?? "" }

    // MARK: Appearance

    var allThemes: [Theme] { Theme.builtIns + Theme.scenes + customThemes }
    var theme: Theme { allThemes.first { $0.id == themeID } ?? .midnight }

    var style: IslandStyle {
        let t = theme
        let accent = accentHex.isEmpty ? t.accent.color : RGBA(hex: accentHex).color
        return IslandStyle(theme: t, accent: accent, fontDesign: fontStyle.design)
    }

    /// Copy any theme into an editable custom one and select it.
    @discardableResult
    func duplicate(_ theme: Theme) -> Theme {
        var copy = theme
        copy.id = "custom-" + UUID().uuidString.prefix(8)
        copy.name = theme.name + " Copy"
        copy.builtIn = false
        customThemes.append(copy)
        themeID = copy.id
        return copy
    }

    func update(_ theme: Theme) {
        guard let i = customThemes.firstIndex(where: { $0.id == theme.id }) else { return }
        customThemes[i] = theme
    }

    func delete(_ theme: Theme) {
        customThemes.removeAll { $0.id == theme.id }
        if themeID == theme.id { themeID = Theme.midnight.id }
    }

    // MARK: Storage

    private func save(_ key: String, _ value: Any) { defaults.set(value, forKey: key) }
    private func saveThemes() {
        if let data = try? JSONEncoder().encode(customThemes) { defaults.set(data, forKey: "customThemes") }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { NSLog("Dokutsu: launch at login failed: \(error)") }
        }
    }
}

/// Menu bar item: open the island, settings and quit.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let openIsland: () -> Void
    private let openSettings: () -> Void
    private let island = NSMenuItem(title: "Open Island", action: #selector(showIsland), keyEquivalent: "")

    init(openIsland: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.openIsland = openIsland
        self.openSettings = openSettings
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.tophalf.filled", accessibilityDescription: "Dōkutsu")
        let menu = NSMenu()
        menu.delegate = self
        island.target = self
        menu.addItem(island)
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let update = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        update.target = self
        menu.addItem(update)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Dōkutsu", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    /// Shows the current open shortcut after Open Island, since it can be changed in Settings. It's text, not a
    /// key equivalent: the shortcut is a global hot key and works without the menu.
    func menuWillOpen(_ menu: NSMenu) {
        island.title = Settings.shared.openShortcut.map { "Open Island  \($0.display)" } ?? "Open Island"
    }

    @objc private func showIsland() { openIsland() }
    @objc private func showSettings() { openSettings() }
    @objc private func checkForUpdates() { Updater.shared.checkNow() }
}
