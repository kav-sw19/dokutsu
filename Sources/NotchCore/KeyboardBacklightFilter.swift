import Foundation

/// CoreBrightness reports levels, not their cause. A step-sized change can be automatic too.
public struct KeyboardBacklightFilter {
    private var previous: Float?
    private var pendingKeyTime: TimeInterval?

    public init(initialLevel: Float?) { previous = initialLevel }

    /// Only needed for keys that pass through to macOS. Intercepted keys give feedback directly.
    public mutating func observe(_ event: MediaKeyEvent, at time: TimeInterval) {
        guard event.isKeyboardLight, event.isDown else { return }
        pendingKeyTime = time
    }

    public mutating func shouldShow(_ level: Float, at time: TimeInterval,
                                    sliderInUse: @autoclosure () -> Bool) -> Bool {
        guard (0...1).contains(level), level != previous else { return false }
        // Even a silent automatic adjustment becomes the baseline for the next manual one.
        previous = level
        if let press = pendingKeyTime {
            pendingKeyTime = nil
            if (0...0.4).contains(time - press) { return true }
        }
        return sliderInUse()
    }
}
