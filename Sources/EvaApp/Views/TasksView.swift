import EvaCore
import SwiftUI

/// The user's to-dos. Eva reads and changes the same list with her tools, and takes each one
/// herself when it's due.
struct TasksView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var todos: [TodoItem] = []
    @Local private var newTitle = ""
    @Local private var newDue = Due()
    @FocusState private var adding: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(title: "To-dos", subtitle: model.evaDoesTasks
                    ? "I take each one when it's due, right away if it has no time. What only you can do, I remind you of."
                    : "Your list. You can also just tell me: “Remind me to call the bank tomorrow at 10.”")
                HStack(spacing: 11) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(palette.cyan).font(.system(size: 17))
                    TextField("Add a to-do", text: $newTitle)
                        .textFieldStyle(.plain)
                        .font(EvaFont.ui(14.5))
                        .foregroundStyle(palette.text)
                        .focused($adding)
                        .onSubmit(add)
                    DueMenu(due: $newDue)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .panel(radius: 18, tint: adding ? palette.cyan : nil)

                ForEach(sections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 7) {
                            Caption(text: section.title)
                            Text("\(section.items.count)").font(EvaFont.mono(10)).foregroundStyle(palette.textTertiary)
                        }
                        VStack(spacing: 0) {
                            ForEach(section.items) { todo in
                                TodoRow(todo: todo, onChange: save, onDelete: delete, onRetry: retry)
                                if todo.id != section.items.last?.id {
                                    Rectangle().fill(palette.border).frame(height: 1).padding(.leading, 44)
                                }
                            }
                        }
                        .panel(radius: 18)
                    }
                }
                if todos.isEmpty {
                    EmptyHint(symbol: "checklist", text: "Nothing to do. Enjoy it, or add something above.")
                }
            }
            .padding(.horizontal, 36)
            .padding(.top, 40)
            .padding(.bottom, 40)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(ChatBackdrop())
        .onAppear(perform: reload)
        .onChange(of: model.organizerRevision) { reload() }
    }

    private struct Section {
        let title: String
        let items: [TodoItem]
    }

    private var sections: [Section] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let open = todos.filter { !$0.done }
        return [
            Section(title: "Overdue", items: open.filter { $0.isOverdue() }),
            Section(title: "Today", items: open.filter { $0.due.map { calendar.isDate($0, inSameDayAs: today) } ?? false }),
            Section(title: "Upcoming", items: open.filter { ($0.due ?? .distantPast) > today && !calendar.isDate($0.due ?? today, inSameDayAs: today) }),
            Section(title: "Anytime", items: open.filter { $0.due == nil }),
            Section(title: "Done", items: todos.filter(\.done)),
        ].filter { !$0.items.isEmpty }
    }

    private func reload() {
        Task {
            if let found = try? await model.agent.todos() { todos = found }
        }
    }

    private func add() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let todo = TodoItem(title: title, due: newDue.date, hasTime: newDue.hasTime)
        newTitle = ""
        newDue = Due()
        adding = true
        todos.insert(todo, at: 0)
        save(todo)
    }

    private func save(_ todo: TodoItem) {
        if let index = todos.firstIndex(where: { $0.id == todo.id }) { todos[index] = todo }
        Task {
            try? await model.agent.save(todo)
            reload()
        }
    }

    private func delete(_ todo: TodoItem) {
        todos.removeAll { $0.id == todo.id }
        Task {
            try? await model.agent.deleteTodo(todo.id)
            reload()
        }
    }

    /// Lets Eva take it again (after a failure, or one she left for the user).
    private func retry(_ todo: TodoItem) {
        var todo = todo
        todo.evaState = .waiting
        todo.result = ""
        todo.done = false
        todo.doneAt = nil
        save(todo)
    }
}

