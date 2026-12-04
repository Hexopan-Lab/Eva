import EvaCore
import SwiftUI
import UniformTypeIdentifiers

/// Talking with Eva: every conversation you've had on the left, the one you're in beside it.
struct ChatScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let session: ChatSession
    @Local private var dropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            ChatList()
                .frame(width: 264)
            Rectangle().fill(palette.border).frame(width: 1)
            VStack(spacing: 0) {
                ChatHeader(session: session)
                if session.messages.isEmpty, session.streaming == nil {
                    ChatStart(session: session)
                } else {
                    MessageList(session: session)
                        .id(session.id)
                }
                Composer(session: session)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(ChatBackdrop())
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(palette.cyan, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(palette.cyan.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        Label("Drop files for Eva to read", systemImage: "doc.text.magnifyingglass")
                            .font(EvaFont.title)
                            .foregroundStyle(palette.text)
                    )
                    .padding(16)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in session.addFiles([url]) }
                }
            }
            return true
        }
    }
}

// MARK: - Conversations

/// Every conversation, newest first, with a search that looks inside them too.
private struct ChatList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var renaming: Conversation?
    @Local private var newTitle = ""

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Conversations").font(EvaFont.voice(19, .semibold)).foregroundStyle(palette.text)
                Spacer()
                Button { model.newChat() } label: { Image(systemName: "square.and.pencil") }
                    .buttonStyle(IconButtonStyle())
                    .help("New chat (⌘N)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 12)

            SearchField(placeholder: "Search everything we said", text: $model.searchText)
                .padding(.horizontal, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(groups, id: \.title) { group in
                        Caption(text: group.title)
                            .padding(.horizontal, 10)
                            .padding(.top, 16)
                            .padding(.bottom, 5)
                        ForEach(group.items) { conversation in
                            ConversationRow(conversation: conversation, selected: model.session.id == conversation.id)
                                .contextMenu {
                                    Button(conversation.pinned ? "Unpin" : "Pin") { model.togglePin(conversation) }
                                    Button("Rename…") {
                                        newTitle = conversation.title
                                        renaming = conversation
                                    }
                                    Divider()
                                    Button("Delete", role: .destructive) { model.delete(conversation) }
                                }
                        }
                    }
                    if model.conversations.isEmpty {
                        Text("Everything we talk about is kept here, in my memory on this Mac.")
                            .font(EvaFont.ui(12.5))
                            .foregroundStyle(palette.textTertiary)
                            .lineSpacing(2)
                            .padding(.horizontal, 10)
                            .padding(.top, 18)
                    } else if groups.isEmpty {
                        Text("Nothing we said matches that.")
                            .font(EvaFont.ui(12.5))
                            .foregroundStyle(palette.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.top, 18)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.never)
        }
        .background(palette.sidebar.opacity(0.45))
        .alert("Rename chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Rename") {
                if let renaming { model.rename(renaming, to: newTitle) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private struct Group {
        let title: String
        let items: [Conversation]
    }

    private var groups: [Group] {
        let calendar = Calendar.current
        var pinned: [Conversation] = [], today: [Conversation] = [], yesterday: [Conversation] = [], week: [Conversation] = [], older: [Conversation] = []
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        for conversation in model.filteredConversations {
            if conversation.pinned { pinned.append(conversation) }
            else if calendar.isDateInToday(conversation.updatedAt) { today.append(conversation) }
            else if calendar.isDateInYesterday(conversation.updatedAt) { yesterday.append(conversation) }
            else if conversation.updatedAt > weekAgo { week.append(conversation) }
            else { older.append(conversation) }
        }
        return [Group(title: "Pinned", items: pinned), Group(title: "Today", items: today), Group(title: "Yesterday", items: yesterday),
                Group(title: "This week", items: week), Group(title: "Earlier", items: older)].filter { !$0.items.isEmpty }
    }
}

private struct ConversationRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let conversation: Conversation
    let selected: Bool
    @Local private var hovering = false

    var body: some View {
        Button { model.open(conversation) } label: {
            HStack(spacing: 8) {
                if conversation.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(palette.cyan)
                }
                Text(conversation.title.isEmpty ? "New chat" : conversation.title)
                    .font(EvaFont.ui(13, selected ? .medium : .regular))
                    .foregroundStyle(selected ? palette.text : palette.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if hovering {
                    Button { model.delete(conversation) } label: { Image(systemName: "trash").font(.system(size: 10.5)) }
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.textTertiary)
                        .help("Delete chat")
                } else {
                    Text(Format.sidebarTime(conversation.updatedAt))
                        .font(EvaFont.ui(10.5))
                        .foregroundStyle(palette.textTertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .rowHighlight(selected: selected)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - The conversation

struct ChatHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let session: ChatSession

    var body: some View {
        @Bindable var voice = model.voice
        HStack(spacing: 10) {
            Text(session.isSaved ? session.conversation.title : "New chat")
                .font(EvaFont.ui(14.5, .semibold))
                .foregroundStyle(palette.text)
                .lineLimit(1)
            Spacer(minLength: 12)
            Button { voice.speaksAnswers.toggle(); if !voice.speaksAnswers { voice.stopSpeaking() } } label: {
                Image(systemName: voice.speaksAnswers ? "speaker.wave.2.fill" : "speaker.slash")
                    .foregroundStyle(voice.speaksAnswers ? palette.cyan : palette.textTertiary)
            }
            .buttonStyle(IconButtonStyle())
            .help(voice.speaksAnswers ? "Eva reads her answers aloud. Click to turn off." : "Have Eva read her answers aloud")
            PrivacyPill()
        }
        .padding(.leading, 24)
        .padding(.trailing, 16)
        .frame(height: 56)
    }
}

/// A conversation that hasn't started: Eva, and a few ways to begin.
private struct ChatStart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let session: ChatSession

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            EvaPresence(mood: model.mood, size: 150)
            Text("What's on your mind?")
                .font(EvaFont.voice(26, .semibold))
                .foregroundStyle(palette.text)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
                ForEach(Suggestion.all) { suggestion in
                    Button { session.draft = suggestion.prompt } label: {
                        HStack(spacing: 10) {
                            Image(systemName: suggestion.symbol)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(palette.cyan)
                                .frame(width: 28, height: 28)
                                .background(palette.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            Text(suggestion.title).font(EvaFont.ui(13, .medium)).foregroundStyle(palette.text)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(radius: 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: 520)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Suggestion: Identifiable {
    let id = UUID()
    let symbol: String
    let title: String
    let prompt: String

    static let all: [Suggestion] = [
        Suggestion(symbol: "clock.arrow.circlepath", title: "What did we talk about last?", prompt: "What did we talk about last time? Look in your memory."),
        Suggestion(symbol: "calendar", title: "Plan my week", prompt: "Help me plan my week. Here's what I need to get done:\n"),
        Suggestion(symbol: "heart.text.square", title: "Remember something about me", prompt: "Remember this about me: "),
        Suggestion(symbol: "envelope", title: "Write an email", prompt: "Write a short, friendly email to "),
        Suggestion(symbol: "doc.text.magnifyingglass", title: "Summarize a document", prompt: "Summarize the key points, decisions and next steps of this document."),
        Suggestion(symbol: "lightbulb", title: "Think something through with me", prompt: "Help me think this through: "),
    ]
}

// MARK: - Messages

struct MessageList: View {
    @Environment(\.palette) private var palette
    let session: ChatSession
    @Local private var lastStreamScroll = Date.distantPast

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(session.messages) { message in
                        MessageView(message: message, session: session, isLast: message.id == session.messages.last?.id)
                    }
                    if let streaming = session.streaming {
                        AssistantMessage(message: streaming, session: session, streaming: true, isLast: true)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .frame(maxWidth: 780)
                .padding(.horizontal, 28)
                .padding(.top, 14)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: session.messages.count) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: session.streaming?.text.count) {
                let now = Date()
                guard now.timeIntervalSince(lastStreamScroll) >= 0.15 else { return }
                lastStreamScroll = now
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }
}

struct MessageView: View {
    let message: Message
    let session: ChatSession
    let isLast: Bool

    var body: some View {
        switch message.role {
        case .user: UserMessage(message: message)
        case .assistant: AssistantMessage(message: message, session: session, streaming: false, isLast: isLast)
        case .notice: NoticeMessage(message: message)
        }
    }
}

struct UserMessage: View {
    @Environment(\.palette) private var palette
    let message: Message

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous)
        VStack(alignment: .trailing, spacing: 6) {
            if !message.attachments.isEmpty {
                HStack(spacing: 6) {
                    ForEach(message.attachments, id: \.name) { file in
                        AttachmentChip(name: file.name, truncated: file.truncated)
                    }
                }
            }
            if !message.text.isEmpty {
                Text(message.text)
                    .font(EvaFont.ui(14.5))
                    .foregroundStyle(palette.text)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(palette.cyan.opacity(0.16), in: shape)
                    .overlay(shape.strokeBorder(palette.cyan.opacity(0.22)))
            }
        }
        .frame(maxWidth: 560, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

struct AssistantMessage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let message: Message
    let session: ChatSession
    let streaming: Bool
    let isLast: Bool
    @Local private var hovering = false
    @Local private var showThinking = false
    @Local private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            EvaFace(mood: streaming ? (message.text.isEmpty ? .thinking : .speaking) : .idle, size: 28)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 9) {
                if !message.reasoning.isEmpty, model.developerMode {
                    Button { showThinking.toggle() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "brain").font(.system(size: 11))
                            Text(streaming && message.text.isEmpty ? "Thinking…" : "Thought it through")
                                .font(EvaFont.ui(12, .medium))
                            Image(systemName: showThinking ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                    if showThinking {
                        Text(message.reasoning)
                            .font(EvaFont.ui(12.5))
                            .foregroundStyle(palette.textTertiary)
                            .lineSpacing(2)
                            .textSelection(.enabled)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) { Rectangle().fill(palette.border).frame(width: 2) }
                    }
                }
                if !message.activity.isEmpty {
                    ActivityList(activity: message.activity, detailed: model.developerMode)
                }
                if message.text.isEmpty, streaming {
                    TypingIndicator(label: thinkingLabel)
                } else if !message.text.isEmpty {
                    MarkdownText(text: message.text)
                        .textSelection(.enabled)
                }
                if !streaming {
                    HStack(spacing: 2) {
                        Button { copy() } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                            .help("Copy")
                        Button { model.voice.isSpeaking ? model.voice.stopSpeaking() : model.voice.speak(message.text) } label: {
                            Image(systemName: model.voice.isSpeaking && isLast ? "stop.circle" : "speaker.wave.2")
                        }
                        .help("Read aloud")
                        if isLast {
                            Button { session.retry() } label: { Image(systemName: "arrow.clockwise") }
                                .help("Write this answer again")
                        }
                        if let meta, model.developerMode {
                            Text(meta)
                                .font(EvaFont.mono(10.5, .regular))
                                .foregroundStyle(palette.textTertiary)
                                .padding(.leading, 6)
                        }
                    }
                    .buttonStyle(IconButtonStyle())
                    .opacity(hovering || isLast ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var thinkingLabel: String {
        if case .using(let what) = session.phase { return what }
        if case .loading = model.engine.state { return "Waking up…" }
        return "Thinking…"
    }

    private var meta: String? {
        guard let speed = message.tokensPerSecond else { return nil }
        return String(format: "%.0f tokens/s", speed)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(message.text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// What Eva did while answering. One quiet line each; developer mode adds the details.
struct ActivityList: View {
    @Environment(\.palette) private var palette
    let activity: [ToolActivity]
    let detailed: Bool
    @Local private var expanded: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(activity.enumerated()), id: \.offset) { index, item in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        guard detailed else { return }
                        if expanded.contains(index) { expanded.remove(index) } else { expanded.insert(index) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: item.failed ? "exclamationmark.circle" : Self.symbol(item.tool))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(item.failed ? palette.warning : palette.cyan)
                            Text(item.summary)
                                .font(EvaFont.ui(12.5))
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(2)
                            if detailed {
                                Image(systemName: expanded.contains(index) ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(palette.textTertiary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background((item.failed ? palette.warning : palette.cyan).opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    if detailed, expanded.contains(index), !item.detail.isEmpty {
                        Text(item.detail.suffix(3000))
                            .font(EvaFont.mono(11, .regular))
                            .foregroundStyle(palette.terminalDim)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(palette.terminal, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }

    static func symbol(_ tool: String) -> String {
        switch tool {
        case "list_tasks", "add_task", "complete_task": "checklist"
        case "list_events", "add_event": "calendar"
        case "search_notes", "read_note", "create_note", "append_to_note": "note.text"
        case "remember", "recall", "forget": "sparkles"
        case "fetch_web_page", "search_web": "globe"
        default: "terminal"
        }
    }
}

struct TypingIndicator: View {
    @Environment(\.palette) private var palette
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(palette.cyan)
                .symbolEffect(.variableColor.iterative)
            Text(label)
                .font(EvaFont.ui(13))
                .foregroundStyle(palette.textTertiary)
        }
        .padding(.vertical, 4)
    }
}

struct NoticeMessage: View {
    @Environment(\.palette) private var palette
    let message: Message

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.warning)
                .font(.system(size: 13))
            Text(message.text)
                .font(EvaFont.ui(13))
                .foregroundStyle(palette.text)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(13)
        .panel(radius: 14, tint: palette.warning)
    }
}
