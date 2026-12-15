import XCTest
@testable import NotchCore

final class LyricsTests: XCTestCase {
    let sample = """
    [ar:Drake]
    [ti:Hotline Bling]
    [00:02.12]You used to call me on my
    [00:05.20]You used to, you used to
    [00:09.83][01:30.5]Yeah
    [00:12.55]
    """

    func testParse() {
        let lines = LRC.parse(sample)
        XCTAssertEqual(lines.count, 5)
        XCTAssertEqual(lines[0], LyricLine(time: 2.12, text: "You used to call me on my"))
        XCTAssertEqual(lines[2].text, "Yeah")
        XCTAssertEqual(lines[3].text, "")
        XCTAssertEqual(lines[4].time, 90.5, accuracy: 0.001)
    }

    func testCurrentLine() {
        let lines = LRC.parse(sample)
        XCTAssertNil(LRC.index(in: lines, at: 1))
        XCTAssertEqual(LRC.index(in: lines, at: 2.12), 0)
        XCTAssertEqual(LRC.index(in: lines, at: 7), 1)
        XCTAssertEqual(LRC.index(in: lines, at: 500), 4)
        XCTAssertNil(LRC.index(in: [], at: 3))
    }
}
