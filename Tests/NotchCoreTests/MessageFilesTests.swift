import XCTest
@testable import NotchCore

final class MessageFilesTests: XCTestCase {
    private var dir: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        dir = fm.temporaryDirectory.appendingPathComponent("MessageFilesTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: dir)
    }

    private func url(_ name: String) -> URL { dir.appendingPathComponent(name) }

    private func file(_ name: String, _ contents: String = "{}", modified: Date? = nil) throws {
        try contents.write(to: url(name), atomically: false, encoding: .utf8)
        if let modified { try fm.setAttributes([.modificationDate: modified], ofItemAtPath: url(name).path) }
    }

    private func names() throws -> [String] { try fm.contentsOfDirectory(atPath: dir.path).sorted() }

    // MARK: IDs

    func testSafeIDs() {
        for id in ["a", "A1", "550E8400-E29B-41D4-A716-446655440000", "claude-abc_1.2", String(repeating: "x", count: 128)] {
            XCTAssertTrue(MessageFiles.isSafeID(id), id)
        }
    }

    func testUnsafeIDs() {
        for id in ["", ".", "..", ".hidden", "../etc", "a/b", "a\\b", "a b", "a\0b", "é", "a:b",
                   String(repeating: "x", count: 129)] {
            XCTAssertFalse(MessageFiles.isSafeID(id), id)
        }
    }

    // MARK: Listing, reading, removing

    func testMessagesAreRegularJSONFilesOnly() throws {
        try file("2.json")
        try file("1.json")
        try file(".3.json.tmp")
        try file(".hidden.json")
        try file("note.txt")
        try fm.createDirectory(at: url("folder.json"), withIntermediateDirectories: false)
        try file("target.txt")
        try fm.createSymbolicLink(atPath: url("link.json").path, withDestinationPath: url("target.txt").path)
        XCTAssertEqual(mkfifo(url("pipe.json").path, 0o600), 0)
        XCTAssertEqual(MessageFiles.messages(in: dir).map(\.lastPathComponent), ["1.json", "2.json"])
    }

    func testReadRefusesLinksDirectoriesAndPipes() throws {
        try file("target.txt", "secret")
        try fm.createSymbolicLink(atPath: url("link.json").path, withDestinationPath: url("target.txt").path)
        try fm.createDirectory(at: url("folder.json"), withIntermediateDirectories: false)
        XCTAssertEqual(mkfifo(url("pipe.json").path, 0o600), 0)
        XCTAssertNil(MessageFiles.read(url("link.json")))
        XCTAssertNil(MessageFiles.read(url("folder.json")))
        XCTAssertNil(MessageFiles.read(url("pipe.json")))
        XCTAssertNil(MessageFiles.read(url("missing.json")))
        XCTAssertEqual(MessageFiles.read(url("target.txt")), Data("secret".utf8))
    }

    func testRemoveOnlyUnlinksRegularFiles() throws {
        try file("a.json")
        try fm.createDirectory(at: url("folder.json"), withIntermediateDirectories: false)
        try file("folder.json/inside.txt", "keep")
        try file("target.txt", "keep")
        try fm.createSymbolicLink(atPath: url("link.json").path, withDestinationPath: url("target.txt").path)
        XCTAssertTrue(MessageFiles.remove(url("a.json")))
        XCTAssertFalse(MessageFiles.remove(url("folder.json")))
        XCTAssertFalse(MessageFiles.remove(url("link.json")))
        XCTAssertFalse(MessageFiles.remove(url("missing.json")))
        XCTAssertEqual(try names(), ["folder.json", "link.json", "target.txt"])
        XCTAssertEqual(try String(contentsOf: url("folder.json/inside.txt"), encoding: .utf8), "keep")
    }

    // MARK: Writing

    func testWriteCreatesAPrivateFileAndNeverReplacesOne() throws {
        XCTAssertTrue(MessageFiles.write(Data("one".utf8), to: url("r.json")))
        XCTAssertFalse(MessageFiles.write(Data("two".utf8), to: url("r.json")))
        XCTAssertEqual(try names(), ["r.json"])
        XCTAssertEqual(try Data(contentsOf: url("r.json")), Data("one".utf8))
        let permissions = try fm.attributesOfItem(atPath: url("r.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
    }

    func testWriteSkipsADestinationThatIsNotARegularFile() throws {
        try fm.createDirectory(at: url("folder.json"), withIntermediateDirectories: false)
        try file("target.txt", "keep")
        try fm.createSymbolicLink(atPath: url("link.json").path, withDestinationPath: url("target.txt").path)
        XCTAssertFalse(MessageFiles.write(Data("x".utf8), to: url("folder.json")))
        XCTAssertFalse(MessageFiles.write(Data("x".utf8), to: url("link.json")))
        XCTAssertEqual(try names(), ["folder.json", "link.json", "target.txt"])
        XCTAssertEqual(try String(contentsOf: url("target.txt"), encoding: .utf8), "keep")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: url("link.json").path), url("target.txt").path)
    }

    // MARK: Stale replies

    func testRemoveStaleKeepsRecentFilesAndAnythingNotARegularMessage() throws {
        let now = Date()
        let old = now.addingTimeInterval(-7200)
        try file("old.json", #"{"decision":"allow"}"#, modified: old)
        try file("settings.json", #"{"theme":"dark"}"#, modified: old)
        try file("empty.json", modified: old)
        try file("new.json", #"{"decision":"deny"}"#, modified: now.addingTimeInterval(-60))
        try file("old.txt", modified: old)
        try file("not an id.json", modified: old)
        try file("a:b.json", modified: old)
        try fm.createDirectory(at: url("folder.json"), withIntermediateDirectories: false)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: url("folder.json").path)
        try file("target.txt", modified: old)
        try fm.createSymbolicLink(atPath: url("link.json").path, withDestinationPath: url("target.txt").path)
        XCTAssertEqual(MessageFiles.removeStale(in: dir, olderThan: 3600, now: now), 1)
        XCTAssertEqual(try names(), ["a:b.json", "empty.json", "folder.json", "link.json", "new.json", "not an id.json", "old.txt",
                                     "settings.json", "target.txt"])
    }

    func testReplyIDComesFromASafeName() {
        XCTAssertEqual(MessageFiles.replyID(fileName: "550E8400-E29B-41D4-A716-446655440000.json"),
                       "550E8400-E29B-41D4-A716-446655440000")
        XCTAssertNil(MessageFiles.replyID(fileName: "abc.tmp"))
        XCTAssertNil(MessageFiles.replyID(fileName: ".json"))
        XCTAssertNil(MessageFiles.replyID(fileName: ".hidden.json"))
        XCTAssertNil(MessageFiles.replyID(fileName: "a b.json"))
    }
}
