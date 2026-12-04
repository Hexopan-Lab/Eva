import EvaCore
import SwiftUI

/// Eva's home: Eva herself under the sky of the hour, a place to talk to her, and what's
/// going on with her — the day ahead, what's on her mind, what she knows about you.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var todos: [TodoItem] = []
    @Local private var events: [CalendarEvent] = []
    @Local private var entry: JournalEntry?
    @Local private var memories: [Memory] = []
    private let part = DayPart()

    var body: some View {
        ZStack {
            SkyBackdrop(part: part)
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Date().formatted(.dateTime.weekday(.wide)))
                                .font(EvaFont.ui(12, .semibold))
                                .foregroundStyle(palette.textSecondary)
                            Text(Date().formatted(.dateTime.day().month(.wide)))
                                .font(EvaFont.voice(17))
                                .foregroundStyle(palette.text)
                        }
                        Spacer()
                        PrivacyPill()
                    }
                    .padding(.top, 22)

                    Button { model.toggleConversation() } label: {
                        EvaPresence(mood: model.mood, size: 216)
                    }
                    .buttonStyle(.plain)
                    .help("Tap to talk with me out loud")
                    .padding(.top, 2)

                    VStack(spacing: 9) {
                        Text(greeting)
                            .font(EvaFont.voice(36, .semibold))
                            .foregroundStyle(palette.text)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 8) {
                            StatusDot(color: model.mood.color(palette), pulsing: model.mood.isBusy || model.mood == .dreaming)
                            Text(model.presenceLine)
                                .font(EvaFont.ui(14.5))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                    .padding(.top, -4)

                    Composer(session: model.session, prominent: true)
                        .frame(maxWidth: 720)
                        .padding(.top, 26)

                    HStack(alignment: .top, spacing: 14) {
                        today
                        onMyMind
                        whatIKnow
                    }
                    .padding(.top, 26)
                    .padding(.bottom, 30)
                }
                .padding(.horizontal, 34)
                .frame(maxWidth: 1080)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
        }
        .onAppear(perform: reload)
        .onChange(of: model.organizerRevision) { reload() }
        .onChange(of: model.mindRevision) { reload() }
        .onChange(of: model.agentReady) { reload() }
    }

    private var greeting: String {
        let name = model.userName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "\(part.greeting)." : "\(part.greeting), \(name)."
    }

    // MARK: Cards

    private var today: some View {
        let calendar = Calendar.current
        let open = todos.filter { !$0.done }
        let due = open.filter { todo in todo.due.map { $0 < calendar.startOfDay(for: Date()).addingTimeInterval(86_400) } ?? true }
        let coming = events.filter { $0.end > Date() }
        return HomeCard(symbol: "sun.max", title: "Today", tint: palette.warning, action: ("Open to-dos", { model.route = .tasks })) {
            if coming.isEmpty, due.isEmpty {
                quiet("Nothing planned. Tell me what's coming up and I'll keep track of it.")
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(coming.prefix(2)) { event in
                        line(symbol: "calendar", text: event.title, detail: event.allDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened))
                    }
                    ForEach(due.prefix(max(1, 4 - min(coming.count, 2)))) { todo in
                        line(symbol: todo.evaState == .working ? "sparkles" : "circle", text: todo.title,
                             detail: todo.evaState == .working ? "On it" : todo.isOverdue() ? "Overdue" : nil,
                             tint: todo.isOverdue() ? palette.danger : nil)
                    }
                    let more = max(0, due.count - max(1, 4 - min(coming.count, 2)))
                    if more > 0 {
                        Text("and \(more) more").font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
                    }
                }
            }
        }
    }

    private var onMyMind: some View {
        HomeCard(symbol: "moon.stars", title: "On my mind", tint: palette.attention, action: ("Open my journal", { model.route = .mind })) {
            if model.status.doing == "dreaming" {
                quiet("I'm going over what we talked about. I'll write it down in a moment.")
            } else if let entry {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.title).font(EvaFont.voice(17, .semibold)).foregroundStyle(palette.text).lineLimit(2)
                    Text(entry.text).font(EvaFont.ui(13)).foregroundStyle(palette.textSecondary).lineSpacing(2.5).lineLimit(4)
                    if let index = entry.ideas.firstIndex(where: \.isOpen) {
                        IdeaRow(idea: entry.ideas[index]) { accept in model.decide(entry, idea: index, accept: accept) }
                            .padding(.top, 2)
                    } else {
                        Text(Ago.text(entry.createdAt)).font(EvaFont.ui(11)).foregroundStyle(palette.textTertiary)
                    }
                }
            } else {
                quiet("When it's quiet I go over what we talked about, keep what matters and think ahead. You'll find it here.")
            }
        }
    }

    private var whatIKnow: some View {
        HomeCard(symbol: "heart.text.square", title: "What I know about you", tint: palette.cyan, action: ("Open my memory", { model.route = .mind })) {
            if memories.isEmpty {
                quiet("Not much yet. Tell me about yourself — who matters to you, what you're working on — and I'll remember.")
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(memories.prefix(3)) { memory in
                        line(symbol: MemoryKind.symbol(memory.kind), text: memory.text, detail: nil, lines: 2)
                    }
                    if memories.count > 3 {
                        Text("and \(memories.count - 3) more things").font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
                    }
                }
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(EvaFont.ui(13)).foregroundStyle(palette.textTertiary).lineSpacing(2.5).fixedSize(horizontal: false, vertical: true)
    }

    private func line(symbol: String, text: String, detail: String?, tint: Color? = nil, lines: Int = 1) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(tint ?? palette.textTertiary).frame(width: 14)
            Text(text).font(EvaFont.ui(13)).foregroundStyle(palette.text).lineLimit(lines)
            Spacer(minLength: 6)
            if let detail {
                Text(detail).font(EvaFont.ui(11.5, .medium)).foregroundStyle(tint ?? palette.textSecondary).lineLimit(1)
            }
        }
    }

    private func reload() {
        guard model.agentReady else { return }
        Task {
            let start = Calendar.current.startOfDay(for: Date())
            async let foundTodos = try? model.agent.todos()
            async let foundEvents = try? model.agent.events(from: start, to: start.addingTimeInterval(86_400))
            async let foundJournal = try? model.agent.journal()
            async let foundMemories = try? model.agent.memories()
            let (newTodos, newEvents, newJournal, newMemories) = await (foundTodos, foundEvents, foundJournal, foundMemories)
            if let newTodos { todos = newTodos }
            if let newEvents { events = newEvents }
            if let newJournal { entry = newJournal.first }
            if let newMemories { memories = newMemories }
        }
    }
}

