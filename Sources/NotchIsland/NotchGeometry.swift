import AppKit

/// Where the island sits: the built-in screen's notch, or a virtual one on a notchless screen.
struct NotchGeometry {
    let screen: NSScreen
    let hasNotch: Bool
    /// Size of the physical notch (or of the virtual island when there is none).
    let notchSize: CGSize

    static func current() -> NotchGeometry {
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        let top = screen.safeAreaInsets.top
        if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return NotchGeometry(screen: screen, hasNotch: true, notchSize: CGSize(width: width, height: top))
        }
        let menuBar = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
        return NotchGeometry(screen: screen, hasNotch: false, notchSize: CGSize(width: 190, height: menuBar))
    }
}
