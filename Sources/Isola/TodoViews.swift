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

    /// The tab's content height for this many items (the island is sized from it).
    static func contentHeight(items: Int) -> CGFloat {
        let list = items == 0 ? IslandEmptyState.height
            : IslandMetrics.listHeight(items: items) + IslandMetrics.listSpacing + IslandMetrics.footer
        return IslandMetrics.field + 6 + list
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").font(.system(size: 14)).foregroundStyle(style.accent).frame(width: 16)
                TextField("Add a to-do and press Return", text: $draft)
                    .textFieldStyle(.plain).font(IslandType.body).foregroundStyle(style.text)
                    .focused($typing)
                    .onSubmit { if todos.add(draft) { draft = "" } }
                    .onExitCommand { typing = false; model.expanded = false; model.tab = .home }
            }
            .padding(.horizontal, 10).frame(height: IslandMetrics.field)
            .background(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous).fill(style.surface)
                .shadow(color: style.rowShadow, radius: 1.5, y: 0.5))

            if todos.list.items.isEmpty {
                IslandEmptyState(symbol: "checklist", title: "Nothing on your list.", detail: "Type above and press Return.")
                    .frame(height: IslandEmptyState.height)
            } else {
                VStack(spacing: IslandMetrics.listSpacing) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: IslandMetrics.listSpacing) {
                            ForEach(todos.list.ordered) { item in TodoItemRow(item: item, todos: todos) }
                        }
                    }
                    .frame(height: IslandMetrics.listHeight(items: todos.list.items.count))
                    HStack(spacing: 2) {
                        Text(todos.list.open.isEmpty ? "All done" : "\(todos.list.open.count) left")
                            .font(IslandType.caption).foregroundStyle(style.secondary)
                        Spacer()
                        Button("Clear done") { todos.clearFinished() }
                            .buttonStyle(TextActionStyle())
                            .disabled(todos.list.finished.isEmpty)
                    }
                    // The hover capsule's padding sits outside the content edge.
                    .padding(.trailing, -8)
                    .frame(height: IslandMetrics.footer)
                }
            }
        }
        .onAppear { DispatchQueue.main.async { typing = true } }
    }
}

/// The round tick in front of a to-do. Its glyph sits in the same 16 pt column as the field's ⊕;
/// the click target is 24 pt. Hovering an open item previews the tick.
struct TodoTick: View {
    @Environment(\.islandStyle) private var style
    let done: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.circle.fill" : hover ? "checkmark.circle" : "circle")
                .font(.system(size: 14)).foregroundStyle(done || hover ? style.accent : style.tertiary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16, height: IslandMetrics.iconHit)
                .padding(.horizontal, 4).contentShape(Rectangle()).padding(.horizontal, -4)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(done ? "Mark as not done" : "Mark as done")
    }
}

struct TodoItemRow: View {
    @Environment(\.islandStyle) private var style
    let item: TodoItem
    let todos: TodoModel
    @State private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            TodoTick(done: item.done) { todos.toggle(item) }
            Text(item.title).font(IslandType.bodyEmphasis).lineLimit(1)
                .strikethrough(item.done, color: style.tertiary)
                .foregroundStyle(item.done ? style.tertiary : style.text)
            Spacer(minLength: 4)
            RowIconButton(symbol: "xmark", help: "Delete") { todos.remove(item) }
                .padding(.trailing, -6)
                .opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 10).frame(height: IslandMetrics.listRow)
        .background(RoundedRectangle(cornerRadius: IslandMetrics.rowRadius, style: .continuous).fill(hover ? style.surface : .clear))
        .onHover { hover = $0 }
    }
}

/// Home row: the next thing to do, with a tick to finish it. The rest of the row opens the list.
struct TodoHomeRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var todos: TodoModel
    let model: IslandModel

    var body: some View {
        HStack(spacing: 8) {
            if let next = todos.list.open.first {
                TodoTick(done: false) { todos.toggle(next) }
                Text(next.title).font(IslandType.bodyEmphasis).foregroundStyle(style.text).lineLimit(1)
                Spacer(minLength: 4)
                if todos.list.open.count > 1 {
                    Text("+\(todos.list.open.count - 1) more").font(.system(size: 11)).foregroundStyle(style.secondary)
                }
            } else {
                Image(systemName: "checklist").font(.system(size: 13)).foregroundStyle(style.tertiary).frame(width: 16)
                Text("Nothing to do").font(.system(size: 11)).foregroundStyle(style.secondary)
                Spacer(minLength: 0)
            }
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(style.tertiary)
        }
        .modifier(RowBackground())
        .contentShape(Rectangle())
        .onTapGesture { model.tab = .todo }
        .help("Open the list")
    }
}
