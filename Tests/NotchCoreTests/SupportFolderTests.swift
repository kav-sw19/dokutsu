import XCTest
@testable import NotchCore

final class SupportFolderTests: XCTestCase {
    private var support: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        support = fm.temporaryDirectory.appendingPathComponent("SupportFolderTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: support, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: support)
    }

    private func folder(_ name: String, file: String = "inbox/marker.json", contents: String = "x") throws {
        let url = support.appendingPathComponent(name).appendingPathComponent(file)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: url, atomically: true, encoding: .utf8)
    }

    private func read(_ path: String) -> String? {
        try? String(contentsOf: support.appendingPathComponent(path), encoding: .utf8)
    }

    private func linkDestination(_ name: String) -> String? {
        try? fm.destinationOfSymbolicLink(atPath: support.appendingPathComponent(name).path)
    }

    func testFreshInstallChangesNothing() {
        let result = SupportFolder.migrate(in: support)
        XCTAssertEqual(result.lastPathComponent, "Dokutsu")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path), [])
    }

    func testIsolaFolderMovesAndLeavesALink() throws {
        try folder("Isola", contents: "isola")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
        // Older notchctl copies write through the link into the new folder.
        try "old".write(to: support.appendingPathComponent("Isola/inbox/old.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(read("Dokutsu/inbox/old.json"), "old")
    }

    func testNotchIslandFolderMovesWhenIsolaIsAbsent() throws {
        try folder("NotchIsland", contents: "notchisland")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "notchisland")
        XCTAssertNil(linkDestination("NotchIsland"))
        XCTAssertFalse(fm.fileExists(atPath: support.appendingPathComponent("NotchIsland").path))
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testIsolaWinsOverNotchIsland() throws {
        try folder("Isola", contents: "isola")
        try folder("NotchIsland", contents: "notchisland")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(read("NotchIsland/inbox/marker.json"), "notchisland")
    }

    func testExistingDokutsuIsNeverOverwritten() throws {
        try folder("Dokutsu", contents: "new")
        try folder("Isola", contents: "isola")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "new")
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
        XCTAssertNil(linkDestination("Isola"))
    }

    func testDanglingDokutsuLinkIsNotReplaced() throws {
        try fm.createSymbolicLink(atPath: support.appendingPathComponent("Dokutsu").path, withDestinationPath: "missing")
        try folder("Isola", contents: "isola")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(linkDestination("Dokutsu"), "missing")
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
    }

    func testLegacyLinkIsNotMoved() throws {
        try folder("Elsewhere", contents: "elsewhere")
        try fm.createSymbolicLink(atPath: support.appendingPathComponent("Isola").path, withDestinationPath: "Elsewhere")
        SupportFolder.migrate(in: support)
        XCTAssertFalse(fm.fileExists(atPath: support.appendingPathComponent("Dokutsu").path))
        XCTAssertEqual(linkDestination("Isola"), "Elsewhere")
    }

    func testRunningAgainIsHarmless() throws {
        try folder("Isola", contents: "isola")
        SupportFolder.migrate(in: support)
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path).sorted(), ["Dokutsu", "Isola"])
    }

    func testInterruptedRunAddsTheMissingLinkLater() throws {
        // As if an earlier run moved the folder but stopped before linking.
        try folder("Dokutsu", contents: "moved")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testInboxAndRepliesLiveInDokutsu() {
        XCTAssertEqual(SupportFolder.inbox(in: support).path, support.appendingPathComponent("Dokutsu/inbox").path)
        XCTAssertEqual(SupportFolder.replies(in: support).path, support.appendingPathComponent("Dokutsu/replies").path)
    }
}
