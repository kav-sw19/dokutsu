import XCTest
@testable import NotchCore

final class DownloadFilterTests: XCTestCase {
    func testFinishedFiles() {
        XCTAssertTrue(DownloadFilter.isFinished(name: "report.pdf"))
        XCTAssertTrue(DownloadFilter.isFinished(name: "Archive 2.zip"))
        XCTAssertTrue(DownloadFilter.isFinished(name: "no-extension"))
    }

    func testPartialAndHiddenFilesAreIgnored() {
        XCTAssertFalse(DownloadFilter.isFinished(name: "report.pdf.crdownload"))
        XCTAssertFalse(DownloadFilter.isFinished(name: "report.pdf.download"))
        XCTAssertFalse(DownloadFilter.isFinished(name: "video.mp4.part"))
        XCTAssertFalse(DownloadFilter.isFinished(name: "Unconfirmed 123456.crdownload"))
        XCTAssertFalse(DownloadFilter.isFinished(name: ".DS_Store"))
        XCTAssertFalse(DownloadFilter.isFinished(name: "~$draft.docx"))
        XCTAssertFalse(DownloadFilter.isFinished(name: ""))
    }
}

final class RecentDownloadsTests: XCTestCase {
    func testNewestFinishedFilesFromTheLastDay() {
        let now = Date()
        let entries: [(name: String, created: Date)] = [
            ("old.zip", now.addingTimeInterval(-3 * 24 * 3600)),
            ("report.pdf", now.addingTimeInterval(-600)),
            ("movie.mp4.part", now.addingTimeInterval(-60)),
            ("photo.jpg", now.addingTimeInterval(-120)),
            ("notes.txt", now.addingTimeInterval(-7200)),
            ("setup.dmg", now.addingTimeInterval(-3600)),
            (".DS_Store", now),
        ]
        XCTAssertEqual(RecentDownloads.pick(entries, now: now), ["photo.jpg", "report.pdf", "setup.dmg"])
        XCTAssertEqual(RecentDownloads.pick(entries, now: now, limit: 1), ["photo.jpg"])
        XCTAssertEqual(RecentDownloads.pick([], now: now), [])
    }
}
