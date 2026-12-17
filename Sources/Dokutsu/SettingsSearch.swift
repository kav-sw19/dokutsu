import SwiftUI

/// One searchable setting: what it's called, other words people might type, and where it lives.
struct SettingsEntry: Identifiable, Hashable {
    let title: String
    let pane: SettingsPane
    /// The section heading it sits under (the scroll target), as shown in Settings.
    let section: String
    var keywords: String = ""
    var id: String { "\(pane.rawValue)|\(section)|\(title)" }

    func matches(_ words: [String]) -> Bool {
        let haystack = "\(title) \(section) \(pane.label) \(keywords)".lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }

    /// Title matches first, then section and keyword matches.
    func rank(_ words: [String]) -> Int {
        let t = title.lowercased()
        if words.allSatisfy({ t.hasPrefix($0) || t.contains(" " + $0) }) { return 0 }
        if words.allSatisfy({ t.contains($0) }) { return 1 }
        return 2
    }
}

/// Every setting, by pane and section. Keep this in step with SettingsWindow.swift when adding settings.
enum SettingsIndex {
    static let all: [SettingsEntry] = [
        // Start
        .init(title: "How much should the island do?", pane: .start, section: "How much should the island do?", keywords: "preset minimal everyday everything"),
        .init(title: "Pick a look", pane: .start, section: "Pick a look", keywords: "theme colour color"),
        .init(title: "Launch at login", pane: .start, section: "Basics", keywords: "startup start automatically boot open"),
        .init(title: "Open when the pointer rests on the notch", pane: .start, section: "Basics", keywords: "hover"),

        // Look
        .init(title: "Theme", pane: .look, section: "Theme", keywords: "light dark rose colours colors custom " + Theme.builtIns.map(\.name).joined(separator: " ")),
        .init(title: "Scenes", pane: .look, section: "Scenes", keywords: "picture wallpaper background image sakura northern lights fish city kitten desert jellyfish train coffee cafe bird " + Theme.scenes.map(\.name).joined(separator: " ")),
        .init(title: "Make your own theme", pane: .look, section: "Theme", keywords: "custom duplicate new colours"),
        .init(title: "When open (attached or floating)", pane: .look, section: "Shape and size", keywords: "style floating attached card shape"),
        .init(title: "When closed (black, theme or accent outline)", pane: .look, section: "Shape and size", keywords: "collapsed look outline"),
        .init(title: "Size", pane: .look, section: "Shape and size", keywords: "compact regular large bigger smaller"),
        .init(title: "Accent colour", pane: .look, section: "Shape and size", keywords: "accent color highlight tint"),
        .init(title: "Font", pane: .look, section: "Shape and size", keywords: "typeface rounded mono serif"),
        .init(title: "Motion", pane: .look, section: "Shape and size", keywords: "animation snappy smooth bouncy reduced"),

        // Home
        .init(title: "Rows on Home, and their order", pane: .home, section: "On Home, top to bottom", keywords: "reorder arrange layout modules"),
        .init(title: "Music, or the clock", pane: .home, section: "On Home, top to bottom", keywords: "player now playing"),
        .init(title: "Running tasks", pane: .home, section: "On Home, top to bottom", keywords: "notchctl builds"),
        .init(title: "Timer", pane: .home, section: "On Home, top to bottom", keywords: "pomodoro"),
        .init(title: "Next meeting", pane: .home, section: "On Home, top to bottom", keywords: "calendar join zoom teams meet event"),
        .init(title: "USB drives", pane: .home, section: "On Home, top to bottom", keywords: "eject disk sd card external"),
        .init(title: "Device batteries", pane: .home, section: "On Home, top to bottom", keywords: "keyboard mouse trackpad headphones bluetooth"),
        .init(title: "Recent downloads", pane: .home, section: "On Home, top to bottom", keywords: "files"),
        .init(title: "Today's agenda", pane: .home, section: "Add to Home", keywords: "calendar events"),
        .init(title: "World clock", pane: .home, section: "Add to Home", keywords: "time zone cities"),
        .init(title: "Mac battery", pane: .home, section: "Add to Home", keywords: "charge time left"),
        .init(title: "System stats", pane: .home, section: "Add to Home", keywords: "cpu memory ram"),
        .init(title: "Weather", pane: .home, section: "Add to Home", keywords: "temperature rain forecast"),
        .init(title: "To-do on Home", pane: .home, section: "Add to Home", keywords: "todo tasks list"),
        .init(title: "Show what's playing", pane: .home, section: "Music and clock", keywords: "now playing music spotify apple music"),
        .init(title: "Synced lyrics", pane: .home, section: "Music and clock", keywords: "lrclib karaoke"),
        .init(title: "Current lyric on the closed island", pane: .home, section: "Music and clock", keywords: "lyrics collapsed"),
        .init(title: "Show seconds on the clock", pane: .home, section: "Music and clock", keywords: "time"),
        .init(title: "Quick actions", pane: .home, section: "Quick actions", keywords: "keep awake stay awake caffeine mic mute colour picker output lock screenshot sleep display dark mode"),
        .init(title: "Weather place and units", pane: .home, section: "Weather", keywords: "city location celsius fahrenheit temperature"),
        .init(title: "World clock cities", pane: .home, section: "World clock cities (up to four show)", keywords: "time zone"),
        .init(title: "Reset the Home layout", pane: .home, section: "Reset", keywords: "default order"),

        // Tabs
        .init(title: "Shelf", pane: .tabs, section: "Tabs", keywords: "drop files airdrop tray"),
        .init(title: "Clipboard history", pane: .tabs, section: "Tabs", keywords: "copy paste pins"),
        .init(title: "Notes", pane: .tabs, section: "Tabs", keywords: "scratchpad"),
        .init(title: "To-do list", pane: .tabs, section: "Tabs", keywords: "todo tasks"),
        .init(title: "Mirror", pane: .tabs, section: "Tabs", keywords: "camera webcam"),

        // Pop-ups
        .init(title: "Mic and camera in use", pane: .popups, section: "Live activities", keywords: "privacy dots"),
        .init(title: "New screenshots, ready to drag", pane: .popups, section: "Live activities", keywords: "screenshot capture"),
        .init(title: "USB drives, with Eject", pane: .popups, section: "Live activities", keywords: "disk sd card external"),
        .init(title: "Claude Code approvals", pane: .popups, section: "Live activities", keywords: "agent permission allow deny"),
        .init(title: "Volume pop-up", pane: .popups, section: "Keys", keywords: "sound hud"),
        .init(title: "Brightness pop-up", pane: .popups, section: "Keys", keywords: "display screen hud"),
        .init(title: "Keyboard backlight pop-up", pane: .popups, section: "Keys", keywords: "keyboard light illumination"),
        .init(title: "Caps Lock pop-up", pane: .popups, section: "Keys", keywords: "capslock"),
        .init(title: "Replace Apple's volume, brightness and keyboard pop-ups", pane: .popups, section: "Keys", keywords: "hide system hud accessibility"),
        .init(title: "AirPods connected", pane: .popups, section: "Devices", keywords: "headphones bluetooth battery"),
        .init(title: "Charger plugged in or out", pane: .popups, section: "Devices", keywords: "battery power charging"),
        .init(title: "Tell me when charged to", pane: .popups, section: "Devices", keywords: "battery 80 full unplug"),
        .init(title: "Something copied", pane: .popups, section: "Everything else", keywords: "clipboard"),
        .init(title: "Download finished", pane: .popups, section: "Everything else", keywords: "downloads"),
        .init(title: "Network and VPN changes", pane: .popups, section: "Everything else", keywords: "wifi offline online internet"),
        .init(title: "Focus on or off", pane: .popups, section: "Everything else", keywords: "do not disturb dnd"),

        // Behaviour
        .init(title: "Open when the pointer rests on the notch", pane: .behaviour, section: "Opening and gestures", keywords: "hover"),
        .init(title: "Delay before opening", pane: .behaviour, section: "Opening and gestures", keywords: "hover delay wait"),
        .init(title: "Keyboard shortcut", pane: .behaviour, section: "Opening and gestures", keywords: "hotkey ctrl option n open close"),
        .init(title: "Scroll for volume, swipe to skip", pane: .behaviour, section: "Opening and gestures", keywords: "gestures trackpad"),
        .init(title: "Stay quiet while an app is full screen", pane: .behaviour, section: "While you work", keywords: "fullscreen film video quiet"),
        .init(title: "Keep the Mac awake from launch", pane: .behaviour, section: "While you work", keywords: "keep awake stay awake caffeine sleep"),
        .init(title: "Trackpad haptics", pane: .behaviour, section: "While you work", keywords: "vibration feedback"),
        .init(title: "Round the bottom corners of the screen", pane: .behaviour, section: "Screen and privacy", keywords: "corners"),
        .init(title: "Hide the island from screenshots and screen sharing", pane: .behaviour, section: "Screen and privacy", keywords: "privacy recording zoom"),

        // Advanced
        .init(title: "Check for updates automatically", pane: .advanced, section: "Updates", keywords: "update sparkle version"),
        .init(title: "Check for updates now", pane: .advanced, section: "Updates", keywords: "update version"),
        .init(title: "Show Ko-fi link in Settings", pane: .advanced, section: "Support", keywords: "kofi coffee developer sidebar hide"),
        .init(title: "notchctl", pane: .advanced, section: "notchctl", keywords: "command line terminal cli scripts"),
        .init(title: "Claude Code hooks", pane: .advanced, section: "Claude Code", keywords: "agent approvals settings.json"),
        .init(title: "Reset switches or look", pane: .advanced, section: "Reset", keywords: "default restore"),
    ]

    static func search(_ query: String) -> [SettingsEntry] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        return all.filter { $0.matches(words) }
            .enumerated()
            .sorted { ($0.element.rank(words), $0.offset) < ($1.element.rank(words), $1.offset) }
            .map(\.element)
    }
}

/// A section heading that search can scroll to and highlight.
struct SearchAnchor: View {
    let title: String
    @ObservedObject private var nav = SettingsNavigation.shared

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.accentColor.opacity(nav.highlightedSection == title ? 0.25 : 0)))
            .padding(.horizontal, -6).padding(.vertical, -2)
            .animation(.easeOut(duration: 0.3), value: nav.highlightedSection)
            .id(SearchAnchor.scrollID(title))
    }

    static func scrollID(_ section: String) -> String { "search-section:" + section }
}

/// Search results in the sidebar, in place of the pane list while there's a query.
struct SettingsSearchResults: View {
    let query: String
    let open: (SettingsEntry) -> Void

    var body: some View {
        let results = SettingsIndex.search(query)
        if results.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.tertiary)
                Text("No settings match “\(query)”").font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
        } else {
            List(results) { entry in
                Button { open(entry) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).lineLimit(2)
                        Text("\(entry.pane.label) › \(entry.section)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }
        }
    }
}
