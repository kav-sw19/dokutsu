import AppKit
import NotchCore

struct DownloadInfo: Equatable {
    var url: URL
    var name: String { url.lastPathComponent }
}

/// Announces files that land in ~/Downloads. Watches the folder for writes; no polling while idle.
/// All file access runs on a private queue: ~/Downloads is privacy-protected and the first access
/// blocks until the permission prompt is answered, which must never freeze the island.
final class DownloadsMonitor: ObservableObject {
    var onDownload: ((DownloadInfo) -> Void)?
    /// The last few finished downloads from the past day, newest first (shown on the Home tab).
    @Published private(set) var recent: [URL] = []
    private let recentLimit = 3
    private let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    private let queue = DispatchQueue(label: "notchisland.downloads", qos: .utility)
    private var known: Set<String> = []
    private var pending: [String: (size: Int64, checks: Int)] = [:]
    private var source: DispatchSourceFileSystemObject?
    private var scanWork: DispatchWorkItem?
    private var checkScheduled = false
    private var running = false

    func start() {
        queue.async { [self] in
            guard !running else { return }
            running = true
            known = names()
            seedRecent()
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { NSLog("NotchIsland: cannot watch Downloads"); running = false; return }
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: queue)
            src.setEventHandler { [weak self] in self?.scheduleScan() }
            src.setCancelHandler { close(fd) }
            src.resume()
            source = src
        }
    }

    func stop() {
        queue.async { [self] in
            running = false
            source?.cancel()
            source = nil
            pending.removeAll()
        }
    }

    /// Fill the list from the folder at launch, so recent downloads show up before anything new arrives.
    private func seedRecent() {
        let entries: [(name: String, created: Date)] = known.compactMap { name in
            let attrs = try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path)
            return (attrs?[.creationDate] as? Date).map { (name, $0) }
        }
        let urls = RecentDownloads.pick(entries, limit: recentLimit).map { dir.appendingPathComponent($0) }
        DispatchQueue.main.async { self.recent = urls }
    }

    func forget(_ url: URL) { recent.removeAll { $0 == url } }

    private func names() -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
    }

    private func scheduleScan() {
        scanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        scanWork = work
        queue.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func scan() {
        let current = names()
        for name in current.subtracting(known) where DownloadFilter.isFinished(name: name) {
            pending[name] = (size: -1, checks: 0)
        }
        known = current
        // Drop entries whose file was moved or deleted.
        DispatchQueue.main.async {
            let kept = self.recent.filter { current.contains($0.lastPathComponent) }
            if kept != self.recent { self.recent = kept }
        }
        checkPending()
    }

    /// A file counts as finished once its size has stopped changing for a second (covers curl/wget writing in place).
    private func checkPending() {
        for (name, entry) in pending {
            let url = dir.appendingPathComponent(name)
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { pending[name] = nil; continue }
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let isDirectory = (attrs[.type] as? FileAttributeType) == .typeDirectory
            if (size == entry.size && size > 0) || (isDirectory && entry.checks > 0) {
                pending[name] = nil
                DispatchQueue.main.async {
                    self.recent.removeAll { $0 == url }
                    self.recent.insert(url, at: 0)
                    if self.recent.count > self.recentLimit { self.recent.removeLast(self.recent.count - self.recentLimit) }
                    self.onDownload?(DownloadInfo(url: url))
                }
            } else if entry.checks > 600 {
                pending[name] = nil
            } else {
                pending[name] = (size: size, checks: entry.checks + 1)
            }
        }
        if !pending.isEmpty, !checkScheduled {
            checkScheduled = true
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.checkScheduled = false
                self?.checkPending()
            }
        }
    }
}
