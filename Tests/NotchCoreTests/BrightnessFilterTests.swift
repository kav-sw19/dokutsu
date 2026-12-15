import XCTest
@testable import NotchCore

final class BrightnessFilterTests: XCTestCase {
    func testKeyStepsCount() {
        XCTAssertTrue(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.5625))      // up one step
        XCTAssertTrue(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.4375))      // down one step
        XCTAssertTrue(BrightnessFilter.looksLikeKeyPress(from: 0.4123, to: 0.4375))   // up from an auto-adjusted level snaps to the grid
        XCTAssertTrue(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.515625))    // Shift+Option fine step
        XCTAssertTrue(BrightnessFilter.looksLikeKeyPress(from: 0.03, to: 0))          // down to off
    }

    func testAutomaticChangesAreIgnored() {
        XCTAssertFalse(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.44))       // auto-brightness drift
        XCTAssertFalse(BrightnessFilter.looksLikeKeyPress(from: 0.5625, to: 0.281))   // idle dim to about half
        XCTAssertFalse(BrightnessFilter.looksLikeKeyPress(from: 0.281, to: 0.5625))   // and back from the dim
        XCTAssertFalse(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.5))
        XCTAssertFalse(BrightnessFilter.looksLikeKeyPress(from: 0.5, to: 0.75))       // several steps at once
    }
}
