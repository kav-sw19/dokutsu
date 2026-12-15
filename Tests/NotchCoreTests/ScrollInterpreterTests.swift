import XCTest
@testable import NotchCore

final class ScrollInterpreterTests: XCTestCase {
    func trackpad(_ dx: Double, _ dy: Double, natural: Bool = true, _ phase: ScrollInput.Phase) -> ScrollInput {
        ScrollInput(dx: dx, dy: dy, precise: true, inverted: natural, phase: phase)
    }

    func testFingersUpRaisesVolumeWithNaturalScrolling() {
        var s = ScrollInterpreter()
        // Natural scrolling: fingers up reports negative deltaY.
        guard case .volume(let d)? = s.handle(trackpad(0, -10, .began)) else { return XCTFail() }
        XCTAssertGreaterThan(d, 0)
    }

    func testFingersUpRaisesVolumeWithoutNaturalScrolling() {
        var s = ScrollInterpreter()
        guard case .volume(let d)? = s.handle(trackpad(0, 10, natural: false, .began)) else { return XCTFail() }
        XCTAssertGreaterThan(d, 0)
    }

    func testSwipeLeftSkipsForwardOncePerGesture() {
        var s = ScrollInterpreter()
        // Natural scrolling: fingers left reports negative deltaX.
        XCTAssertNil(s.handle(trackpad(-20, 1, .began)))
        XCTAssertNil(s.handle(trackpad(-20, 0, .changed)))
        XCTAssertEqual(s.handle(trackpad(-20, 0, .changed)), .next)
        XCTAssertNil(s.handle(trackpad(-40, 0, .changed)))
        XCTAssertNil(s.handle(trackpad(0, 0, .ended)))
        // Momentum after lifting the fingers does nothing.
        XCTAssertNil(s.handle(trackpad(-80, 0, .momentum)))
    }

    func testSwipeRightGoesBack() {
        var s = ScrollInterpreter()
        _ = s.handle(trackpad(30, 0, .began))
        XCTAssertEqual(s.handle(trackpad(30, 0, .changed)), .previous)
    }

    func testAxisLocksForTheGesture() {
        var s = ScrollInterpreter()
        guard case .volume? = s.handle(trackpad(0, -10, .began)) else { return XCTFail() }
        // A sideways drift later in a vertical gesture keeps adjusting volume, never skips.
        if case .next? = s.handle(trackpad(-80, -1, .changed)) { XCTFail("skipped during a volume gesture") }
    }

    func testMouseWheelStepsVolume() {
        var s = ScrollInterpreter()
        let up = ScrollInput(dx: 0, dy: 1, precise: false, inverted: false, phase: .none)
        XCTAssertEqual(s.handle(up), .volume(delta: ScrollInterpreter.lineGain))
        XCTAssertEqual(s.handle(up), .volume(delta: ScrollInterpreter.lineGain))
    }
}