private struct TodoRow: View {
    @Environment(\.palette) private var palette
    let todo: TodoItem
    let onChange: (TodoItem) -> Void
    let onDelete: (TodoItem) -> Void
    let onRetry: (TodoItem) -> Void
    @Local private var hovering = false
    @Local private var title = ""
    @Local private var showResult = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            row
            evaLine
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onAppear { title = todo.title }
        .onChange(of: todo.title) { title = todo.title }
    }

    /// What Eva is doing with this to-do.
    @ViewBuilder
    private var evaLine: some View {
        switch todo.evaState {
        case .waiting where !todo.done:
            if let due = todo.due, due > Date() {
                status("clock", "I'll take it \(Self.dueLabel(due, hasTime: todo.hasTime).lowercased())", palette.textTertiary)
            }
        case .working:
            HStack(spacing: 7) {
                StatusDot(color: palette.cyan, pulsing: true)
                Text("I'm on it…").font(EvaFont.ui(12, .medium)).foregroundStyle(palette.cyan)
            }
            .padding(.leading, 32)
        case .done:
            VStack(alignment: .leading, spacing: 5) {
                Button { showResult.toggle() } label: {
                    status("sparkles", showResult ? "Done by Eva" : "Done by Eva · see what she did", palette.success)
                }
                .buttonStyle(.plain)
                if showResult {
                    MarkdownText(text: todo.result, size: 13)
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.recessed, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .padding(.leading, 32)
                }
            }
        case .forYou:
            HStack(spacing: 8) {
                status("person.fill", "For you: \(todo.result)", palette.attention)
                if hovering { Button("Ask Eva again") { onRetry(todo) }.buttonStyle(SoftButtonStyle()) }
            }
        case .failed:
            HStack(spacing: 8) {
                status("exclamationmark.triangle", "I couldn't do it: \(todo.result)", palette.warning)
                Button("Try again") { onRetry(todo) }.buttonStyle(SoftButtonStyle())
            }
        default:
            EmptyView()
        }
    }

    private func status(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(EvaFont.ui(12))
            .foregroundStyle(color)
            .lineLimit(2)
            .padding(.leading, 32)
    }

    private var row: some View {
        HStack(spacing: 12) {
            Button {
                var changed = todo
                changed.done.toggle()
                changed.doneAt = changed.done ? Date() : nil
                onChange(changed)
            } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: .light))
                    .foregroundStyle(todo.done ? palette.success : palette.textTertiary)
            }
            .buttonStyle(.plain)
            TextField("To-do", text: $title)
                .textFieldStyle(.plain)
                .font(EvaFont.ui(14.5))
                .foregroundStyle(todo.done ? palette.textTertiary : palette.text)
                .strikethrough(todo.done, color: palette.textTertiary)
                .onSubmit(rename)
            Spacer(minLength: 8)
            if let due = todo.due {
                Text(Self.dueLabel(due, hasTime: todo.hasTime))
                    .font(EvaFont.ui(11.5, .medium))
                    .foregroundStyle(todo.isOverdue() ? palette.danger : palette.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background((todo.isOverdue() ? palette.danger : palette.text).opacity(0.08), in: Capsule())
            }
            if hovering {
                DueMenu(due: Binding(get: { Due(date: todo.due, hasTime: todo.hasTime) }, set: { due in
                    var changed = todo
                    changed.due = due.date
                    changed.hasTime = due.hasTime
                    if changed.evaState != .working, !changed.done { changed.evaState = .waiting }
                    onChange(changed)
                }))
                Button { onDelete(todo) } label: { Image(systemName: "trash").font(.system(size: 11.5)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.textTertiary)
                    .help("Delete")
            }
        }
    }

    private func rename() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != todo.title else { return }
        var changed = todo
        changed.title = trimmed
        onChange(changed)
    }

    static func dueLabel(_ date: Date, hasTime: Bool) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(date) { day = "Today" }
        else if calendar.isDateInTomorrow(date) { day = "Tomorrow" }
        else if calendar.isDateInYesterday(date) { day = "Yesterday" }
        else { day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
        return hasTime ? "\(day) at \(date.formatted(date: .omitted, time: .shortened))" : day
    }
}

/// When a to-do is due: a day, or a day and a time.
struct Due: Equatable {
    var date: Date?
    var hasTime = false
}

/// Picks when a to-do is due, with quick choices and an exact date and time.
struct DueMenu: View {
    @Environment(\.palette) private var palette
    @Binding var due: Due
    @Local private var picking = false
    @Local private var picked = Date()

    var body: some View {
        Menu {
            Button("In an hour") { due = Due(date: Date().addingTimeInterval(3600), hasTime: true) }
            Button("This evening at 18:00") { due = Due(date: at(18, daysFromNow: 0), hasTime: true) }
            Button("Tomorrow morning at 9:00") { due = Due(date: at(9, daysFromNow: 1), hasTime: true) }
            Button("Tomorrow") { due = Due(date: Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))) }
            Button("Next week") { due = Due(date: Calendar.current.startOfDay(for: Date().addingTimeInterval(7 * 86_400))) }
            Button("Pick a date and time…") {
                picked = due.date ?? Date().addingTimeInterval(3600)
                picking = true
            }
            if due.date != nil {
                Divider()
                Button("No due date") { due = Due() }
            }
        } label: {
            Label(due.date.map { label($0) } ?? "When", systemImage: "clock")
                .font(EvaFont.ui(12))
                .foregroundStyle(due.date == nil ? palette.textTertiary : palette.cyan)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .popover(isPresented: $picking) {
            VStack(alignment: .trailing, spacing: 10) {
                DatePicker("When", selection: $picked)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                Button("Set") {
                    due = Due(date: picked, hasTime: true)
                    picking = false
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
    }

    private func label(_ date: Date) -> String {
        due.hasTime ? date.formatted(.dateTime.day().month(.abbreviated).hour().minute()) : date.formatted(.dateTime.day().month(.abbreviated))
    }

    private func at(_ hour: Int, daysFromNow days: Int) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: days, to: Date()) ?? Date()
        let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        // "This evening" after 18:00 means tomorrow evening.
        return time < Date() ? time.addingTimeInterval(86_400) : time
    }
}
