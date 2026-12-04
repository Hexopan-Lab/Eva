import EvaCore
import SwiftUI

/// Eva's mind, open to the user: her journal (what she wrote while going over the day, and
/// what she thought of doing) and her memory (what she knows about them). Everything here
/// can be read, corrected and deleted.
struct MindView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var journal: [JournalEntry] = []
    @Local private var memories: [Memory] = []
    @Local private var newMemory = ""
    @Local private var filter: String?
    @Local private var confirmForget = false
    @FocusState private var adding: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .bottom, spacing: 16) {
                    PageHeader(title: "My mind", subtitle: "What I remember about you and what I've been thinking. It all lives in my memory on this Mac, and it's yours: correct me, or have me forget.")
                    Spacer(minLength: 12)
                    VStack(alignment: .trailing, spacing: 7) {
                        Button { model.dreamNow() } label: {
                            Label(dreaming ? "Thinking it over…" : "Think it over now", systemImage: "moon.stars.fill")
                        }
                        .buttonStyle(GlowButtonStyle())
                        .disabled(dreaming || !model.agentReady)
                        Text(statusLine).font(EvaFont.ui(11.5)).foregroundStyle(palette.textTertiary)
                    }
                }
                HStack(alignment: .top, spacing: 22) {
                    journalColumn
                    memoryColumn
                        .frame(width: 372)
                }
            }
            .padding(.horizontal, 36)
            .padding(.top, 40)
            .padding(.bottom, 40)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(SkyBackdrop(part: .night))
        .onAppear(perform: reload)
        .onChange(of: model.mindRevision) { reload() }
        .onChange(of: model.agentReady) { reload() }
        .confirmationDialog("Forget everything I know about you?", isPresented: $confirmForget) {
            Button("Forget it all", role: .destructive) {
                memories = []
                journal = []
                Task {
                    try? await model.agent.forgetEverything()
                    model.mindRevision += 1
                }
            }
        } message: {
            Text("My memories of you and my journal are deleted for good. Your chats, to-dos, calendar and notes stay.")
        }
    }

    private var dreaming: Bool { model.status.doing == "dreaming" }

    private var statusLine: String {
        if !model.dreamsEnabled { return "Going over the day is switched off in Settings." }
        let waiting = model.status.undreamt
        let last = model.status.lastDreamAt.map { "I last went over things \(Ago.text($0))." } ?? "I haven't gone over anything yet."
        if waiting > 0 { return "\(last) \(waiting) new thing\(waiting == 1 ? "" : "s") you said to go over." }
        return last
    }

    // MARK: Journal

    private var journalColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            Caption(text: "Journal")
            if journal.isEmpty {
                VStack(spacing: 0) {
                    EmptyHint(symbol: "moon.stars", text: "Nothing written yet. After we've talked and it's been quiet for a while, I go over the day: I keep what matters, write a few lines here, and think of what I could do for you next.")
                }
                .frame(maxWidth: .infinity)
                .panel()
            }
            ForEach(journal) { entry in
                JournalCard(entry: entry, decide: { index, accept in
                    if let position = journal.firstIndex(where: { $0.id == entry.id }), journal[position].ideas.indices.contains(index) {
                        journal[position].ideas[index].state = accept ? "accepted" : "dismissed"
                    }
                    model.decide(entry, idea: index, accept: accept)
                }, delete: {
                    journal.removeAll { $0.id == entry.id }
                    Task {
                        try? await model.agent.deleteJournalEntry(entry.id)
                        model.mindRevision += 1
                    }
                })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Memory

    private var memoryColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Caption(text: "What I know about you")
                Spacer()
                Text("\(memories.count)").font(EvaFont.mono(10.5)).foregroundStyle(palette.textTertiary)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(palette.cyan).font(.system(size: 15))
                    TextField("Tell me something to remember", text: $newMemory)
                        .textFieldStyle(.plain)
                        .font(EvaFont.ui(13.5))
                        .foregroundStyle(palette.text)
                        .focused($adding)
                        .onSubmit(add)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(palette.recessed, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(adding ? palette.cyan.opacity(0.45) : palette.border))

                if kinds.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            chip("All", selected: filter == nil) { filter = nil }
                            ForEach(kinds, id: \.self) { kind in
                                chip(MemoryKind.title(kind), selected: filter == kind) { filter = kind }
                            }
                        }
                    }
                }

                if memories.isEmpty {
                    Text("Nothing yet. I pick things up as we talk — who matters to you, what you're working on, how you like things — and you can tell me directly here.")
                        .font(EvaFont.ui(13))
                        .foregroundStyle(palette.textTertiary)
                        .lineSpacing(2.5)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 2) {
                        ForEach(shown) { memory in
                            MemoryRow(memory: memory, save: save, delete: delete)
                        }
                    }
                }
            }
            .padding(14)
            .panel()

            if !memories.isEmpty || !journal.isEmpty {
                Button("Forget everything…") { confirmForget = true }
                    .buttonStyle(SoftButtonStyle(tint: palette.danger))
            }
        }
    }

    private var kinds: [String] {
        Memory.kinds.filter { kind in memories.contains { $0.kind == kind } }
    }

    private var shown: [Memory] {
        guard let filter else { return memories }
        return memories.filter { $0.kind == filter }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(EvaFont.ui(11.5, selected ? .semibold : .medium))
                .foregroundStyle(selected ? palette.cyan : palette.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background((selected ? palette.cyan : palette.text).opacity(selected ? 0.15 : 0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func reload() {
        guard model.agentReady else { return }
        Task {
            async let foundJournal = try? model.agent.journal()
            async let foundMemories = try? model.agent.memories()
            let (newJournal, newMemories) = await (foundJournal, foundMemories)
            if let newJournal { journal = newJournal }
            if let newMemories { memories = newMemories }
        }
    }

    private func add() {
        let text = newMemory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let memory = Memory(text: text, source: "user")
        newMemory = ""
        adding = true
        memories.insert(memory, at: 0)
        save(memory)
    }

    private func save(_ memory: Memory) {
        if let index = memories.firstIndex(where: { $0.id == memory.id }) { memories[index] = memory }
        Task {
            try? await model.agent.save(memory)
            model.mindRevision += 1
        }
    }

    private func delete(_ memory: Memory) {
        memories.removeAll { $0.id == memory.id }
        Task {
            try? await model.agent.deleteMemory(memory.id)
            model.mindRevision += 1
        }
    }
}

private struct JournalCard: View {
    @Environment(\.palette) private var palette
    let entry: JournalEntry
    let decide: (Int, Bool) -> Void
    let delete: () -> Void
    @Local private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: entry.kind == "dream" ? "moon.stars.fill" : "sparkle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.attention)
                Text(entry.createdAt.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(EvaFont.ui(11.5, .medium))
                    .foregroundStyle(palette.textTertiary)
                Spacer()
                if hovering {
                    Button(action: delete) { Image(systemName: "trash").font(.system(size: 11)) }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.textTertiary)
                        .help("Delete this entry")
                }
            }
            Text(entry.title).font(EvaFont.voice(22, .semibold)).foregroundStyle(palette.text)
            Text(entry.text)
                .font(EvaFont.voice(15))
                .foregroundStyle(palette.textSecondary)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if entry.learned > 0 {
                Label("Kept \(entry.learned) new thing\(entry.learned == 1 ? "" : "s") about you", systemImage: "heart.text.square")
                    .font(EvaFont.ui(11.5, .medium))
                    .foregroundStyle(palette.cyan)
            }
            ForEach(Array(entry.ideas.enumerated()), id: \.offset) { index, idea in
                IdeaRow(idea: idea) { accept in decide(index, accept) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
        .onHover { hovering = $0 }
    }
}

private struct MemoryRow: View {
    @Environment(\.palette) private var palette
    let memory: Memory
    let save: (Memory) -> Void
    let delete: (Memory) -> Void
    @Local private var hovering = false
    @Local private var editing = false
    @Local private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: MemoryKind.symbol(memory.kind))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(memory.pinned ? palette.cyan : palette.textTertiary)
                .frame(width: 15)
            if editing {
                TextField("Memory", text: $text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(EvaFont.ui(13))
                    .foregroundStyle(palette.text)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { if !focused { commit() } }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(memory.text)
                        .font(EvaFont.ui(13))
                        .foregroundStyle(palette.text)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(origin)
                        .font(EvaFont.ui(10.5))
                        .foregroundStyle(palette.textTertiary)
                }
            }
            Spacer(minLength: 4)
            if hovering || memory.pinned, !editing {
                Button {
                    var changed = memory
                    changed.pinned.toggle()
                    save(changed)
                } label: { Image(systemName: memory.pinned ? "pin.fill" : "pin").font(.system(size: 10.5)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(memory.pinned ? palette.cyan : palette.textTertiary)
                    .help(memory.pinned ? "Always on my mind. Click to unpin." : "Keep this on my mind in every conversation")
            }
            if hovering, !editing {
                Button {
                    text = memory.text
                    editing = true
                    focused = true
                } label: { Image(systemName: "pencil").font(.system(size: 10.5)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.textTertiary)
                    .help("Correct me")
                Button { delete(memory) } label: { Image(systemName: "trash").font(.system(size: 10.5)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.textTertiary)
                    .help("Forget this")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .rowHighlight()
        .onHover { hovering = $0 }
    }

    private var origin: String {
        let how = switch memory.source {
        case "dream": "I kept this while going over the day"
        case "user": "You told me here"
        default: "You told me while we talked"
        }
        return "\(how) · \(Ago.text(memory.updatedAt))"
    }

    private func commit() {
        guard editing else { return }
        editing = false
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != memory.text else { return }
        var changed = memory
        changed.text = trimmed
        save(changed)
    }
}
