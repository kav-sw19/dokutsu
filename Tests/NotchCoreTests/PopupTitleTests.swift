import XCTest
@testable import NotchCore

final class PopupTitleTests: XCTestCase {
    func testSplitsAtTheFirstSeparator() {
        let t = PopupTitle("Charging · 79%")
        XCTAssertEqual(t.lead, "Charging")
        XCTAssertEqual(t.trail, "79%")
        XCTAssertTrue(t.trailIsValue)
        XCTAssertEqual(PopupTitle("A · b · c").trail, "B · c")
    }

    func testTitleWithoutSeparatorIsAllLead() {
        let t = PopupTitle("Offline")
        XCTAssertEqual(t.lead, "Offline")
        XCTAssertNil(t.trail)
        XCTAssertFalse(t.trailIsValue)
    }

    func testTrailStartsWithACapital() {
        let t = ChargerRules.fullMessage(level: 80).parts
        XCTAssertEqual(t.lead, "Charged to 80%")
        XCTAssertEqual(t.trail, "Unplug")
        XCTAssertFalse(t.trailIsValue)
        XCTAssertEqual(ChargerRules.fullMessage(level: 100).parts, PopupTitle("Fully charged · Unplug"))
    }

    func testNetworkTitles() {
        let back = NetRules.change(from: NetState(online: false, medium: .none, vpn: false),
                                   to: NetState(online: true, medium: .wifi, vpn: false))!
        XCTAssertEqual(back.parts.lead, "Back online")
        XCTAssertEqual(back.parts.trail, "Wi-Fi")
        let vpn = NetRules.change(from: NetState(online: true, medium: .wifi, vpn: false),
                                  to: NetState(online: true, medium: .wifi, vpn: true))!
        XCTAssertEqual(vpn.parts.lead, "VPN connected")
        XCTAssertNil(vpn.parts.trail)
    }
}
