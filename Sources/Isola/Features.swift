import AppKit
import Combine
import NotchCore
import EventKit

// MARK: - Timer

final class TimerModel: ObservableObject {
    /// Set while a Pomodoro set is running; phases follow each other automatically.
    @Published private(set) var pomodoro: PomodoroStep?
    var onPomodoroPhase: ((PomodoroStep) -> Void)?
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval?
    @Published private(set) var total: TimeInterval = 0
    var onFinish: (() -> Void)?
    private var tick: Timer?

    var isActive: Bool { endDate != nil || pausedRemaining != nil }
    var isRunning: Bool { endDate != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(0, endDate.timeIntervalSince(date))
    }

    func progress(at date: Date = Date()) -> Double {
        total > 0 ? 1 - remaining(at: date) / total : 0
    }

    func start(_ seconds: TimeInterval) {
        pomodoro = nil
        begin(seconds)
    }

    func startPomodoro() {
        pomodoro = PomodoroRules.first
        begin(PomodoroRules.first.duration)
    }

    /// Ends the current Pomodoro phase now and moves to the next.
    func skipPhase() {
        guard let step = pomodoro else { return }
        advance(from: step)
    }

    private func advance(from step: PomodoroStep) {
        let next = PomodoroRules.next(after: step)
        pomodoro = next
        begin(next.duration)
        onPomodoroPhase?(next)
    }

    private func begin(_ seconds: TimeInterval) {
        total = seconds
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(seconds)
        schedule()
    }

    func pause() {
        guard isRunning else { return }
        pausedRemaining = remaining()
        endDate = nil
        tick?.invalidate()
    }

    func resume() {
        guard let pausedRemaining else { return }
        endDate = Date().addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
        schedule()
    }

    func add(_ seconds: TimeInterval) {
        total += seconds
        if let endDate { self.endDate = endDate.addingTimeInterval(seconds); schedule() }
        else if let pausedRemaining { self.pausedRemaining = pausedRemaining + seconds }
    }

    func cancel() {
        pomodoro = nil
        endDate = nil
        pausedRemaining = nil
        tick?.invalidate()
    }

    private func schedule() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: remaining(), repeats: false) { [weak self] _ in
            guard let self else { return }
            NSSound(named: "Glass")?.play()
            if let step = self.pomodoro { self.advance(from: step); return }
            self.cancel()
            self.onFinish?()
        }
    }
}

// MARK: - Stopwatch

/// Counts up from the wall clock, so it never drifts; nothing ticks unless something on screen shows it.
final class StopwatchModel: ObservableObject {
    @Published private(set) var startedAt: Date?
    @Published private(set) var accumulated: TimeInterval = 0

    var isRunning: Bool { startedAt != nil }
    var isActive: Bool { isRunning || accumulated > 0 }

    func elapsed(at date: Date = Date()) -> TimeInterval {
        accumulated + (startedAt.map { date.timeIntervalSince($0) } ?? 0)
    }

    func start() { if startedAt == nil { startedAt = Date() } }
    func pause() { accumulated = elapsed(); startedAt = nil }
    func reset() { startedAt = nil; accumulated = 0 }
    func toggle() { isRunning ? pause() : start() }
}

// MARK: - Calendar (Up Next)

struct UpcomingEvent: Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var color: NSColor
    var joinURL: URL?

    /// Shown in the collapsed island from 10 minutes before until 5 minutes after it starts.
    func isImminent(at date: Date = Date()) -> Bool {
        let until = start.timeIntervalSince(date)
        return until <= 600 && until > -300 && end > date
    }
}

final class CalendarMonitor: ObservableObject {
    @Published private(set) var next: UpcomingEvent?
    /// The rest of today's events (now or later), for the agenda row.
    @Published private(set) var today: [UpcomingEvent] = []
    private let store = EKEventStore()
    private var timer: Timer?
    private var observer: Any?
    private(set) var running = false

    func start() {
        guard !running else { return }
        running = true
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self, granted, self.running else { return }
                self.refresh()
                self.timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
                self.observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: self.store, queue: .main) { [weak self] _ in self?.refresh() }
            }
        }
    }

    func stop() {
        running = false
        timer?.invalidate()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        next = nil
    }

    func refresh() {
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: now.addingTimeInterval(12 * 3600), calendars: nil)
        let event = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled }
            .filter { ev in ev.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined }
            // Prefer the next one to start over one already half way through.
            .sorted { a, b in
                let aStarted = a.startDate <= now.addingTimeInterval(-300), bStarted = b.startDate <= now.addingTimeInterval(-300)
                return aStarted == bStarted ? a.startDate < b.startDate : !aStarted
            }
            .first
        let endOfDay = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
        today = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.endDate > now && $0.startDate < endOfDay && $0.status != .canceled }
            .filter { ev in ev.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined }
            .sorted { $0.startDate < $1.startDate }
            .prefix(4)
            .map { UpcomingEvent(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate,
                                 color: $0.calendar?.color ?? .systemBlue, joinURL: Self.joinURL($0)) }
        next = event.map {
            UpcomingEvent(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate,
                          color: $0.calendar?.color ?? .systemBlue, joinURL: Self.joinURL($0))
        }
    }

    func openCalendar() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    static func joinURL(_ event: EKEvent) -> URL? {
        MeetingLinks.find(in: [event.url?.absoluteString, event.location, event.notes].compactMap { $0 })
    }
}

