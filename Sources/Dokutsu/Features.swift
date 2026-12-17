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

/// `notchctl` drops one JSON file per message into the inbox of the folder `SupportFolder.migrate(in:)` picks
/// (~/Library/Application Support/Dokutsu/inbox, or a legacy folder's inbox).
final class TaskInbox: ObservableObject {
    @Published private(set) var tasks: [RunningTask] = []
    @Published private(set) var approvals: [ApprovalRequest] = []
    var approvalsEnabled = true

    /// Nil until `start()`, and stays nil when there is no safe folder: then nothing is read or written.
    private var roots: SupportRoots?

    /// Writes the answer where the waiting `notchctl` picks it up: every root's replies folder, so an old
    /// notchctl waiting in a legacy folder hears it too. `nil` means "ask in the terminal".
    func answer(_ request: ApprovalRequest, allow: Bool?) {
        approvals.removeAll { $0.id == request.id }
        // The ID names the reply file; parsing already refuses unsafe ones.
        guard MessageFiles.isSafeID(request.id) else { return }
        let decision = allow.map { $0 ? "allow" : "deny" } ?? "terminal"
        guard let data = try? JSONSerialization.data(withJSONObject: ["decision": decision]) else { return }
        for root in roots?.all ?? [] {
            guard let dir = SupportFolder.replies(of: root) else { continue }
            MessageFiles.write(data, to: dir.appendingPathComponent("\(request.id).json"))
        }
    }
    var onNotify: ((NotifyInfo, TimeInterval) -> Void)?
    /// One watched inbox: the root it belongs to and the directory the watcher's descriptor has open.
    private struct InboxWatch {
        var root: URL
        var identity: DirectoryIdentity
        var source: DispatchSourceFileSystemObject
    }
    private var watches: [InboxWatch] = []
    private var sweep: Timer?
    private var watchCheck: Timer?

    private static var support: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }

    /// Replies older than this were never picked up: every root gets each answer, but notchctl only waits in one.
    private static let staleReplyAge: TimeInterval = 3600

    func start() {
        bind()
        // Forget tasks whose `done` never arrived.
        sweep = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            self?.tasks.removeAll { Date().timeIntervalSince($0.started) > 6 * 3600 }
        }
        watchCheck = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.checkWatches() }
    }

    /// Binds again when the folders changed, an inbox became usable that has no watcher, or a watcher's
    /// directory is no longer the one at the inbox path. A permanently unusable inbox is not retried noisily.
    private func checkWatches() {
        let current = SupportFolder.migrate(in: Self.support)
        guard current == roots else { return bind() }
        for root in current?.all ?? [] {
            let identity = SupportFolder.inbox(of: root).flatMap { DirectoryIdentity(path: $0) }
            if watches.first(where: { $0.root == root })?.identity != identity { return bind() }
        }
    }

    /// Decides the folders, removes stale replies, and watches each inbox, replacing any earlier watchers.
    private func bind() {
        watches.forEach { $0.source.cancel() }
        watches = []
        guard let roots = SupportFolder.migrate(in: Self.support) else {
            self.roots = nil
            NSLog("Dokutsu: no safe notchctl folder in \(Self.support.path); not reading the inbox")
            return
        }
        self.roots = roots
        for root in roots.all {
            if let replies = SupportFolder.replies(of: root) {
                MessageFiles.removeStale(in: replies, olderThan: Self.staleReplyAge)
            }
            guard let dir = SupportFolder.inbox(of: root) else {
                NSLog("Dokutsu: \(root.path)/inbox is not a folder; not reading it")
                continue
            }
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            guard let identity = DirectoryIdentity(fileDescriptor: fd) else { close(fd); continue }
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            src.setEventHandler { [weak self, weak src] in
                // The watched folder itself was moved or deleted: a recreated inbox would be a different folder.
                if let events = src?.data, !events.isDisjoint(with: [.rename, .delete]) {
                    self?.scheduleRebind()
                } else {
                    self?.drain(root)
                }
            }
            src.setCancelHandler { close(fd) }
            src.resume()
            watches.append(InboxWatch(root: root, identity: identity, source: src))
            drain(root)
        }
    }

    private var rebindScheduled = false

    /// A watched inbox stopped being a real directory (notchctl moved a legacy folder while this ran from it,
    /// or it was replaced): decide the folders again rather than stay deaf until the next launch.
    private func scheduleRebind() {
        guard !rebindScheduled else { return }
        rebindScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.rebindScheduled = false
            self.bind()
        }
    }

    /// Handles and unlinks the messages in `root`'s inbox. The folder is checked again each time so one swapped
    /// for a symlink since `bind()` is never followed, and only regular files are read or removed.
    private func drain(_ root: URL) {
        guard let dir = SupportFolder.inbox(of: root) else {
            NSLog("Dokutsu: \(root.path)/inbox is no longer a folder; choosing the notchctl folder again")
            scheduleRebind()
            return
        }
        for file in MessageFiles.messages(in: dir) {
            defer { MessageFiles.remove(file) }
            guard let data = MessageFiles.read(file), let message = InboxMessage.parse(data) else { continue }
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
        request.setValue("Dokutsu (https://github.com/kav-sw19/dokutsu)", forHTTPHeaderField: "User-Agent")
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
