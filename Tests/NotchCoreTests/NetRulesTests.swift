import XCTest
@testable import NotchCore

final class NetRulesTests: XCTestCase {
    let wifi = NetState(online: true, medium: .wifi, vpn: false)

    func testOfflineAndBackOnline() {
        let offline = NetState(online: false, medium: .none, vpn: false)
        XCTAssertEqual(NetRules.change(from: wifi, to: offline)?.title, "Offline")
        XCTAssertEqual(NetRules.change(from: wifi, to: offline)?.tone, .bad)
        XCTAssertEqual(NetRules.change(from: offline, to: wifi)?.title, "Back online · Wi-Fi")
    }

    func testVPNWinsOverMediumChange() {
        let ethernetVPN = NetState(online: true, medium: .ethernet, vpn: true)
        XCTAssertEqual(NetRules.change(from: wifi, to: ethernetVPN)?.title, "VPN connected")
        XCTAssertEqual(NetRules.change(from: ethernetVPN, to: NetState(online: true, medium: .ethernet, vpn: false))?.title, "VPN disconnected")
    }

    func testMediumSwitchAndNoChange() {
        XCTAssertEqual(NetRules.change(from: wifi, to: NetState(online: true, medium: .ethernet, vpn: false))?.title, "Switched to Ethernet")
        XCTAssertNil(NetRules.change(from: wifi, to: wifi))
        XCTAssertNil(NetRules.change(from: wifi, to: NetState(online: true, medium: .other, vpn: false)))
    }

    func testVPNInterfaceNames() {
        XCTAssertTrue(NetRules.isVPNInterface("utun4"))
        XCTAssertTrue(NetRules.isVPNInterface("ipsec0"))
        XCTAssertTrue(NetRules.isVPNInterface("ppp0"))
        XCTAssertFalse(NetRules.isVPNInterface("en0"))
        XCTAssertFalse(NetRules.isVPNInterface("utun"))
        XCTAssertFalse(NetRules.isVPNInterface("utunx"))
    }
}
