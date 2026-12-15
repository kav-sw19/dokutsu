import XCTest
@testable import NotchCore

final class TerminalLocationTests: XCTestCase {
    func testFromEnvironment() throws {
        let env = ["__CFBundleIdentifier": "com.mitchellh.ghostty", "TERM_PROGRAM": "ghostty"]
        let loc = try XCTUnwrap(TerminalLocation.from(environment: env, tty: "ttys003"))
        XCTAssertEqual(loc.app, .ghostty)
        XCTAssertTrue(loc.canSendKeys)
        XCTAssertNil(loc.tmuxPane)
    }

    func testTmux() throws {
        let env = ["TMUX": "/private/tmp/tmux-501/default,123,0", "TMUX_PANE": "%7", "TERM_PROGRAM": "tmux"]
        let loc = try XCTUnwrap(TerminalLocation.from(environment: env, tty: "ttys009"))
        XCTAssertEqual(loc.tmuxPane, "%7")
        XCTAssertEqual(loc.tmuxSocket, "/private/tmp/tmux-501/default")
        XCTAssertTrue(loc.canSendKeys)
    }

    func testAppsAndFallbacks() {
        XCTAssertEqual(TerminalLocation(appBundleID: "com.apple.Terminal").app, .terminal)
        XCTAssertEqual(TerminalLocation(appBundleID: "com.googlecode.iterm2").app, .iTerm)
        XCTAssertEqual(TerminalLocation(appBundleID: "com.microsoft.VSCode").app, .other(bundleID: "com.microsoft.VSCode"))
        XCTAssertEqual(TerminalLocation(tty: "ttys001", program: "iTerm.app").app, .iTerm)
        XCTAssertEqual(TerminalLocation(tty: "ttys001").app, .unknown)
        XCTAssertFalse(TerminalLocation(tty: "ttys001", appBundleID: "com.apple.Terminal").canSendKeys)
    }

    func testRejectsUnsafeValues() {
        // A tty or pane that isn't a plain name is dropped (it would end up in a path and a script).
        let bad = TerminalLocation(json: ["tty": "../../etc/passwd", "tmuxPane": "%1; rm -rf ~", "app": "com.apple.Terminal"])
        XCTAssertNil(bad?.tty)
        XCTAssertNil(bad?.tmuxPane)
        XCTAssertEqual(bad?.appBundleID, "com.apple.Terminal")
        XCTAssertNil(TerminalLocation(json: ["tty": "nope"]))
        XCTAssertNil(TerminalLocation(json: "string"))
    }

    func testPSColumn() {
        XCTAssertEqual(TerminalLocation.ttyName(fromPS: "s003 "), "ttys003")
        XCTAssertEqual(TerminalLocation.ttyName(fromPS: "ttys010"), "ttys010")
        XCTAssertNil(TerminalLocation.ttyName(fromPS: "??"))
    }

    func testRoundTripThroughInbox() throws {
        let where_ = TerminalLocation(tty: "ttys004", appBundleID: "com.googlecode.iterm2")
        let msg: [String: Any] = ["type": "ask", "id": "a", "title": "Run: ls", "where": where_.json]
        let data = try JSONSerialization.data(withJSONObject: msg)
        guard case let .ask(_, _, _, _, _, location)? = InboxMessage.parse(data) else { return XCTFail("not an ask") }
        XCTAssertEqual(location, where_)
    }
}
