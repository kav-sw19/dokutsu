import XCTest
@testable import NotchCore

final class MediaKeysTests: XCTestCase {
    func data1(_ key: Int, down: Bool, repeating: Bool = false) -> Int {
        (key << 16) | ((down ? 0x0A : 0x0B) << 8) | (repeating ? 1 : 0)
    }

    func testParsesVolumeAndBrightnessKeys() {
        XCTAssertEqual(MediaKeyEvent.parse(data1: data1(0, down: true)), MediaKeyEvent(key: .volumeUp, isDown: true, isRepeat: false))
        XCTAssertEqual(MediaKeyEvent.parse(data1: data1(1, down: false)), MediaKeyEvent(key: .volumeDown, isDown: false, isRepeat: false))
        XCTAssertEqual(MediaKeyEvent.parse(data1: data1(3, down: true, repeating: true)), MediaKeyEvent(key: .brightnessDown, isDown: true, isRepeat: true))
        XCTAssertEqual(MediaKeyEvent.parse(data1: data1(7, down: true))?.key, .mute)
    }

    func testIgnoresOtherKeys() {
        XCTAssertNil(MediaKeyEvent.parse(data1: data1(16, down: true))) // play/pause
        XCTAssertNil(MediaKeyEvent.parse(data1: data1(19, down: true))) // next track
        XCTAssertNil(MediaKeyEvent.parse(data1: 0))                       // no key state
    }

    func testStepsSnapToTheGridLikeTheSystem() {
        XCTAssertEqual(LevelSteps.next(0.5, up: true, fine: false), 0.5625)
        XCTAssertEqual(LevelSteps.next(0.38, up: true, fine: false), 0.4375)  // off-grid snaps up to the next step
        XCTAssertEqual(LevelSteps.next(0.38, up: false, fine: false), 0.375)  // and down to the previous one
        XCTAssertEqual(LevelSteps.next(0.5, up: true, fine: true), 0.515625)
    }

    func testStepsClamp() {
        XCTAssertEqual(LevelSteps.next(1, up: true, fine: false), 1)
        XCTAssertEqual(LevelSteps.next(0, up: false, fine: false), 0)
        XCTAssertEqual(LevelSteps.next(0.03, up: false, fine: false), 0)
    }
}

final class KeyboardLightKeyTests: XCTestCase {
    func testBacklightKeysParse() {
        // data1 = key code << 16 | state << 8 (0x0A down, 0x0B up)
        let up = MediaKeyEvent.parse(data1: (21 << 16) | (0x0A << 8))
        XCTAssertEqual(up?.key, .keyboardLightUp)
        XCTAssertTrue(up?.isKeyboardLight == true)
        XCTAssertFalse(up?.isBrightness == true)
        XCTAssertEqual(MediaKeyEvent.parse(data1: (22 << 16) | (0x0B << 8))?.isDown, false)
        XCTAssertEqual(MediaKeyEvent.parse(data1: (23 << 16) | (0x0A << 8))?.key, .keyboardLightToggle)
        XCTAssertNil(MediaKeyEvent.parse(data1: (16 << 16) | (0x0A << 8))) // play/pause stays with macOS
    }
}
