import XCTest
@testable import NotchCore

final class ChargerRulesTests: XCTestCase {
    func testPluggedIn() {
        XCTAssertEqual(ChargerRules.message(for: ChargerState(onAC: true, percent: 79, charging: true, charged: false)).title, "Charging · 79%")
        XCTAssertEqual(ChargerRules.message(for: ChargerState(onAC: true, percent: 80, charging: false, charged: false)).title, "Connected · 80%")
        XCTAssertEqual(ChargerRules.message(for: ChargerState(onAC: true, percent: 100, charging: false, charged: true)).title, "Charged")
        XCTAssertEqual(ChargerRules.message(for: ChargerState(onAC: true, percent: 50, charging: true, charged: false)).tone, .good)
    }

    func testUnplugged() {
        let normal = ChargerRules.message(for: ChargerState(onAC: false, percent: 64, charging: false, charged: false))
        XCTAssertEqual(normal.title, "On battery · 64%")
        XCTAssertEqual(normal.symbol, "battery.75percent")
        XCTAssertEqual(normal.tone, .neutral)
        XCTAssertEqual(ChargerRules.message(for: ChargerState(onAC: false, percent: 18, charging: false, charged: false)).tone, .warning)
    }
}

final class FullChargeTests: XCTestCase {
    func state(_ onAC: Bool, _ p: Int, charged: Bool = false) -> ChargerState { ChargerState(onAC: onAC, percent: p, charging: onAC, charged: charged) }

    func testAnnouncesOncePerChargeAtTheLevel() {
        XCTAssertFalse(ChargerRules.shouldAnnounceFull(level: 80, state: state(true, 79), alreadyAnnounced: false))
        XCTAssertTrue(ChargerRules.shouldAnnounceFull(level: 80, state: state(true, 80), alreadyAnnounced: false))
        XCTAssertFalse(ChargerRules.shouldAnnounceFull(level: 80, state: state(true, 81), alreadyAnnounced: true))
        XCTAssertFalse(ChargerRules.shouldAnnounceFull(level: 80, state: state(false, 85), alreadyAnnounced: false))
        XCTAssertFalse(ChargerRules.shouldAnnounceFull(level: 0, state: state(true, 100), alreadyAnnounced: false))
        XCTAssertTrue(ChargerRules.shouldAnnounceFull(level: 100, state: state(true, 98, charged: true), alreadyAnnounced: false))
        XCTAssertEqual(ChargerRules.fullMessage(level: 80).title, "Charged to 80% · unplug")
    }
}
