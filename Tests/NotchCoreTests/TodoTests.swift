import XCTest
@testable import NotchCore

final class TodoTests: XCTestCase {
    func testAddTrimsAndIgnoresBlank() {
        var list = TodoList()
        XCTAssertTrue(list.add("  Email Sam \n"))
        XCTAssertFalse(list.add("   "))
        XCTAssertEqual(list.items.map(\.title), ["Email Sam"])
    }

    func testFinishedItemsGoLastAndComeBack() {
        var list = TodoList()
        list.add("A"); list.add("B"); list.add("C")
        let a = list.items[0].id
        list.toggle(a)
        XCTAssertEqual(list.ordered.map(\.title), ["B", "C", "A"])
        XCTAssertEqual(list.open.count, 2)
        list.toggle(a)
        XCTAssertEqual(list.ordered.map(\.title), ["B", "C", "A"])
        XCTAssertTrue(list.finished.isEmpty)
    }

    func testRemoveAndClearFinished() {
        var list = TodoList()
        list.add("A"); list.add("B"); list.add("C")
        list.toggle(list.items[0].id)
        list.remove(list.items[0].id) // B
        XCTAssertEqual(list.ordered.map(\.title), ["C", "A"])
        list.clearFinished()
        XCTAssertEqual(list.items.map(\.title), ["C"])
    }

    func testRoundTrips() throws {
        var list = TodoList()
        list.add("A")
        let data = try JSONEncoder().encode(list)
        XCTAssertEqual(try JSONDecoder().decode(TodoList.self, from: data), list)
    }
}
