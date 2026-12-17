import AppKit

/// Black rounded masks on the bottom corners of the built-in display so they match the top.
final class ScreenCorners {
    private var windows: [NSWindow] = []
    private var enabled = false
    var radius: CGFloat = 10

    init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.enabled else { return }
            self.rebuild()
        }
    }

    func setEnabled(_ on: Bool) {
        enabled = on
        rebuild()
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        guard enabled else { return }
        let screens = NSScreen.screens.filter { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
        for screen in screens {
            let f = screen.frame
            for corner in [Corner.bottomLeft, .bottomRight] {
                let origin = corner == .bottomLeft ? CGPoint(x: f.minX, y: f.minY) : CGPoint(x: f.maxX - radius, y: f.minY)
                let w = NSWindow(contentRect: CGRect(origin: origin, size: CGSize(width: radius, height: radius)),
                                 styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false
                w.ignoresMouseEvents = true
                w.level = .screenSaver
                w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
                w.contentView = CornerView(corner: corner)
                w.orderFrontRegardless()
                windows.append(w)
            }
        }
    }

    enum Corner { case bottomLeft, bottomRight }

    final class CornerView: NSView {
        let corner: Corner
        init(corner: Corner) { self.corner = corner; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }

        override func draw(_ dirtyRect: NSRect) {
            let r = bounds.width
            let path = NSBezierPath(rect: bounds)
            let center = corner == .bottomLeft ? CGPoint(x: r, y: r) : CGPoint(x: 0, y: r)
            path.append(NSBezierPath(ovalIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)))
            path.windingRule = .evenOdd
            NSColor.black.setFill()
            path.fill()
        }
    }
}
