import Foundation

/// The built-in keyboard's backlight, through CoreBrightness's KeyboardBrightnessClient (what Control Centre
/// uses). Changes arrive as notifications, so nothing is polled. Every call is looked up at run time: if Apple
/// changes the private API, the keyboard pop-up simply stays off.
final class KeyboardBacklight {
    static let shared = KeyboardBacklight()

    /// The slider value changed (Control Centre, backlight keys, or us), 0...1.
    var onChange: ((Float) -> Void)?

    private let client: NSObject?
    private let keyboard: UInt64?
    private var registered = false
    /// Ignore the echo of our own change from the keys.
    private var ownChangeUntil = Date.distantPast
    private var lastOn: Float = 0.5

    private typealias GetF = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetF = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias Register = @convention(c) (AnyObject, Selector, NSArray, UInt64, @escaping @convention(block) (AnyObject?, AnyObject?) -> Void) -> Void

    private init() {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            client = nil; keyboard = nil; return
        }
        let c = cls.init()
        client = c
        let ids = c.responds(to: NSSelectorFromString("copyKeyboardBacklightIDs"))
            ? c.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber] : nil
        keyboard = ids?.first?.uint64Value
    }

    var isAvailable: Bool { client != nil && keyboard != nil }

    var level: Float? {
        let sel = NSSelectorFromString("brightnessForKeyboard:")
        guard let client, let keyboard, client.responds(to: sel) else { return nil }
        return unsafeBitCast(client.method(for: sel), to: GetF.self)(client, sel, keyboard)
    }

    @discardableResult
    func set(_ value: Float) -> Bool {
        let sel = NSSelectorFromString("setBrightness:forKeyboard:")
        guard let client, let keyboard, client.responds(to: sel) else { return false }
        if value > 0 { lastOn = value }
        ownChangeUntil = Date().addingTimeInterval(0.4)
        return unsafeBitCast(client.method(for: sel), to: SetF.self)(client, sel, min(max(value, 0), 1), keyboard)
    }

    /// The backlight key with the light symbol on older MacBooks: off, or back to where it was.
    func toggle() -> Float? {
        guard let current = level else { return nil }
        let target: Float = current > 0 ? 0 : lastOn
        if current > 0 { lastOn = current }
        return set(target) ? target : nil
    }

    /// Starts listening for changes. Once registered it stays registered (the client can't be told to stop
    /// for one key only), and `onChange` decides whether to show anything.
    func start() {
        let sel = NSSelectorFromString("registerNotificationForKeys:keyboardID:block:")
        guard !registered, let client, let keyboard, client.responds(to: sel) else { return }
        registered = true
        let register = unsafeBitCast(client.method(for: sel), to: Register.self)
        register(client, sel, ["KeyboardBacklightBrightness"] as NSArray, keyboard) { [weak self] key, value in
            guard let self, (key as? String) == "KeyboardBacklightBrightness", let n = value as? NSNumber else { return }
            DispatchQueue.main.async {
                guard Date() > self.ownChangeUntil else { return }
                self.onChange?(n.floatValue)
            }
        }
    }
}