// MARK: - Shelf (files parked on the notch)

final class ShelfModel: ObservableObject {
    @Published private(set) var items: [URL] = []
    private let key = "shelfItems"

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        items = paths.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func add(_ urls: [URL]) {
        for url in urls where !items.contains(url) { items.append(url) }
        save()
    }

    func remove(_ url: URL) { items.removeAll { $0 == url }; save() }
    func clear() { items.removeAll(); save() }

    func open(_ url: URL) { NSWorkspace.shared.open(url) }
    func reveal(_ urls: [URL]) { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    func airDrop(_ urls: [URL]) { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: urls) }

    private func save() { UserDefaults.standard.set(items.map(\.path), forKey: key) }
}

// MARK: - Inbox for notchctl (scripts and coding agents)

/// A yes/no question from notchctl (a coding agent's permission request).
struct ApprovalRequest: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String?
    var source: String?
    var expires: Date
    /// How long the request had when it arrived, for the island's countdown.
    var timeout: TimeInterval = 0
    /// The asker's terminal tab, to bring forward.
    var location: TerminalLocation?
}

struct RunningTask: Identifiable, Equatable {
    var id: String
    var title: String
    var started: Date
    var location: TerminalLocation?
}

/// `notchctl` drops one JSON file per message into ~/Library/Application Support/Isola/inbox.
final class TaskInbox: ObservableObject {
    @Published private(set) var tasks: [RunningTask] = []
    @Published private(set) var approvals: [ApprovalRequest] = []
    var approvalsEnabled = true

    static var replies: URL {
        directory.deletingLastPathComponent().appendingPathComponent("replies", isDirectory: true)
    }

    /// Writes the answer where the waiting `notchctl` picks it up. `nil` means "ask in the terminal".
    func answer(_ request: ApprovalRequest, allow: Bool?) {
        approvals.removeAll { $0.id == request.id }
        let dir = Self.replies
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let decision = allow.map { $0 ? "allow" : "deny" } ?? "terminal"
        let tmp = dir.appendingPathComponent(".\(request.id).tmp")
        guard let data = try? JSONSerialization.data(withJSONObject: ["decision": decision]), (try? data.write(to: tmp)) != nil else { return }
        try? FileManager.default.moveItem(at: tmp, to: dir.appendingPathComponent("\(request.id).json"))
    }
    var onNotify: ((NotifyInfo, TimeInterval) -> Void)?
    private var source: DispatchSourceFileSystemObject?
    private var sweep: Timer?

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Isola/inbox", isDirectory: true)
    }

    func start() {
        let dir = Self.directory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in self?.drain() }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
        drain()
        // Forget tasks whose `done` never arrived.
        sweep = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            self?.tasks.removeAll { Date().timeIntervalSince($0.started) > 6 * 3600 }
        }
    }

    private func drain() {
        let dir = Self.directory
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        let messages = files.filter { $0.pathExtension == "json" && !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in messages {
            defer { try? FileManager.default.removeItem(at: file) }
            guard let data = try? Data(contentsOf: file), let message = InboxMessage.parse(data) else { continue }
            handle(message)
        }
    }

    private func handle(_ message: InboxMessage) {
        switch message {
        case let .notify(title, subtitle, symbol, color, duration):
            onNotify?(NotifyInfo(title: title, subtitle: subtitle, symbol: symbol, color: color), duration)
        case let .start(id, title, location):
            // The same task starting again (a new prompt in the same session) keeps its original start time.
            let started = tasks.first { $0.id == id }?.started ?? Date()
            tasks.removeAll { $0.id == id }
            tasks.append(RunningTask(id: id, title: title, started: started, location: location))
        case let .ask(id, title, detail, source, timeout, location):
            // Off: no answer is written, so notchctl times out quietly and the terminal asks as usual.
            guard approvalsEnabled else { return }
            let request = ApprovalRequest(id: id, title: title, detail: detail, source: source,
                                          expires: Date().addingTimeInterval(timeout), timeout: timeout, location: location)
            approvals.removeAll { $0.id == id }
            approvals.append(request)
            NSSound(named: "Tink")?.play()
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in self?.approvals.removeAll { $0.id == id } }
        case let .cancel(id):
            approvals.removeAll { $0.id == id }
        case let .done(id, ok, title):
            let task = tasks.first { $0.id == id }
            tasks.removeAll { $0.id == id }
            var subtitle = ok ? "Done" : "Failed"
            if let task { subtitle += " · " + Format.duration(Date().timeIntervalSince(task.started)) }
            onNotify?(NotifyInfo(title: title ?? task?.title ?? "Task", subtitle: subtitle,
                                 symbol: ok ? "checkmark.circle.fill" : "xmark.octagon.fill", color: ok ? "green" : "red"), 5)
            if let task, Date().timeIntervalSince(task.started) > 20 { NSSound(named: ok ? "Glass" : "Basso")?.play() }
        }
    }
}

