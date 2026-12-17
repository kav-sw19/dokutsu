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

    private let frames = [CGRect(x: 0, y: 0, width: 230, height: 20),
                          CGRect(x: 0, y: 20, width: 230, height: 60),
                          CGRect(x: 0, y: 80, width: 230, height: 40)]

    func testInsertionIndexCrossesMeasuredMidpointsMovingDown() {
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 0, by: 40), 1)
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 0, by: 41), 2)
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 0, by: 91), 3)
    }

    func testInsertionIndexCrossesMeasuredMidpointsMovingUp() {
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 2, by: -50), 2)
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 2, by: -51), 1)
        XCTAssertEqual(HomeOrder.insertionIndex(in: frames, moving: 2, by: -91), 0)
    }

    func testInsertionIndexRejectsMissingSource() {
        XCTAssertNil(HomeOrder.insertionIndex(in: [], moving: 0, by: 80))
        XCTAssertNil(HomeOrder.insertionIndex(in: frames, moving: -1, by: 80))
        XCTAssertNil(HomeOrder.insertionIndex(in: frames, moving: 3, by: 80))
    }
}
