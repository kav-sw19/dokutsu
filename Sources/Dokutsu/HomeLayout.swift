import Foundation

/// The pieces of the Home tab, arranged in Settings like Control Centre.
enum HomeModule: String, CaseIterable, Identifiable {
    case media, upNext, tasks, timer, quickActions, drives, batteries, downloads
    // Off by default.
    case agenda, worldClock, macBattery, systemStats, weather, todo
    var id: String { rawValue }

    var label: String {
        switch self {
        case .media: "Music, or the clock"
        case .upNext: "Next meeting"
        case .tasks: "Running tasks"
        case .timer: "Timer"
        case .quickActions: "Quick actions"
        case .drives: "USB drives"
        case .batteries: "Device batteries"
        case .downloads: "Recent downloads"
        case .agenda: "Today's agenda"
        case .worldClock: "World clock"
        case .macBattery: "Mac battery"
        case .systemStats: "System stats"
        case .weather: "Weather"
        case .todo: "To-do"
        }
    }

    var blurb: String {
        switch self {
        case .media: "The player while something plays, otherwise the time and date."
        case .upNext: "Your next calendar event, with Join. Off also hides the countdown on the closed island."
        case .tasks: "Builds and scripts started with notchctl, and Claude Code at work."
        case .timer: "The running timer or Pomodoro, with pause."
        case .quickActions: "Keep Awake, mic mute, colour picker and sound output. Choose them in Options."
        case .drives: "USB drives and SD cards, with Eject. Also pops up when you plug one in."
        case .batteries: "Magic Keyboard, Mouse, Trackpad and Bluetooth headphones."
        case .downloads: "Your last three downloads, ready to drag."
        case .agenda: "The rest of today's events at a glance."
        case .worldClock: "The time in the cities you pick below."
        case .macBattery: "Charge, charging state and time left."
        case .systemStats: "CPU and memory, sampled only while it's on screen."
        case .weather: "Now, today's high and low, and the chance of rain, from Open-Meteo."
        case .todo: "The next thing on your to-do list, with a tick to finish it."
        }
    }

    var symbol: String {
        switch self {
        case .media: "music.note"
        case .upNext: "calendar"
        case .tasks: "hammer"
        case .timer: "timer"
        case .quickActions: "square.grid.2x2"
        case .drives: "externaldrive"
        case .batteries: "battery.75percent"
        case .downloads: "arrow.down.circle"
        case .agenda: "list.bullet.rectangle"
        case .worldClock: "globe"
        case .macBattery: "battery.100percent.bolt"
        case .systemStats: "cpu"
        case .weather: "cloud.sun"
        case .todo: "checklist"
        }
    }

    /// The switch that shows or hides it (shared with the feature where there is one).
    var visibility: ReferenceWritableKeyPath<Settings, Bool> {
        switch self {
        case .media: \.homeShowMedia
        case .upNext: \.calendarEnabled
        case .tasks: \.homeShowTasks
        case .timer: \.homeShowTimer
        case .quickActions: \.quickActions
        case .drives: \.driveEject
        case .batteries: \.deviceBatteries
        case .downloads: \.recentDownloads
        case .agenda: \.homeShowAgenda
        case .worldClock: \.homeShowWorldClock
        case .macBattery: \.homeShowMacBattery
        case .systemStats: \.homeShowStats
        case .weather: \.homeShowWeather
        case .todo: \.homeShowTodo
        }
    }
}

enum QuickActionItem: String, CaseIterable, Identifiable {
    case keepAwake, mic, colour, output
    // Off by default.
    case lock, screenshot, sleepDisplay, darkMode
    var id: String { rawValue }

    static let defaults: [QuickActionItem] = [.keepAwake, .mic, .colour, .output]

    var label: String {
        switch self {
        case .keepAwake: "Keep Awake"
        case .mic: "Mic mute"
        case .colour: "Colour picker"
        case .output: "Sound output"
        case .lock: "Lock screen"
        case .screenshot: "Screenshot"
        case .sleepDisplay: "Sleep display"
        case .darkMode: "Dark mode"
        }
    }

