import AppKit

/// Whether the island's screen is showing a full-screen app (a movie, a game, a full-screen editor).
/// Checked only when the Space, the frontmost app or the screens change; nothing runs in between.
final class FullscreenMonitor: ObservableObject {
    @Published private(set) var isFullscreen = false
    private var observers: [Any] = []
    private var pending: [DispatchWorkItem] = []

    private typealias ConnFn = @convention(c) () -> Int32
    private typealias CopySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let connection: ConnFn? = skyLight.flatMap { dlsym($0, "SLSMainConnectionID") }.map { unsafeBitCast($0, to: ConnFn.self) }
    private static let copySpaces: CopySpacesFn? = skyLight.flatMap { dlsym($0, "SLSCopyManagedDisplaySpaces") }.map { unsafeBitCast($0, to: CopySpacesFn.self) }

    func start() {
        guard observers.isEmpty else { return }
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.scheduleCheck() })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleCheck()
        })
        check()
    }

    func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        isFullscreen = false
    }

    /// Check now and again once the Space-switch animation has finished.
    private func scheduleCheck() {
        pending.forEach { $0.cancel() }
        pending = [0.05, 0.7].map { delay in
            let work = DispatchWorkItem { [weak self] in self?.check() }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    private func check() {
        let screen = NotchGeometry.current().screen
        guard let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return }
        let now = Self.currentSpaceIsFullscreen(display: display) || Self.frontAppCoversDisplay(display)
        if now != isFullscreen { isFullscreen = now }
    }

    /// The window server marks a full-screen app's Space as type 4 (a desktop is type 0).
    private static func currentSpaceIsFullscreen(display: CGDirectDisplayID) -> Bool {
        guard let connection, let copySpaces, let spaces = copySpaces(connection())?.takeRetainedValue() as? [[String: Any]] else { return false }
        let uuid = CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        // With "Displays have separate Spaces" off there is a single entry named "Main".
        let entry = spaces.first { ($0["Display Identifier"] as? String) == uuid } ?? spaces.first { ($0["Display Identifier"] as? String) == "Main" }
        let current = entry?["Current Space"] as? [String: Any]
        return (current?["type"] as? Int) == 4
    }

    /// Games that draw a borderless full-screen window without their own Space. A maximised window never
    /// covers the menu bar, so only a window over the whole display counts. Uses window bounds only (no names).
    private static func frontAppCoversDisplay(_ display: CGDirectDisplayID) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let bounds = CGDisplayBounds(display)
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            return abs(r.minX - bounds.minX) < 1 && abs(r.minY - bounds.minY) < 1
                && r.width >= bounds.width - 1 && r.height >= bounds.height - 1
        }
    }
}