// MARK: - Notes

/// One scratchpad, saved as you type (after a short pause).
final class NotesModel: ObservableObject {
    @Published var text: String { didSet { scheduleSave() } }
    private var saveWork: DispatchWorkItem?

    init() { text = UserDefaults.standard.string(forKey: "notes") ?? "" }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [text] in UserDefaults.standard.set(text, forKey: "notes") }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }
}

// MARK: - Apple Shortcuts

/// Lists and runs your Shortcuts through /usr/bin/shortcuts. The list is read when the tab opens, never in the background.
final class ShortcutsModel: ObservableObject {
    @Published private(set) var names: [String] = []
    @Published private(set) var running: String?
    @Published var query = ""
    /// True until the first list arrives, and while a reload runs, so the tab can say "Loading" rather than "No shortcuts".
    @Published private(set) var loading = true
    var onFinished: ((String, Bool) -> Void)?
    private var loaded = false

    var filtered: [String] {
        query.isEmpty ? names : names.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    func load(force: Bool = false) {
        guard force || !loaded else { return }
        loaded = true
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let output = Self.shell(["list"]) ?? ""
            let list = output.split(separator: "\n").map(String.init).filter { !$0.isEmpty }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            DispatchQueue.main.async { self.names = list; self.loading = false }
        }
    }

    func run(_ name: String) {
        guard running == nil else { return }
        running = name
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["run", name]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.running = nil
                self?.onFinished?(name, proc.terminationStatus == 0)
            }
        }
        do { try p.run() } catch { running = nil; onFinished?(name, false) }
    }

    private static func shell(_ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Synced lyrics (LRCLIB)

/// Time-synced lyrics for the current track from lrclib.net: one request per new track, cached for the session.
final class LyricsModel: ObservableObject {
    @Published private(set) var lines: [LyricLine] = []
    /// The last track had lyrics and the next one's are still loading: the collapsed island keeps the
    /// space for them (up to 3 s) instead of narrowing and widening again.
    @Published private(set) var holdsLyricSpace = false
    private var key: String?
    private var cache: [String: [LyricLine]] = [:]
    private var task: URLSessionDataTask?
    private var holdWork: DispatchWorkItem?

    func update(title: String, artist: String, album: String, duration: Double) {
        let key = "\(artist)|\(title)".lowercased()
        guard key != self.key else { return }
        self.key = key
        task?.cancel()
        let hadLyrics = !lines.isEmpty || holdsLyricSpace
        endHold()
        guard !title.isEmpty, !artist.isEmpty else { lines = []; return }
        if let cached = cache[key] { lines = cached; return }
        lines = []
        if hadLyrics {
            holdsLyricSpace = true
            let work = DispatchWorkItem { [weak self] in self?.holdsLyricSpace = false }
            holdWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
        }
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
        if !album.isEmpty { c.queryItems?.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0 { c.queryItems?.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        fetch(c.url!, key: key) { [weak self] found in
            // An exact match needs the album and duration to agree; fall back to a search.
            guard found == nil, let self else { return }
            var s = URLComponents(string: "https://lrclib.net/api/search")!
            s.queryItems = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
            self.fetch(s.url!, key: key) { [weak self] found in if found == nil { self?.endHold() } }
        }
    }

    func clear() { key = nil; lines = []; task?.cancel(); endHold() }

    private func endHold() {
        holdWork?.cancel()
        holdsLyricSpace = false
    }

    /// Debug hook: show these lines for the current track.
    func inject(_ lines: [LyricLine]) { self.lines = lines }

    private func fetch(_ url: URL, key: String, completion: (([LyricLine]?) -> Void)?) {
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Isola (https://github.com/kav-sw19/isola)", forHTTPHeaderField: "User-Agent")
        task = URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            var parsed: [LyricLine]?
            if let data, (response as? HTTPURLResponse)?.statusCode == 200, let json = try? JSONSerialization.jsonObject(with: data) {
                let entry = (json as? [String: Any]) ?? (json as? [[String: Any]])?.first { ($0["syncedLyrics"] as? String)?.isEmpty == false }
                if let synced = entry?["syncedLyrics"] as? String, !synced.isEmpty { parsed = LRC.parse(synced) }
            }
            DispatchQueue.main.async {
                guard let self, self.key == key else { return }
                if let parsed { self.cache[key] = parsed; self.lines = parsed; self.endHold() }
                completion?(parsed)
            }
        }
        task?.resume()
    }
}
