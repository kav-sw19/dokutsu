import AppKit
import CoreAudio
import NotchCore

/// Built-in display brightness through private DisplayServices.
enum DisplayBrightness {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getFn: GetFn? = handle.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: GetFn.self) }
    private static let setFn: SetFn? = handle.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: SetFn.self) }

    static var builtIn: CGDirectDisplayID? {
        NSScreen.screens.lazy
            .compactMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
            .first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var level: Float? {
        guard let getFn, let display = builtIn else { return nil }
        var value: Float = 0
        return getFn(display, &value) == 0 ? value : nil
    }

    @discardableResult
    static func set(_ value: Float) -> Bool {
        guard let setFn, let display = builtIn else { return false }
        return setFn(display, min(max(value, 0), 1)) == 0
    }
}

/// Swallows the volume and brightness keys and applies them itself, so macOS never shows its own pop-up
/// and only the island does. An event tap for system-defined events only: it runs when one of those keys
/// is pressed and costs nothing otherwise. Needs Accessibility; if that is missing, or the output device
/// has no adjustable volume, the keys pass through to macOS unchanged.
final class MediaKeyInterceptor {
    var handlesVolume: () -> Bool = { false }
    var handlesBrightness: () -> Bool = { false }
    var handlesKeyboardLight: () -> Bool = { false }
    /// Called after every handled press, even at the limits, so the island always responds.
    var onVolume: ((Float, Bool) -> Void)?
    var onBrightness: ((Float) -> Void)?
    var onKeyboardLight: ((Float) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var axObserver: Any?
    private var activationObserver: Any?
    /// Keys whose press went to macOS; their release must go too.
    private var passedThrough: Set<MediaKeyEvent.Key> = []
    private var wanted = false

    private static let feedbackSound = NSSound(contentsOfFile: "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff", byReference: true)

    var isActive: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() {
        wanted = true
        guard tap == nil else { return }
        if !AXIsProcessTrusted() {
            // Try again as soon as Accessibility is granted, without polling: the system broadcasts a change
            // (delivered even though this background app is never active), and switching apps, such as coming
            // back from System Settings, triggers a re-check as a fallback.
            if axObserver == nil {
                DistributedNotificationCenter.default().addObserver(self, selector: #selector(accessibilityMayHaveChanged),
                                                                    name: .init("com.apple.accessibility.api"), object: nil,
                                                                    suspensionBehavior: .deliverImmediately)
                axObserver = true
                activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
                    self?.accessibilityMayHaveChanged()
                }
            }
            return
        }
        if axObserver != nil {
            DistributedNotificationCenter.default().removeObserver(self)
            if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
            axObserver = nil
            activationObserver = nil
        }
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<MediaKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }, userInfo: refcon) else {
            NSLog("Dokutsu: media key tap could not be created")
            return
        }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        NSLog("Dokutsu: media keys taken over; Apple's volume and brightness pop-ups are hidden")
    }

    @objc private func accessibilityMayHaveChanged() {
        // The trust flag updates a moment after the switch is flipped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.wanted, self.tap == nil, AXIsProcessTrusted() else { return }
            NSLog("Dokutsu: Accessibility granted, taking over media keys")
            self.start()
        }
    }

    func stop() {
        wanted = false
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        passedThrough.removeAll()
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8,
              let key = MediaKeyEvent.parse(data1: ns.data1) else { return pass }

        if !key.isDown {
            if passedThrough.remove(key.key) != nil { return pass }
            guard (key.isVolume && handlesVolume()) || (key.isBrightness && handlesBrightness())
                    || (key.isKeyboardLight && handlesKeyboardLight()) else { return pass }
            if key.isVolume && key.key != .mute { playFeedback(shift: ns.modifierFlags.contains(.shift)) }
            return nil
        }

        let flags = ns.modifierFlags.intersection([.shift, .option, .command, .control])
        // Option alone opens Sound or Displays settings; leave that to macOS.
        let handled: Bool
        if flags == .option {
            handled = false
        } else if key.isVolume && handlesVolume() {
            handled = applyVolume(key, fine: flags == [.shift, .option])
        } else if key.isBrightness && handlesBrightness() {
            handled = applyBrightness(key, fine: flags == [.shift, .option])
        } else if key.isKeyboardLight && handlesKeyboardLight() {
            handled = applyKeyboardLight(key, fine: flags == [.shift, .option])
        } else {
            handled = false
        }
        if !handled { passedThrough.insert(key.key); return pass }
        return nil
    }

    private func applyVolume(_ key: MediaKeyEvent, fine: Bool) -> Bool {
        guard let level = SystemVolume.level else { return false }
        var muted = SystemVolume.isMuted
        var target = level
        switch key.key {
        case .mute:
            guard !key.isRepeat else { return true }
            muted.toggle()
            guard SystemVolume.setMuted(muted) else { return false }
        default:
            target = LevelSteps.next(level, up: key.key == .volumeUp, fine: fine)
            guard SystemVolume.set(target) else { return false }
            if muted { SystemVolume.setMuted(false); muted = false }
        }
        onVolume?(target, muted)
        return true
    }

    private func applyBrightness(_ key: MediaKeyEvent, fine: Bool) -> Bool {
        guard let level = DisplayBrightness.level else { return false }
        let target = LevelSteps.next(level, up: key.key == .brightnessUp, fine: fine)
        guard DisplayBrightness.set(target) else { return false }
        onBrightness?(target)
        return true
    }

    private func applyKeyboardLight(_ key: MediaKeyEvent, fine: Bool) -> Bool {
        let light = KeyboardBacklight.shared
        if key.key == .keyboardLightToggle {
            guard !key.isRepeat, let target = light.toggle() else { return key.isRepeat }
            onKeyboardLight?(target)
            return true
        }
        guard let level = light.level else { return false }
        let target = LevelSteps.next(level, up: key.key == .keyboardLightUp, fine: fine)
        guard light.set(target) else { return false }
        onKeyboardLight?(target)
        return true
    }

    /// The system's "Play feedback when volume is changed" setting; Shift flips it, as in macOS.
    private func playFeedback(shift: Bool) {
        let enabled = (UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.sound.beep.feedback"] as? Int ?? 0) == 1
        guard enabled != shift, let sound = Self.feedbackSound else { return }
        sound.stop()
        sound.play()
    }
}