    var symbol: String {
        switch self {
        case .keepAwake: "cup.and.saucer"
        case .mic: "mic"
        case .colour: "eyedropper"
        case .output: "hifispeaker"
        case .lock: "lock"
        case .screenshot: "camera.viewfinder"
        case .sleepDisplay: "moon.zzz"
        case .darkMode: "circle.lefthalf.filled"
        }
    }

    /// Shown under the switch in Settings.
    var note: String? {
        switch self {
        case .darkMode: "Asks once for permission to control System Events."
        case .screenshot: "Opens the system Screenshot tool; captures land on the Shelf."
        default: nil
        }
    }
}

enum HomeOrder {
    /// Uses the original, top-to-bottom row frames so shifting rows cannot change a crossing threshold mid-drag.
    static func insertionIndex(in frames: [CGRect], moving sourceIndex: Int, by translation: CGFloat) -> Int? {
        guard frames.indices.contains(sourceIndex) else { return nil }
        let midpoint = frames[sourceIndex].midY + translation
        var gap = sourceIndex
        if translation > 0 {
            gap += 1
            while gap < frames.count, frames[gap].midY < midpoint { gap += 1 }
        } else {
            while gap > 0, frames[gap - 1].midY > midpoint { gap -= 1 }
        }
        return gap
    }

    /// Moves between visible slots without shifting hidden rows. The insertion index is a gap in the order before removal.
    static func moving(_ order: [HomeModule], from sourceIndex: Int, toInsertionIndex insertionIndex: Int,
                       isVisible: (HomeModule) -> Bool) -> [HomeModule] {
        let slots = order.indices.filter { isVisible(order[$0]) }
        guard slots.indices.contains(sourceIndex), (0...slots.count).contains(insertionIndex) else { return order }
        let destinationIndex = insertionIndex > sourceIndex ? insertionIndex - 1 : insertionIndex
        guard sourceIndex != destinationIndex else { return order }

        var visible = slots.map { order[$0] }
        let module = visible.remove(at: sourceIndex)
        visible.insert(module, at: destinationIndex)
        var result = order
        for (slot, module) in zip(slots, visible) { result[slot] = module }
        return result
    }
}

extension Settings {
    func isOnHome(_ module: HomeModule) -> Bool { self[keyPath: module.visibility] }
    func setOnHome(_ module: HomeModule, _ on: Bool) { self[keyPath: module.visibility] = on }

    /// Moves a module up (-1) or down (+1) past the next module that's on Home; hidden ones keep their place.
    func move(_ module: HomeModule, by offset: Int) {
        guard offset != 0, let i = homeOrder.firstIndex(of: module) else { return }
        let step = offset > 0 ? 1 : -1
        var j = i + step
        while homeOrder.indices.contains(j), !isOnHome(homeOrder[j]) { j += step }
        guard homeOrder.indices.contains(j) else { return }
        homeOrder.swapAt(i, j)
    }

    /// Inserts a shown module into a gap in the visible order, leaving hidden slots alone.
    func move(_ module: HomeModule, toInsertionIndex insertionIndex: Int) {
        guard let sourceIndex = visibleHomeOrder.firstIndex(of: module) else { return }
        let reordered = HomeOrder.moving(homeOrder, from: sourceIndex, toInsertionIndex: insertionIndex, isVisible: isOnHome)
        if reordered != homeOrder { homeOrder = reordered }
    }

    /// The modules that are on Home, in order.
    var visibleHomeOrder: [HomeModule] { homeOrder.filter(isOnHome) }

    /// Turns a module on and puts it last on Home.
    func addToHome(_ module: HomeModule) {
        homeOrder.removeAll { $0 == module }
        homeOrder.append(module)
        setOnHome(module, true)
    }

    func moveQuickAction(_ item: QuickActionItem, by offset: Int) {
        guard let i = quickActionItems.firstIndex(of: item) else { return }
        let j = i + offset
        guard quickActionItems.indices.contains(j) else { return }
        quickActionItems.swapAt(i, j)
    }

    func setQuickAction(_ item: QuickActionItem, _ on: Bool) {
        if on, !quickActionItems.contains(item) { quickActionItems.append(item) }
        if !on { quickActionItems.removeAll { $0 == item } }
    }
}
