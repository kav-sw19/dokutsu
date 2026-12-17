import AppKit
import Combine
import NotchCore
import SwiftUI

final class IslandPanel: NSPanel {
    /// True while a tab with a text field is open; the panel never activates the app either way.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Owns the transparent panel at the top of the screen and decides when it takes mouse events.
final class IslandPanelController {
    private let panel: IslandPanel
    private let state: AppState
    private var model: IslandModel { state.model }
    private var geometry = NotchGeometry.current()
    private var monitors: [Any] = []
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?
    private var dragPoll: Timer?
    private var scroll = ScrollInterpreter()
    private var hideObserver: AnyCancellable?
    private var keyObserver: AnyCancellable?
    /// Opened with the keyboard shortcut: the island takes key focus so Esc and the arrow keys work.
    private var keyboardOpen = false

    static let canvas = CGSize(width: 760, height: 440)

    init(state: AppState) {
        self.state = state
        panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.acceptsMouseMovedEvents = true
        layout()
        panel.orderFrontRegardless()
        // Optionally leave the island out of screenshots, recordings and screen sharing.
        hideObserver = state.settings.$hideFromCapture.sink { [weak self] hide in
            self?.panel.sharingType = hide ? .none : .readOnly
        }
        // Keyboard focus only while a text tab is open; give it back as soon as the island closes.
        keyObserver = Publishers.CombineLatest(state.model.$expanded, state.model.$tab).sink { [weak self] expanded, tab in
            guard let self else { return }
            if !expanded { self.keyboardOpen = false }
            self.panel.allowsKey = expanded && (tab.wantsKeyboard || self.keyboardOpen)
            if self.panel.allowsKey { self.panel.makeKey() }
            else if self.panel.isKeyWindow { self.panel.resignKey() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            if UserDefaults.standard.bool(forKey: "debugHooks") { NSLog("Dokutsu: panel resigned key; front=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?") key=\(NSApp.keyWindow?.title ?? "none")") }
            guard let self, !self.model.hovering, self.model.expanded, !self.model.heldOpen else { return }
            self.model.expanded = false
            self.model.tab = .home
        }

        // While the island has key focus: Esc closes it, ← and → move between tabs (not while typing in a field).
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            guard let self, self.panel.isKeyWindow, self.model.expanded else { return e }
            let typing = self.panel.firstResponder is NSTextView
            switch Int(e.keyCode) {
            case 53: // Esc
                self.close()
                return nil
            case 123, 124: // ← →
                guard !typing else { return e }
                let tabs = IslandTab.enabled(self.state.settings)
                guard let i = tabs.firstIndex(of: self.model.tab) else { return e }
                self.model.tab = tabs[(i + (e.keyCode == 124 ? 1 : tabs.count - 1)) % tabs.count]
                return nil
            default:
                return e
            }
        }) { monitors.append(m) }

        let moved: (NSEvent) -> Void = { [weak self] _ in self?.mouseMoved() }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: moved) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { moved($0); return $0 }) { monitors.append(m) }
        // Scroll events reach the panel only while the pointer is over the island.
        if let m = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] e in
            guard let self, self.state.settings.scrollGestures, self.model.hovering else { return e }
            self.handleScroll(e)
            return nil
        }) { monitors.append(m) }
        // While a file is dragged from another app we do not get move events, so poll the pointer while the button is down.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp], handler: { [weak self] e in
            e.type == .leftMouseDown ? self?.startDragPoll() : self?.stopDragPoll()
        }) { monitors.append(m) }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.geometry = NotchGeometry.current()
            self?.layout()
        }
    }

    /// The keyboard shortcut: open the island with key focus, or close it.
    func toggleFromKeyboard() {
        if model.expanded { close(); return }
        keyboardOpen = true
        model.expanded = true
        panel.ignoresMouseEvents = false
        panel.allowsKey = true
        panel.makeKeyAndOrderFront(nil)
        if UserDefaults.standard.bool(forKey: "debugHooks") { NSLog("Dokutsu: keyboard open, key=\(panel.isKeyWindow)") }
    }

    private func close() {
        keyboardOpen = false
        model.expanded = false
        model.tab = .home
        if panel.isKeyWindow { panel.resignKey() }
    }

    private func layout() {
        let screen = geometry.screen.frame
        let size = Self.canvas
        panel.setFrame(CGRect(x: screen.midX - size.width / 2, y: screen.maxY - size.height, width: size.width, height: size.height), display: true)
        let root = IslandView(state: state, geometry: geometry)
            .frame(width: size.width, height: size.height, alignment: .top)
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
    }

    private func handleScroll(_ e: NSEvent) {
        let phase: ScrollInput.Phase =
            !e.momentumPhase.isEmpty ? .momentum :
            e.phase.contains(.began) || e.phase.contains(.mayBegin) ? .began :
            e.phase.contains(.ended) || e.phase.contains(.cancelled) ? .ended :
            e.phase.contains(.changed) ? .changed : .none
        let input = ScrollInput(dx: e.scrollingDeltaX, dy: e.scrollingDeltaY, precise: e.hasPreciseScrollingDeltas,
                                inverted: e.isDirectionInvertedFromDevice, phase: phase)
        let action = scroll.handle(input)
        if UserDefaults.standard.bool(forKey: "debugHooks"), let action { NSLog("Dokutsu: scroll action \(action)") }
        if UserDefaults.standard.bool(forKey: "dryRunGestures"), action == .next || action == .previous { return }
        switch action {
        case .volume(let delta):
            guard let current = SystemVolume.level else { return }
            let target = min(max(current + Float(delta), 0), 1)
            guard SystemVolume.set(target) else { return }
            if (target == 0 || target == 1) && target != current { Self.haptic() }
            if model.expanded { model.showLevelFeedback(symbol: Symbols.speaker(target, false), level: target) }
            else if !state.settings.showVolumeHUD { model.show(.volume(level: target, muted: false)) }
        case .next where state.nowPlaying.hasMedia:
            state.nowPlaying.send(.next)
            Self.haptic()
        case .previous where state.nowPlaying.hasMedia:
            state.nowPlaying.send(.previous)
            Self.haptic()
        default:
            break
        }
    }

    private static func haptic() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func startDragPoll() {
        dragPoll?.invalidate()
        dragPoll = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            if NSEvent.pressedMouseButtons & 1 == 0 { self.stopDragPoll(); self.mouseMoved(); return }
            self.mouseMoved()
        }
    }

    private func stopDragPoll() {
        dragPoll?.invalidate()
        dragPoll = nil
    }

    /// The island's current rectangle in screen coordinates. The idle notch counts as a target for file drops.
    private var islandRect: CGRect {
        let screen = geometry.screen.frame
        var s = model.islandSize
        if !model.islandVisible { s = geometry.notchSize }
        return CGRect(x: screen.midX - s.width / 2, y: screen.maxY - s.height, width: s.width, height: s.height)
    }

    private func mouseMoved() {
        let point = NSEvent.mouseLocation
        let dragging = dragPoll != nil
        let interactive = model.islandVisible || (dragging && state.settings.shelfEnabled)
        let inside = interactive && islandRect.insetBy(dx: -4, dy: -4).contains(point)
        panel.ignoresMouseEvents = !inside
        guard inside != model.hovering else { return }
        model.hovering = inside
        if inside {
            collapseWork?.cancel()
            // In full screen the pointer goes to the top edge to reveal the menu bar; don't open on that.
            // Don't open on hover while something under the pointer needs a click (a screenshot, a drive, an approval).
            let approvalShowing = !state.inbox.approvals.isEmpty && state.settings.agentApprovals
            // A pop-up that won't open into the island stays up while the pointer is on it.
            if !state.settings.expandOnHover || model.activity?.holdsHover == true || approvalShowing { model.pauseHide() }
            guard state.settings.expandOnHover, !dragging, !model.quiet, model.activity?.holdsHover != true,
                  !approvalShowing else { return }
            let work = DispatchWorkItem { [weak self] in self?.model.expanded = true }
            expandWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + state.settings.hoverDelay, execute: work)
        } else {
            expandWork?.cancel()
            model.resumeHide()
            let work = DispatchWorkItem { [weak self] in
                // Typing in Notes: stay open until the island loses focus or Esc is pressed.
                guard let self, !self.model.hovering, !self.panel.isKeyWindow, !self.model.heldOpen else { return }
                self.model.expanded = false
                self.model.tab = .home
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }
}
