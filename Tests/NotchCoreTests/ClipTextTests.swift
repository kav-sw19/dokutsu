import XCTest
@testable import NotchCore

final class ClipTextTests: XCTestCase {
    func testPasswordManagerCopiesAreSensitive() {
        XCTAssertTrue(ClipText.isSensitive(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        XCTAssertTrue(ClipText.isSensitive(types: ["com.agilebits.onepassword"]))
        XCTAssertFalse(ClipText.isSensitive(types: ["public.utf8-plain-text", "public.html"]))
    }

    func testPreviewCollapsesWhitespaceAndTruncates() {
        XCTAssertEqual(ClipText.preview("  hello\n\n  world\t!  "), "hello world !")
        let long = String(repeating: "a", count: 100)
        let preview = ClipText.preview(long, limit: 10)
        XCTAssertEqual(preview.count, 10)
        XCTAssertTrue(preview.hasSuffix("…"))
    }

    func testLinkDetection() {
        XCTAssertEqual(ClipText.link(in: " https://example.com/a?b=1 \n")?.host, "example.com")
        XCTAssertNil(ClipText.link(in: "see https://example.com"))
        XCTAssertNil(ClipText.link(in: "ftp://example.com"))
        XCTAssertNil(ClipText.link(in: "example.com"))
    }
}

final class ClipSmartTests: XCTestCase {
    func testClassifies() {
        XCTAssertEqual(ClipSmart.classify("kav@example.co.uk"), .email("kav@example.co.uk"))
        XCTAssertEqual(ClipSmart.classify(" #ff375f "), .color("#FF375F"))
        XCTAssertEqual(ClipSmart.classify("0A84FF"), .color("#0A84FF"))
        XCTAssertEqual(ClipSmart.classify("email me at kav@example.com"), .none)
        XCTAssertEqual(ClipSmart.classify("#FFF"), .none)
        XCTAssertEqual(ClipSmart.classify("hello"), .none)
    }
}
