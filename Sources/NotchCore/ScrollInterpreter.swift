import Foundation

public struct ScrollInput {
    public enum Phase { case none, began, changed, ended, momentum }

    /// AppKit's scrollingDeltaX/Y.
    public var dx: Double
    public var dy: Double
    /// Trackpad or Magic Mouse (points) rather than a wheel (lines).
    public var precise: Bool
    /// NSEvent.isDirectionInvertedFromDevice, true with natural scrolling.
    public var inverted: Bool
    public var phase: Phase

    public init(dx: Double, dy: Double, precise: Bool, inverted: Bool, phase: Phase) {
        self.dx = dx
        self.dy = dy
        self.precise = precise
        self.inverted = inverted
        self.phase = phase
    }
}

public enum ScrollAction: Equatable {
    case volume(delta: Double)
    case next
    case previous
}

/// Turns scroll events over the island into volume changes (vertical) and track skips (horizontal swipe).
/// Directions follow the fingers, whatever the natural-scrolling setting: fingers up raises the volume,
/// fingers left skips forward as on iPhone.
public struct ScrollInterpreter {
    enum Axis { case vertical, horizontal }

    private var axis: Axis?
    private var travelLeft: Double = 0
    private var fired = false

    /// Points of horizontal travel before a swipe counts.
    public static let swipeThreshold: Double = 50
    /// Volume per point of trackpad travel and per wheel line.
    public static let pointGain: Double = 0.004
    public static let lineGain: Double = 0.04

    public init() {}

    public mutating func handle(_ e: ScrollInput) -> ScrollAction? {
        if e.phase == .momentum { return nil } // only the fingers' own movement counts
        if e.phase == .began { reset() }
        defer { if e.phase == .ended { reset() } }

        // Finger direction: natural scrolling reports content movement, which is the opposite sign.
        let fingersUp = e.inverted ? -e.dy : e.dy
        let fingersLeft = e.inverted ? -e.dx : e.dx

        if axis == nil {
            if e.precise && abs(e.dx) > abs(e.dy) * 1.5 { axis = .horizontal }
            else if e.dy != 0 { axis = .vertical }
            else { return nil }
        }
        // A mouse wheel has no gesture phases, so its axis is decided per event.
        let wheel = e.phase == .none && !e.precise
        defer { if wheel { axis = nil } }

        switch axis {
        case .vertical:
            let gain = e.precise ? Self.pointGain : Self.lineGain
            return fingersUp == 0 ? nil : .volume(delta: fingersUp * gain)
        case .horizontal:
            travelLeft += fingersLeft
            guard !fired, abs(travelLeft) >= Self.swipeThreshold else { return nil }
            fired = true
            return travelLeft > 0 ? .next : .previous
        case nil:
            return nil
        }
    }

    private mutating func reset() {
        axis = nil
        travelLeft = 0
        fired = false
    }
}
