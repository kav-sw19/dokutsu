import XCTest
@testable import NotchCore

final class KeyboardBacklightFilterTests: XCTestCase {
    func testAutomaticDimmingAndWakeNeverInterruptMusic() {
        var filter = KeyboardBacklightFilter(initialLevel: 0.5)
        for level: Float in [0.5, 0.4375, 0.2, 0, 0, 0.5, 0.5625, 0.52] {
            XCTAssertFalse(filter.shouldShow(level, at: 10, sliderInUse: false))
        }
        XCTAssertFalse(filter.shouldShow(0.52, at: 11, sliderInUse: true))
        XCTAssertTrue(filter.shouldShow(0.5, at: 11.1, sliderInUse: true))
        XCTAssertTrue(filter.shouldShow(0, at: 11.2, sliderInUse: true))
        XCTAssertFalse(filter.shouldShow(0, at: 11.3, sliderInUse: true))
    }

    func testSystemKeyAllowsOnePromptChangeOnly() {
        var filter = KeyboardBacklightFilter(initialLevel: nil)
        filter.observe(.init(key: .keyboardLightUp, isDown: true, isRepeat: false), at: 1)
        XCTAssertTrue(filter.shouldShow(0.4, at: 1.1, sliderInUse: false))
        XCTAssertFalse(filter.shouldShow(0.5, at: 1.2, sliderInUse: false))
        filter.observe(.init(key: .keyboardLightDown, isDown: true, isRepeat: true), at: 2)
        XCTAssertTrue(filter.shouldShow(0.45, at: 2.1, sliderInUse: false))
        filter.observe(.init(key: .keyboardLightToggle, isDown: true, isRepeat: false), at: 3)
        XCTAssertFalse(filter.shouldShow(0, at: 4, sliderInUse: false))
    }

    func testUnrelatedKeysAndKeyUpDoNotInvitePopups() {
        var filter = KeyboardBacklightFilter(initialLevel: nil)
        filter.observe(.init(key: .brightnessUp, isDown: true, isRepeat: false), at: 5)
        filter.observe(.init(key: .keyboardLightDown, isDown: false, isRepeat: false), at: 5)
        XCTAssertFalse(filter.shouldShow(0.3, at: 5.1, sliderInUse: false))
        XCTAssertFalse(filter.shouldShow(.nan, at: 5.2, sliderInUse: true))
    }
}
