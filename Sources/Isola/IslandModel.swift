import AppKit
import Combine
import NotchCore

struct NotifyInfo: Equatable {
    var title: String
    var subtitle: String?
    var symbol: String
    var color: String
}

enum Activity: Equatable {
    case volume(level: Float, muted: Bool)
    case brightness(level: Float)
    case keyboardLight(level: Float)
    case capsLock(Bool)
    case airPods(AirPodsInfo)
    case focus(FocusState)
    case notify(NotifyInfo)
    case timerDone
    case download(DownloadInfo)
    case clipboard(ClipItem)
    case network(NetChange)
    case charger(ChargerMessage)
    case color(String)
    case screenshot(ScreenshotInfo)
    case drive(DriveInfo)

    /// Pop-ups you can drag from or click on; hovering them shouldn't open the island.
    var holdsHover: Bool {
        switch self {
        case .screenshot, .drive: true
        default: false
        }
    }

    /// Pop-ups that still show while an app is full screen: the ones you caused, and the ones worth interrupting a film for.
    var allowedWhenQuiet: Bool {
        switch self {
        case .volume, .brightness, .keyboardLight, .capsLock, .timerDone, .notify: true
        default: false
        }
    }

    /// Same kind of HUD (keeps the island steady while a slider moves).
    var kind: Int {
        switch self {
        case .volume: 0
        case .brightness: 1
        case .capsLock: 5
        case .airPods: 3
        case .focus: 4
        case .notify: 6
        case .timerDone: 7
        case .download: 8
        case .clipboard: 9
        case .network: 10
        case .charger: 11
        case .color: 12
        case .screenshot: 13
        case .drive: 14
        case .keyboardLight: 15
        }
    }
}

enum IslandTab: String, CaseIterable, Hashable {
    case home, timer, shelf, clipboard, notes, todo, shortcuts, mirror

    /// Outline symbols; the tab bar fills the selected one.
    var symbol: String {
        switch self {
        case .home: "house"
        case .timer: "timer"
        case .shelf: "tray.full"
        case .clipboard: "doc.on.clipboard"
        case .notes: "note.text"
        case .todo: "checklist"
        case .shortcuts: "bolt"
        case .mirror: "person.crop.square"
        }
    }

    /// The tab's name, for VoiceOver.
    var title: String {
        switch self {
        case .home: "Home"
        case .timer: "Timer"
        case .shelf: "Shelf"
        case .clipboard: "Clipboard"
        case .notes: "Notes"
        case .todo: "To-do"
        case .shortcuts: "Shortcuts"
        case .mirror: "Mirror"
        }
    }

    /// The tooltip: what's inside.
    var hint: String {
        switch self {
        case .home: "Home"
        case .timer: "Timer, Pomodoro and stopwatch"
        case .shelf: "Shelf: files you drop on the notch"
        case .clipboard: "Clipboard: your last 20 copies"
        case .notes: "Notes: a scratchpad"
        case .todo: "To-do list"
        case .shortcuts: "Shortcuts: run one from here"
        case .mirror: "Mirror: check your camera"
        }
    }

    /// Tabs with a text field take keyboard focus.
    var wantsKeyboard: Bool { self == .notes || self == .shortcuts || self == .todo }

    static func enabled(_ s: Settings) -> [IslandTab] {
        allCases.filter {
            switch $0 {
            case .shelf: s.shelfEnabled
            case .clipboard: s.clipboardEnabled
            case .notes: s.notesEnabled
            case .todo: s.todoEnabled
            case .shortcuts: s.shortcutsEnabled
            case .mirror: s.mirrorEnabled
            default: true
            }
        }
    }
}

final class IslandModel: ObservableObject {
    @Published private(set) var activity: Activity?
    @Published var hovering = false
    @Published var expanded = false
    @Published var tab: IslandTab = .home
    /// Held open or closed by the Settings preview: moving the pointer away doesn't close it.
    @Published var pinned = false
    @Published var dropTargeted = false
    /// True while an app is full screen on the island's display (and quiet mode is on).
    @Published var quiet = false
    struct LevelFeedback: Equatable {
        var symbol: String
        var level: Float
    }

    /// Volume or brightness shown inline in the expanded island, where pop-ups are hidden.
    @Published private(set) var levelFeedback: LevelFeedback?
    private var feedbackWork: DispatchWorkItem?

    func showLevelFeedback(symbol: String, level: Float) {
        levelFeedback = LevelFeedback(symbol: symbol, level: level)
        feedbackWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.levelFeedback = nil }
        feedbackWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    /// Written by the view so the panel controller can hit-test the island.
    var islandSize: CGSize = .zero
    var islandVisible = false

    private var hideWork: DispatchWorkItem?

    func show(_ activity: Activity, duration: TimeInterval = 1.6) {
        if quiet && !activity.allowedWhenQuiet { return }
        self.activity = activity
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.activity = nil }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
