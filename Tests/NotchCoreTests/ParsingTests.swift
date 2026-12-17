import XCTest
@testable import NotchCore

final class FormatTests: XCTestCase {
    func testClock() {
        XCTAssertEqual(Format.clock(5), "0:05")
        XCTAssertEqual(Format.clock(299.9), "4:59")
        XCTAssertEqual(Format.clock(3723), "1:02:03")
        XCTAssertEqual(Format.clock(-3), "0:00")
    }

    func testUntil() {
        let now = Date()
        XCTAssertEqual(Format.until(now.addingTimeInterval(230), now: now), "in 4m")
        XCTAssertEqual(Format.until(now.addingTimeInterval(65 * 60), now: now), "in 1h 5m")
        XCTAssertEqual(Format.until(now.addingTimeInterval(-60), now: now), "now")
    }

    func testDuration() {
        XCTAssertEqual(Format.duration(42), "42s")
        XCTAssertEqual(Format.duration(185), "3m 5s")
        XCTAssertEqual(Format.duration(3720), "1h 2m")
    }
}

final class MeetingLinksTests: XCTestCase {
    func testFindsTeamsLinkInNotes() {
        let notes = "Agenda below\n________\nJoin: https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc/0?context=x\nMeeting ID: 123"
        XCTAssertEqual(MeetingLinks.find(in: ["Room 4", notes])?.host, "teams.microsoft.com")
    }

    func testFindsZoomSubdomainAndIgnoresOtherLinks() {
        XCTAssertEqual(MeetingLinks.find(in: ["see https://example.com and https://acme.zoom.us/j/123"])?.host, "acme.zoom.us")
        XCTAssertNil(MeetingLinks.find(in: ["https://notzoom.us/j/1", "https://docs.google.com/doc"]))
    }
}

final class InboxMessageTests: XCTestCase {
    func json(_ s: String) -> Data { Data(s.utf8) }

    func testNotifyDefaultsAndClampsDuration() {
        XCTAssertEqual(InboxMessage.parse(json(#"{"type":"notify","title":"Deployed","duration":999}"#)),
                       .notify(title: "Deployed", subtitle: nil, symbol: "bell.fill", color: "white", duration: 30))
    }

    func testStartAndDone() {
        XCTAssertEqual(InboxMessage.parse(json(#"{"type":"start","id":"b1","title":"swift build"}"#)), .start(id: "b1", title: "swift build"))
        XCTAssertEqual(InboxMessage.parse(json(#"{"type":"done","id":"b1","ok":false}"#)), .done(id: "b1", ok: false, title: nil))
    }

    func testRejectsBadMessages() {
        XCTAssertNil(InboxMessage.parse(json("not json")))
        XCTAssertNil(InboxMessage.parse(json(#"{"type":"notify"}"#)))
        XCTAssertNil(InboxMessage.parse(json(#"{"type":"start"}"#)))
        XCTAssertNil(InboxMessage.parse(json(#"{"type":"explode"}"#)))
    }
}

final class ApprovalTests: XCTestCase {
    func testAskAndCancelMessages() {
        let ask = InboxMessage.parse(Data(#"{"type":"ask","id":"a1","title":"Run: npm test","source":"Claude · dokutsu","timeout":9999}"#.utf8))
        XCTAssertEqual(ask, .ask(id: "a1", title: "Run: npm test", detail: nil, source: "Claude · dokutsu", timeout: 600))
        XCTAssertEqual(InboxMessage.parse(Data(#"{"type":"cancel","id":"a1"}"#.utf8)), .cancel(id: "a1"))
        XCTAssertNil(InboxMessage.parse(Data(#"{"type":"ask","id":"a1"}"#.utf8)))
        XCTAssertNil(InboxMessage.parse(Data(#"{"type":"ask","id":"../x","title":"Run"}"#.utf8)))
        XCTAssertNil(InboxMessage.parse(Data(#"{"type":"ask","id":".hidden","title":"Run"}"#.utf8)))
        XCTAssertNil(InboxMessage.parse(Data(#"{"type":"cancel","id":"a/b"}"#.utf8)))
    }

    func testToolSummaries() {
        XCTAssertEqual(ToolSummary.describe(tool: "Bash", input: ["command": "npm test\nnpm run lint"]).title, "Run: npm test")
        XCTAssertEqual(ToolSummary.describe(tool: "Edit", input: ["file_path": "/repo/Sources/main.swift"]).title, "Edit main.swift")
        XCTAssertEqual(ToolSummary.describe(tool: "WebFetch", input: ["url": "https://lrclib.net/api/get"]).title, "Fetch lrclib.net")
        XCTAssertEqual(ToolSummary.describe(tool: "mcp__github__create_issue", input: [:]).title, "Use create_issue")
        XCTAssertEqual(ToolSummary.describe(tool: "mcp__github__create_issue", input: [:]).detail, "MCP server: github")
        XCTAssertEqual(ToolSummary.describe(tool: "Glob", input: [:]).title, "Use Glob")
    }
}
