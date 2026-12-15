import AppKit
import NotchCore

struct ClipItem: Identifiable, Equatable {
    enum Content {
        case text(String)
        case link(URL)
        case image(NSImage)
        case files([URL])
    }

    var id = UUID()
    let content: Content
    let date: Date
    let sourceIcon: NSImage?
    var pinned = false

    var smart: ClipSmart {
        if case .text(let s) = content { return ClipSmart.classify(s) }
        return .none
    }

    /// Text or link, the only kinds that can be saved as a pin.
    var savedText: String? {
        switch content {
        case .text(let s): s
        case .link(let u): u.absoluteString
        default: nil
        }
    }

    static func == (a: ClipItem, b: ClipItem) -> Bool { a.id == b.id }

    var preview: String {
        switch content {
        case .text(let s): ClipText.preview(s)
        case .link(let u): u.host.map { $0 + u.path } ?? u.absoluteString
        case .image(let i): "Image \(Int(i.size.width))×\(Int(i.size.height))"
        case .files(let urls): urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) files"
        }
    }

    var symbol: String {
        switch content {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .files: "doc"
        }
    }
}

/// Recent clipboard items, kept in memory only. macOS has no change notification for the pasteboard,
/// so this checks its change counter once a second (with tolerance so the system can batch wakeups).
final class ClipboardMonitor: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    var onCopy: ((ClipItem) -> Void)?
    private let pasteboard = NSPasteboard.general
    private var lastChange = NSPasteboard.general.changeCount
    private var ownChange: Int?
    private var timer: Timer?
    private let limit = 20
    private let pinsKey = "pinnedClips"

    var pinned: [ClipItem] { items.filter(\.pinned) }
    var recent: [ClipItem] { items.filter { !$0.pinned } }

    /// Pins are the one thing kept between launches (only text and links, and only because you pinned them).
    init() {
        items = (UserDefaults.standard.stringArray(forKey: pinsKey) ?? []).map { text in
            ClipItem(content: ClipText.link(in: text).map { .link($0) } ?? .text(text), date: Date(), sourceIcon: nil, pinned: true)
        }
    }

    func togglePin(_ item: ClipItem) {
        guard let i = items.firstIndex(of: item) else { return }
        items[i].pinned.toggle()
        // Pinned first, newest pin on top; the rest keep their order.
        let moved = items.remove(at: i)
        if moved.pinned { items.insert(moved, at: 0) } else { items.insert(moved, at: pinned.count) }
        savePins()
    }

    private func savePins() {
        UserDefaults.standard.set(pinned.compactMap(\.savedText), forKey: pinsKey)
    }

    func start() {
        guard timer == nil else { return }
        lastChange = pasteboard.changeCount
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.check() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        items = pinned
    }

    /// Put an item back on the clipboard and move it to the top.
    func copy(_ item: ClipItem) {
        pasteboard.clearContents()
        switch item.content {
        case .text(let s): pasteboard.setString(s, forType: .string)
        case .link(let u): pasteboard.writeObjects([u as NSURL]); pasteboard.setString(u.absoluteString, forType: .string)
        case .image(let i): pasteboard.writeObjects([i])
        case .files(let urls): pasteboard.writeObjects(urls as [NSURL])
        }
        ownChange = pasteboard.changeCount
        // A pin stays put; a recent item moves to the top of the recent list.
        guard !item.pinned else { return }
        items.removeAll { $0 == item }
        items.insert(ClipItem(content: item.content, date: Date(), sourceIcon: item.sourceIcon), at: pinned.count)
    }

    func remove(_ item: ClipItem) {
        items.removeAll { $0 == item }
        if item.pinned { savePins() }
    }

    /// Clears the recent items; pins survive.
    func clear() { items = pinned }

    /// Something NotchIsland itself copies (the colour picker): written here so it isn't mistaken
    /// for a copy from whichever app happens to be in front.
    func recordOwn(text: String, sourceIcon: NSImage?) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        ownChange = pasteboard.changeCount
        lastChange = pasteboard.changeCount
        guard timer != nil else { return } // clipboard history is off: just copy
        items.insert(ClipItem(content: .text(text), date: Date(), sourceIcon: sourceIcon), at: pinned.count)
        let overflow = recent.count - limit
        if overflow > 0 { items.removeLast(overflow) }
    }

    /// The app that made the copy. macOS doesn't record it, so use the app's own tag when it sets one
    /// (org.nspasteboard.source, a bundle id) and otherwise the app in front when the change was seen.
    private func sourceIcon() -> NSImage? {
        if let id = pasteboard.string(forType: NSPasteboard.PasteboardType("org.nspasteboard.source")), !id.isEmpty,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.frontmostApplication?.icon
    }

    private func check() {
        let change = pasteboard.changeCount
        guard change != lastChange else { return }
        lastChange = change
        if change == ownChange { return }
        let types = pasteboard.types?.map(\.rawValue) ?? []
        if ClipText.isSensitive(types: types) { return }
        guard let content = read() else { return }
        let item = ClipItem(content: content, date: Date(), sourceIcon: sourceIcon())
        // Copying the same text twice should not fill the list.
        if case .text(let new) = content, let first = recent.first, case .text(let old) = first.content, old == new { return }
        items.insert(item, at: pinned.count)
        // The cap counts recent items only, so pins are never pushed out.
        let overflow = recent.count - limit
        if overflow > 0 { items.removeLast(overflow) }
        onCopy?(item)
    }

    private func read() -> ClipItem.Content? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return .files(urls)
        }
        if let image = NSImage(pasteboard: pasteboard), pasteboard.availableType(from: [.png, .tiff]) != nil,
           pasteboard.string(forType: .string) == nil {
            return .image(image)
        }
        if let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let url = ClipText.link(in: text) { return .link(url) }
            return .text(text)
        }
        return nil
    }
}