/// One of the three cards on Eva's home.
private struct HomeCard<Content: View>: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let title: String
    let tint: Color
    let action: (String, () -> Void)
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title).font(EvaFont.ui(13, .semibold)).foregroundStyle(palette.text)
                Spacer()
            }
            content
            Spacer(minLength: 0)
            Button(action: action.1) {
                HStack(spacing: 4) {
                    Text(action.0)
                    Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold))
                }
                .font(EvaFont.ui(11.5, .medium))
                .foregroundStyle(palette.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
        .panel(radius: 20)
    }
}

/// Something Eva thought of doing, and the user's yes or no.
struct IdeaRow: View {
    @Environment(\.palette) private var palette
    let idea: JournalIdea
    let decide: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Image(systemName: "lightbulb.fill").font(.system(size: 10.5)).foregroundStyle(palette.warning)
                Text(idea.text).font(EvaFont.ui(12.5, .medium)).foregroundStyle(palette.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            switch idea.state {
            case "open":
                HStack(spacing: 6) {
                    Button("Yes, do it") { decide(true) }.buttonStyle(SoftButtonStyle(tint: palette.cyan))
                    Button("Not now") { decide(false) }.buttonStyle(SoftButtonStyle())
                }
            case "accepted":
                Label("On my to-dos", systemImage: "checkmark").font(EvaFont.ui(11.5, .medium)).foregroundStyle(palette.success)
            default:
                Text("Put aside").font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.warning.opacity(0.07), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.warning.opacity(0.16)))
    }
}

/// How each kind of memory is shown.
enum MemoryKind {
    static func symbol(_ kind: String) -> String {
        switch kind {
        case "preference": "heart"
        case "person": "person"
        case "project": "folder"
        case "plan": "flag"
        default: "sparkle"
        }
    }

    static func title(_ kind: String) -> String {
        switch kind {
        case "preference": "Preferences"
        case "person": "People"
        case "project": "Projects"
        case "plan": "Plans"
        default: "Facts"
        }
    }
}
