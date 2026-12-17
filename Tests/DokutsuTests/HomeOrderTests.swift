import XCTest
@testable import Dokutsu

final class HomeOrderTests: XCTestCase {
    // The three visible rows are media, tasks and timer; hidden rows keep their slots.
    private let order: [HomeModule] = [.media, .upNext, .tasks, .timer, .weather]

    private func move(from sourceIndex: Int, toInsertionIndex insertionIndex: Int) -> [HomeModule] {
        HomeOrder.moving(order, from: sourceIndex, toInsertionIndex: insertionIndex) {
            $0 != .upNext && $0 != .weather
        }
    }

    func testMovingFirstToLastKeepsHiddenSlots() {
        XCTAssertEqual(move(from: 0, toInsertionIndex: 3), [.tasks, .upNext, .timer, .media, .weather])
    }

    func testMovingLastToFirstKeepsHiddenSlots() {
        XCTAssertEqual(move(from: 2, toInsertionIndex: 0), [.timer, .upNext, .media, .tasks, .weather])
    }

    func testDroppingOnEitherSideOfTheSameRowDoesNotChangeOrder() {
        XCTAssertEqual(move(from: 1, toInsertionIndex: 1), order)
        XCTAssertEqual(move(from: 1, toInsertionIndex: 2), order)
    }

    func testOutOfRangeSourceOrInsertionIndexDoesNotChangeOrder() {
        XCTAssertEqual(move(from: -1, toInsertionIndex: 0), order)
        XCTAssertEqual(move(from: 3, toInsertionIndex: 0), order)
        XCTAssertEqual(move(from: 0, toInsertionIndex: -1), order)
        XCTAssertEqual(move(from: 0, toInsertionIndex: 4), order)
    }
}
