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

    private func url(_ name: String) -> URL {
        support.appendingPathComponent(name, isDirectory: true)
    }

    private func roots(_ fileManager: FileManager = .default) -> SupportRoots? {
        SupportFolder.migrate(in: support, fileManager: fileManager)
    }

    /// Fails every move, as when the old folder is busy or the volume refuses the rename.
    private final class MoveFailingFileManager: FileManager {
        override func moveItem(at srcURL: URL, to dstURL: URL) throws {
            throw CocoaError(.fileWriteNoPermission)
        }
    }

    /// Another process makes the move first, so this process's own move throws.
    private final class RaceLosingFileManager: FileManager {
        override func moveItem(at srcURL: URL, to dstURL: URL) throws {
            try FileManager.default.moveItem(at: srcURL, to: dstURL)
            throw CocoaError(.fileWriteFileExists)
        }
    }

    func testLosingAMoveRaceStillUsesDokutsu() throws {
        try folder("Isola")
        let result = roots(RaceLosingFileManager())
        XCTAssertEqual(result?.active.lastPathComponent, "Dokutsu")
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "x")
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testFreshInstallCreatesDokutsu() throws {
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu")))
        XCTAssertTrue(SupportFolder.isRealDirectory(url("Dokutsu"), fm))
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testIsolaFolderMovesAndLeavesALink() throws {
        try folder("Isola", contents: "isola")
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu")))
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
        // Older notchctl copies write through the link into the new folder.
        try "old".write(to: support.appendingPathComponent("Isola/inbox/old.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(read("Dokutsu/inbox/old.json"), "old")
    }

    func testNotchIslandFolderMovesWhenIsolaIsAbsent() throws {
        try folder("NotchIsland", contents: "notchisland")
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu")))
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "notchisland")
        XCTAssertNil(linkDestination("NotchIsland"))
        XCTAssertFalse(fm.fileExists(atPath: url("NotchIsland").path))
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testIsolaWinsOverNotchIsland() throws {
        try folder("Isola", contents: "isola")
        try folder("NotchIsland", contents: "notchisland")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(read("NotchIsland/inbox/marker.json"), "notchisland")
    }

    func testBothRealFoldersKeepDokutsuActiveAndReadIsolaAsLegacy() throws {
        try folder("Dokutsu", contents: "new")
        try folder("Isola", contents: "isola")
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu"), legacy: [url("Isola")]))
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "new")
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
        XCTAssertNil(linkDestination("Isola"))
    }

    func testIsolaRecreatedAfterTheMoveBecomesLegacy() throws {
        try folder("Isola", contents: "isola")
        SupportFolder.migrate(in: support)
        // An old notchctl recreating Isola/inbox between the move and the link.
        try fm.removeItem(at: url("Isola"))
        try folder("Isola", file: "inbox/late.json", contents: "late")
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu"), legacy: [url("Isola")]))
        XCTAssertEqual(read("Isola/inbox/late.json"), "late")
    }

    func testFailedMoveKeepsTheLegacyFolderActive() throws {
        try folder("Isola", contents: "isola")
        XCTAssertEqual(roots(MoveFailingFileManager()), SupportRoots(active: url("Isola")))
        XCTAssertFalse(SupportFolder.entryExists(url("Dokutsu"), fm))
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path), ["Isola"])
    }

    func testDokutsuLinkToAnotherFolderIsNeverFollowed() throws {
        try folder("Unrelated", file: "precious.json", contents: "keep")
        try folder("Unrelated", file: "inbox/precious.json", contents: "keep")
        try fm.createSymbolicLink(atPath: url("Dokutsu").path, withDestinationPath: url("Unrelated").path)
        XCTAssertNil(roots())
        XCTAssertNil(roots())
        XCTAssertEqual(linkDestination("Dokutsu"), url("Unrelated").path)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Unrelated").path).sorted(), ["inbox", "precious.json"])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Unrelated/inbox").path), ["precious.json"])
        XCTAssertEqual(read("Unrelated/inbox/precious.json"), "keep")
        XCTAssertFalse(SupportFolder.entryExists(url("Isola"), fm))
    }

    func testDokutsuLinkFallsBackToARealLegacyFolder() throws {
        try folder("Unrelated", file: "inbox/precious.json", contents: "keep")
        try fm.createSymbolicLink(atPath: url("Dokutsu").path, withDestinationPath: url("Unrelated").path)
        try folder("Isola", contents: "isola")
        XCTAssertEqual(roots(), SupportRoots(active: url("Isola")))
        XCTAssertEqual(linkDestination("Dokutsu"), url("Unrelated").path)
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Unrelated/inbox").path), ["precious.json"])
    }

    func testDokutsuFileIsRefused() throws {
        try "x".write(to: url("Dokutsu"), atomically: true, encoding: .utf8)
        XCTAssertNil(roots())
        XCTAssertEqual(read("Dokutsu"), "x")
    }

    func testDanglingDokutsuLinkIsNotReplaced() throws {
        try fm.createSymbolicLink(atPath: url("Dokutsu").path, withDestinationPath: "missing")
        try folder("Isola", contents: "isola")
        XCTAssertEqual(roots(), SupportRoots(active: url("Isola")))
        XCTAssertEqual(linkDestination("Dokutsu"), "missing")
        XCTAssertEqual(read("Isola/inbox/marker.json"), "isola")
    }

    func testLegacyLinkIsNotMoved() throws {
        try folder("Elsewhere", contents: "elsewhere")
        try fm.createSymbolicLink(atPath: url("Isola").path, withDestinationPath: "Elsewhere")
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu")))
        XCTAssertEqual(linkDestination("Isola"), "Elsewhere")
        XCTAssertEqual(read("Elsewhere/inbox/marker.json"), "elsewhere")
    }

    func testRunningAgainIsHarmless() throws {
        try folder("Isola", contents: "isola")
        let first = roots()
        XCTAssertEqual(roots(), first)
        XCTAssertEqual(roots(), SupportRoots(active: url("Dokutsu")))
        XCTAssertEqual(read("Dokutsu/inbox/marker.json"), "isola")
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path).sorted(), ["Dokutsu", "Isola"])
    }

    func testRunningAgainWithBothRealFoldersIsHarmless() throws {
        try folder("Dokutsu", contents: "new")
        try folder("Isola", contents: "isola")
        let expected = SupportRoots(active: url("Dokutsu"), legacy: [url("Isola")])
        XCTAssertEqual(roots(), expected)
        XCTAssertEqual(roots(), expected)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path).sorted(), ["Dokutsu", "Isola"])
    }

    func testInterruptedRunAddsTheMissingLinkLater() throws {
        // As if an earlier run moved the folder but stopped before linking.
        try folder("Dokutsu", contents: "moved")
        SupportFolder.migrate(in: support)
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
    }

    func testInboxAndRepliesAreCreatedInsideTheRoot() throws {
        let root = try XCTUnwrap(roots()).active
        XCTAssertEqual(SupportFolder.inbox(of: root)?.path, url("Dokutsu/inbox").path)
        XCTAssertEqual(SupportFolder.replies(of: root)?.path, url("Dokutsu/replies").path)
        XCTAssertTrue(SupportFolder.isRealDirectory(url("Dokutsu/inbox"), fm))
        XCTAssertTrue(SupportFolder.isRealDirectory(url("Dokutsu/replies"), fm))
    }

    func testInboxOrRepliesLinkIsRejected() throws {
        try folder("Unrelated", file: "precious.json", contents: "keep")
        try fm.createDirectory(at: url("Dokutsu"), withIntermediateDirectories: false)
        try fm.createSymbolicLink(atPath: url("Dokutsu/inbox").path, withDestinationPath: url("Unrelated").path)
        try fm.createSymbolicLink(atPath: url("Dokutsu/replies").path, withDestinationPath: url("Unrelated").path)
        let root = try XCTUnwrap(roots()).active
        XCTAssertNil(SupportFolder.inbox(of: root))
        XCTAssertNil(SupportFolder.replies(of: root))
        XCTAssertEqual(linkDestination("Dokutsu/inbox"), url("Unrelated").path)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Unrelated").path), ["precious.json"])
    }

    func testInboxOfALinkedRootIsRejected() throws {
        try folder("Unrelated", file: "inbox/precious.json", contents: "keep")
        try fm.createSymbolicLink(atPath: url("Dokutsu").path, withDestinationPath: url("Unrelated").path)
        XCTAssertNil(SupportFolder.inbox(of: url("Dokutsu")))
        XCTAssertNil(SupportFolder.replies(of: url("Dokutsu")))
        XCTAssertFalse(fm.fileExists(atPath: url("Unrelated/replies").path))
    }

    func testLinkedApplicationSupportIsRefused() throws {
        try folder("Elsewhere", file: "keep.txt", contents: "keep")
        let linked = support.appendingPathComponent("LinkedSupport", isDirectory: true)
        try fm.createSymbolicLink(atPath: linked.path, withDestinationPath: url("Elsewhere").path)
        XCTAssertNil(SupportFolder.migrate(in: linked))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Elsewhere").path), ["keep.txt"])
    }

    func testApplicationSupportFileIsRefused() throws {
        let file = support.appendingPathComponent("SupportFile")
        try "x".write(to: file, atomically: true, encoding: .utf8)
        XCTAssertNil(SupportFolder.migrate(in: file))
    }

    func testMissingApplicationSupportIsCreated() throws {
        let missing = support.appendingPathComponent("Missing/Application Support", isDirectory: true)
        XCTAssertEqual(SupportFolder.migrate(in: missing)?.active.path, missing.appendingPathComponent("Dokutsu").path)
    }

    func testInboxUnderALinkedApplicationSupportIsRejected() throws {
        try fm.createDirectory(at: url("Elsewhere/Dokutsu"), withIntermediateDirectories: true)
        let linked = support.appendingPathComponent("LinkedSupport", isDirectory: true)
        try fm.createSymbolicLink(atPath: linked.path, withDestinationPath: url("Elsewhere").path)
        let root = linked.appendingPathComponent("Dokutsu", isDirectory: true)
        XCTAssertNil(SupportFolder.inbox(of: root))
        XCTAssertNil(SupportFolder.replies(of: root))
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: url("Elsewhere/Dokutsu").path), [])
    }

    func testResolveKeepsAUsablePinnedRoot() throws {
        try folder("Dokutsu")
        XCTAssertEqual(SupportFolder.resolve(pinned: url("Dokutsu"), in: support)?.path, url("Dokutsu").path)
        XCTAssertEqual(SupportFolder.resolve(pinned: nil, in: support)?.path, url("Dokutsu").path)
    }

    func testResolveFollowsALegacyFolderMovedByAnotherRun() throws {
        try folder("Isola")
        let pinned = try XCTUnwrap(roots(MoveFailingFileManager())).active
        XCTAssertEqual(pinned.lastPathComponent, "Isola")
        XCTAssertNotNil(roots()) // another run moves Isola to Dokutsu and links Isola to it
        XCTAssertEqual(linkDestination("Isola"), "Dokutsu")
        XCTAssertEqual(SupportFolder.resolve(pinned: pinned, in: support)?.path, url("Dokutsu").path)
    }

    func testResolveIsNilWithoutAUsableFolder() throws {
        try "x".write(to: url("Dokutsu"), atomically: true, encoding: .utf8)
        XCTAssertNil(SupportFolder.resolve(pinned: url("Isola"), in: support))
    }

    func testDirectoryIdentityChangesWhenTheFolderIsReplaced() throws {
        try fm.createDirectory(at: url("Watched"), withIntermediateDirectories: false)
        let first = try XCTUnwrap(DirectoryIdentity(path: url("Watched")))
        let fd = open(url("Watched").path, O_RDONLY)
        defer { close(fd) }
        XCTAssertEqual(DirectoryIdentity(fileDescriptor: fd), first)
        try fm.moveItem(at: url("Watched"), to: url("Moved"))
        try fm.createDirectory(at: url("Watched"), withIntermediateDirectories: false)
        XCTAssertNotEqual(DirectoryIdentity(path: url("Watched")), first)
        XCTAssertEqual(DirectoryIdentity(path: url("Moved")), first)
        try fm.createSymbolicLink(atPath: url("Link").path, withDestinationPath: url("Moved").path)
        XCTAssertNil(DirectoryIdentity(path: url("Link")))
    }
}
