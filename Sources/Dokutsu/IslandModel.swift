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
    /// A new version was found in the background; clicking it opens the update window.
    case updateReady(String)

    /// Pop-ups you can drag from or click on; hovering them shouldn't open the island.
    var holdsHover: Bool {
        switch self {
        case .screenshot, .drive, .updateReady: true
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

    /// What the pop-up says, so a new message of the same kind crossfades in instead of swapping in place.
    /// Sliders return "" so the island stays put while a level moves.
    var contentKey: String {
        switch self {
        case .volume, .brightness, .keyboardLight, .timerDone: ""
        case .capsLock(let on): "\(on)"
        case .airPods(let info): info.name
        case .focus(let f): "\(f.active)\(f.name)"
        case .notify(let n): n.title + (n.subtitle ?? "")
        case .download(let info): info.url.path
        case .clipboard(let item): item.id.uuidString
        case .network(let change): change.title
        case .charger(let message): message.title
        case .color(let hex): hex
        case .screenshot(let shot): shot.url.path
        case .drive(let drive): drive.url.path
        case .updateReady(let version): version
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
        case .updateReady: 16
        }
    }
}

enum IslandTab: String, CaseIterable, Hashable {
    case home, timer, shelf, clipboard, notes, todo, mirror

    /// Outline symbols; the tab bar fills the selected one.
    var symbol: String {
        switch self {
        case .home: "house"
        case .timer: "timer"
        case .shelf: "tray.full"
        case .clipboard: "doc.on.clipboard"
        case .notes: "note.text"
        case .todo: "checklist"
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
        case .mirror: "Mirror: check your camera"
        }
    }

    /// Tabs with a text field take keyboard focus.
    var wantsKeyboard: Bool { self == .notes || self == .todo }

    static func enabled(_ s: Settings) -> [IslandTab] {
        allCases.filter {
            switch $0 {
            case .shelf: s.shelfEnabled
            case .clipboard: s.clipboardEnabled
            case .notes: s.notesEnabled
            case .todo: s.todoEnabled
            case .mirror: s.mirrorEnabled
            default: true
            }
        }
    }
}

final class IslandModel: ObservableObject {
    @Published private(set) var activity: Activity?
    @Published var hovering = false
    @Published var expanded = false {
        // Any close (Esc, the shortcut, full screen) also ends a pin, so it's never pinned but closed.
        didSet { if !expanded && userPinned && !previewingClose { userPinned = false } }
    }
    @Published var tab: IslandTab = .home
    /// Held open or closed by the Settings preview: moving the pointer away doesn't close it.
    @Published var pinned = false
    /// The pin button in the open island: stays open, with tabs still switchable, until unpinned or closed.
    @Published var userPinned = false
    private var previewingClose = false

    /// Only a temporary close for a Settings sample preserves the pin. A later Esc or full-screen
    /// transition is still a real dismissal, even with the same Settings pane on screen.
    func previewExpansion(_ open: Bool) {
        previewingClose = !open
        expanded = open
        previewingClose = false
    }

    /// Moving the pointer away or clicking elsewhere leaves the island open.
    var heldOpen: Bool { pinned || userPinned }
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
    private var hideDeadline: Date?
    /// Time left on the pop-up while the pointer rests on it.
    private var pausedRemaining: TimeInterval?

    func show(_ activity: Activity, duration: TimeInterval = 1.6) {
        if quiet && !activity.allowedWhenQuiet { return }
        self.activity = activity
        if pausedRemaining != nil {
            // The pointer is on the island: the new pop-up waits too.
            hideWork?.cancel()
            pausedRemaining = duration
        } else {
            scheduleHide(after: duration)
        }
    }

    /// The pointer is on a pop-up it can act on (Eject, a screenshot): keep it up.
    func pauseHide() {
        guard activity != nil, pausedRemaining == nil, let deadline = hideDeadline else { return }
        hideWork?.cancel()
        pausedRemaining = max(0, deadline.timeIntervalSinceNow)
    }

    /// The pointer left: finish the pop-up's time, with at least a moment to read it.
    func resumeHide() {
        guard let remaining = pausedRemaining else { return }
        pausedRemaining = nil
        guard activity != nil else { return }
        scheduleHide(after: max(remaining, 1.2))
    }

    private func scheduleHide(after duration: TimeInterval) {
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.activity = nil
            self?.hideDeadline = nil
        }
        hideWork = work
        hideDeadline = Date().addingTimeInterval(duration)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
