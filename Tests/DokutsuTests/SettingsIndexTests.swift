import XCTest
@testable import Dokutsu

final class SettingsIndexTests: XCTestCase {
    func testSupportLinkToggleSearchesToAdvancedSupport() throws {
        for query in ["Ko-fi", "hide coffee"] {
            let entry = try XCTUnwrap(SettingsIndex.search(query).first, query)
            XCTAssertEqual(entry.title, "Show Ko-fi link in Settings")
            XCTAssertEqual(entry.pane, .advanced)
            XCTAssertEqual(entry.section, "Support")
        }
    }
}
