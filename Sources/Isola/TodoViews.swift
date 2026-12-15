import NotchCore
import SwiftUI

/// The to-do list, saved on this Mac as you change it.
final class TodoModel: ObservableObject {
    @Published private(set) var list: TodoList

    private let key = "todoList"

    init() {
        list = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(TodoList.self, from: $0) } ?? TodoList()
    }

    @discardableResult
    func add(_ title: String) -> Bool { change { $0.add(title) } }
    func toggle(_ item: TodoItem) { change { $0.toggle(item.id); return true } }
    func remove(_ item: TodoItem) { change { $0.remove(item.id); return true } }
    func clearFinished() { change { $0.clearFinished(); return true } }

    private func change(_ body: (inout TodoList) -> Bool) -> Bool {
        var copy = list
        guard body(&copy) else { return false }
        withAnimation(.snappy(duration: 0.25)) { list = copy }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
        return true
    }
}

struct TodoTab: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var todos: TodoModel
    let model: IslandModel
    @State private var draft = ""
    @SwiftUI.FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill").font(.system(size: 12)).foregroundStyle(style.accent)
                TextField("Add a to-do and press Return", text: $draft)
                    .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(style.text)
                    .focused($typing)
                    .onSubmit { if todos.add(draft) { draft = "" } }
                    .onExitCommand { typing = false; model.expanded = false; model.tab = .home }
            }
            .padding(.horizontal, 10).frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(style.surface))

            if todos.list.items.isEmpty {
                Text("Nothing to do. Add something above.").font(.system(size: 11)).foregroundStyle(style.tertiary)
                    .frame(maxWidth: .infinity).frame(height: 70)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 2) {
                        ForEach(todos.list.ordered) { item in TodoItemRow(item: item, todos: todos) }
                    }
                }
                .frame(height: 70)
            }
            HStack {
                Text(todos.list.open.isEmpty ? "All done" : "\(todos.list.open.count) left")
                    .font(.system(size: 10)).foregroundStyle(style.tertiary)
                Spacer()
                Button("Clear done") { todos.clearFinished() }
                    .disabled(todos.list.finished.isEmpty)
                    .font(.system(size: 11, weight: .medium)).buttonStyle(.plain).foregroundStyle(style.secondary)
            }
        }
        .onAppear { DispatchQueue.main.async { typing = true } }
    }
}

struct TodoItemRow: View {
    @Environment(\.islandStyle) private var style
    let item: TodoItem
    let todos: TodoModel
    @State private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            Button { todos.toggle(item) } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13)).foregroundStyle(item.done ? style.accent : style.tertiary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .help(item.done ? "Mark as not done" : "Mark as done")
            Text(item.title).font(.system(size: 12)).lineLimit(1)
                .strikethrough(item.done, color: style.tertiary)
                .foregroundStyle(item.done ? style.tertiary : style.text)
            Spacer(minLength: 4)
            Button { todos.remove(item) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(style.tertiary)
            }
            .buttonStyle(.plain).opacity(hover ? 1 : 0).help("Delete")
        }
        .padding(.horizontal, 8).frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(style.surface.opacity(hover ? 1 : 0)))
        .onHover { hover = $0 }
    }
}

/// Home row: the next thing to do, with a tick to finish it.
struct TodoHomeRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var todos: TodoModel
    let model: IslandModel

    var body: some View {
        HStack(spacing: 8) {
            if let next = todos.list.open.first {
                Button { todos.toggle(next) } label: {
                    Image(systemName: "circle").font(.system(size: 12)).foregroundStyle(style.tertiary)
                }
                .buttonStyle(.plain).help("Mark as done")
                Text(next.title).font(.system(size: 12, weight: .medium)).foregroundStyle(style.text).lineLimit(1)
                Spacer(minLength: 4)
                if todos.list.open.count > 1 {
                    Text("+\(todos.list.open.count - 1) more").font(.system(size: 11)).foregroundStyle(style.secondary)
                }
            } else {
                Image(systemName: "checklist").font(.system(size: 12)).foregroundStyle(style.tertiary)
                Text("Nothing to do").font(.system(size: 11)).foregroundStyle(style.tertiary)
                Spacer(minLength: 0)
            }
            Button { model.tab = .todo } label: {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(style.tertiary)
            }
            .buttonStyle(.plain).help("Open the list")
        }
        .modifier(RowBackground())
    }
}
