import XCTest
@testable import NotchCore

final class BundleRenameTests: XCTestCase {
    private var applications: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        applications = fm.temporaryDirectory.appendingPathComponent("BundleRenameTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: applications, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let applications {
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: applications.path)
            try? fm.removeItem(at: applications)
        }
    }

    @discardableResult
    private func app(_ name: String) throws -> URL {
        let url = applications.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: url.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try "notchctl".write(to: url.appendingPathComponent("Contents/MacOS/notchctl"), atomically: true, encoding: .utf8)
        return url
    }

    private var dokutsu: URL { applications.appendingPathComponent("Dokutsu.app", isDirectory: true) }

    func testIsolaAppMovesAndOldPathStillReachesNotchctl() throws {
        let isola = try app("Isola.app")
        let target = try XCTUnwrap(BundleRename.target(for: isola))
        XCTAssertEqual(target.lastPathComponent, "Dokutsu.app")
        XCTAssertTrue(BundleRename.move(isola, to: target))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: isola.path), "Dokutsu.app")
        XCTAssertEqual(try String(contentsOf: isola.appendingPathComponent("Contents/MacOS/notchctl"), encoding: .utf8), "notchctl")
        XCTAssertTrue(SupportFolder.isRealDirectory(dokutsu, fm))
    }

    func testNotchIslandAppMoves() throws {
        let old = try app("NotchIsland.app")
        let target = try XCTUnwrap(BundleRename.target(for: old))
        XCTAssertTrue(BundleRename.move(old, to: target))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: old.path), "Dokutsu.app")
    }

    func testNewNameAndOtherNamesStay() throws {
        XCTAssertNil(BundleRename.target(for: try app("Dokutsu.app")))
        XCTAssertNil(BundleRename.target(for: try app("Isola copy.app")))
    }

    func testExistingDokutsuIsNeverOverwritten() throws {
        let isola = try app("Isola.app")
        try app("Dokutsu.app")
        XCTAssertNil(BundleRename.target(for: isola))
    }

    func testLaunchThroughTheLeftLinkDoesNotMoveAgain() throws {
        let isola = try app("Isola.app")
        BundleRename.move(isola, to: try XCTUnwrap(BundleRename.target(for: isola)))
        XCTAssertNil(BundleRename.target(for: isola))
    }

    func testReadOnlyFolderIsLeftAlone() throws {
        let isola = try app("Isola.app")
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: applications.path)
        XCTAssertNil(BundleRename.target(for: isola))
    }

    func testFailedMoveReportsFalse() throws {
        let isola = try app("Isola.app")
        try app("Dokutsu.app")
        XCTAssertFalse(BundleRename.move(isola, to: dokutsu))
        XCTAssertTrue(SupportFolder.isRealDirectory(isola, fm))
    }
}
