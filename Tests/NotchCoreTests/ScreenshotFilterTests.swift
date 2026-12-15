import XCTest
@testable import NotchCore

final class ScreenshotFilterTests: XCTestCase {
    func testNames() {
        XCTAssertTrue(ScreenshotFilter.looksLikeScreenshot(name: "Screenshot 2026-12-15 at 14.45.43.png"))
        XCTAssertTrue(ScreenshotFilter.looksLikeScreenshot(name: "Screen Recording 2026-12-15 at 14.45.43.mov"))
        XCTAssertFalse(ScreenshotFilter.looksLikeScreenshot(name: "holiday.png"))
        XCTAssertFalse(ScreenshotFilter.looksLikeScreenshot(name: ".Screenshot 2026-12-15 at 14.45.43.png"))
        XCTAssertFalse(ScreenshotFilter.looksLikeScreenshot(name: "Screenshot notes.txt"))
    }

    func testFolder() {
        let home = URL(fileURLWithPath: "/Users/kav")
        XCTAssertEqual(ScreenshotFilter.folder(setting: nil, home: home).path, "/Users/kav/Desktop")
        XCTAssertEqual(ScreenshotFilter.folder(setting: "~/Pictures/Shots", home: home).path, "/Users/kav/Pictures/Shots")
        XCTAssertEqual(ScreenshotFilter.folder(setting: "/tmp/shots", home: home).path, "/tmp/shots")
    }
}
