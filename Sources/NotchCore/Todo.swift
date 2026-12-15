import Foundation

public struct TodoItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var done: Bool

    public init(id: UUID = UUID(), title: String, done: Bool = false) {
        self.id = id
        self.title = title
        self.done = done
    }
}

/// A short to-do list: open items first in the order you added them, finished ones after.
public struct TodoList: Codable, Equatable, Sendable {
    public private(set) var items: [TodoItem] = []

    public init(items: [TodoItem] = []) { self.items = items }

    public var open: [TodoItem] { items.filter { !$0.done } }
    public var finished: [TodoItem] { items.filter(\.done) }
    /// What the list shows: open, then finished.
    public var ordered: [TodoItem] { open + finished }

    /// Adds a trimmed, non-empty title; returns false if there was nothing to add.
    @discardableResult
    public mutating func add(_ title: String) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return false }
        items.append(TodoItem(title: String(t.prefix(200))))
        return true
    }

    public mutating func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].done.toggle()
        // A ticked-off item moves to the end; un-ticking it puts it back at the end of the open ones.
        let item = items.remove(at: i)
        items.append(item)
    }

    public mutating func remove(_ id: UUID) { items.removeAll { $0.id == id } }

    public mutating func clearFinished() { items.removeAll(where: \.done) }
}
