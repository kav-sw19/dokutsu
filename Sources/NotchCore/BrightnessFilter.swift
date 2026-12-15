import Foundation

public enum BrightnessFilter {
    /// True when a brightness change looks like a brightness-key press rather than auto-brightness,
    /// idle dimming or a battery dim. Keys move to the next step on Apple's grid (16 steps, or 64 with
    /// Shift+Option) from wherever the level was; the automatic changes land on arbitrary values.
    public static func looksLikeKeyPress(from old: Float, to new: Float) -> Bool {
        guard old != new else { return false }
        let tolerance: Float = 0.002
        for fine in [false, true] {
            for up in [true, false] {
                if abs(LevelSteps.next(old, up: up, fine: fine) - new) < tolerance { return true }
            }
        }
        return false
    }
}
