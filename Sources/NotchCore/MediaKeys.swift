import Foundation

/// Volume and brightness keys, as delivered in NX_SYSDEFINED "aux control button" events (subtype 8).
public struct MediaKeyEvent: Equatable {
    public enum Key: Int {
        case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
        // Keyboard backlight keys on MacBooks that have them (NX_KEYTYPE_ILLUMINATION_*).
        case keyboardLightUp = 21, keyboardLightDown = 22, keyboardLightToggle = 23
    }

    public var key: Key
    public var isDown: Bool
    public var isRepeat: Bool

    public init(key: Key, isDown: Bool, isRepeat: Bool) {
        self.key = key
        self.isDown = isDown
        self.isRepeat = isRepeat
    }

    /// Decodes NSEvent.data1 of a subtype-8 system-defined event. Other keys (play, next…) give nil.
    public static func parse(data1: Int) -> MediaKeyEvent? {
        let code = (data1 & 0xFFFF_0000) >> 16
        let flags = data1 & 0xFFFF
        guard let key = Key(rawValue: code) else { return nil }
        let state = (flags & 0xFF00) >> 8
        guard state == 0x0A || state == 0x0B else { return nil } // 0x0A down, 0x0B up
        return MediaKeyEvent(key: key, isDown: state == 0x0A, isRepeat: flags & 0x1 == 1)
    }

    public var isVolume: Bool { key == .volumeUp || key == .volumeDown || key == .mute }
    public var isBrightness: Bool { key == .brightnessUp || key == .brightnessDown }
    public var isKeyboardLight: Bool { key == .keyboardLightUp || key == .keyboardLightDown || key == .keyboardLightToggle }
}

public enum LevelSteps {
    /// Apple's steps: 16 per full range, or 64 with Shift+Option. Values snap to the step grid like the system does.
    public static func next(_ value: Float, up: Bool, fine: Bool) -> Float {
        let steps: Float = fine ? 64 : 16
        let position = value * steps
        let target = up ? (position + 0.001).rounded(.down) + 1 : (position - 0.001).rounded(.up) - 1
        return min(max(target / steps, 0), 1)
    }
}
