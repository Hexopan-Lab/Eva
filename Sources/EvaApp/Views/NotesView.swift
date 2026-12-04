import EvaCore
import SwiftUI

/// The user's notes: a list and a page to write on. Eva can search, read, write and add to them.
struct NotesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Local private var notes: [Note] = []
    @Local private var query = ""
    @Local private var selectedId: String?

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Notes").font(EvaFont.voice(19, .semibold)).foregroundStyle(palette.text)
                    Spacer()
                    Button { create() } label: { Image(systemName: "square.and.pencil") }
                        .buttonStyle(IconButtonStyle())
                        .help("New note")
                }
                .padding(.horizontal, 4)
                SearchField(placeholder: "Search notes", text: $query)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(notes) { note in
                            Button { selectedId = note.id } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(note.displayTitle).font(EvaFont.ui(13, .semibold)).foregroundStyle(palette.text).lineLimit(1)
                                    Text(Format.plain(note.body).isEmpty ? "No text" : Format.plain(note.body))
                                        .font(EvaFont.ui(12)).foregroundStyle(palette.textSecondary).lineLimit(2)
                                    Text(Ago.text(note.updatedAt))
                                        .font(EvaFont.ui(10.5)).foregroundStyle(palette.textTertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(11)
                                .rowHighlight(selected: selectedId == note.id, radius: 13)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(.horizontal, 12)
            .padding(.top, 20)
            .frame(width: 284)
            .background(palette.sidebar.opacity(0.45))
            Rectangle().fill(palette.border).frame(width: 1)
            Group {
                if let selectedId, notes.contains(where: { $0.id == selectedId }) {
                    NoteEditor(noteId: selectedId, onSaved: reload) {
                        notes.removeAll { $0.id == selectedId }
                        self.selectedId = nil
                        Task {
                            try? await model.agent.deleteNote(selectedId)
                            reload()
                        }
                    }
                    .id(selectedId)
                } else {
                    VStack(spacing: 4) {
                        EmptyHint(symbol: "note.text", text: notes.isEmpty ? "No notes yet. Write one, or tell me “write this to a note”." : "Pick a note.")
                        Button("New note") { create() }.buttonStyle(GlowButtonStyle())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(ChatBackdrop())
        .onAppear(perform: reload)
        .onChange(of: query) { reload() }
        .onChange(of: model.organizerRevision) { reload() }
    }

    private func reload() {
        Task {
            guard let found = try? await model.agent.notes(matching: query) else { return }
            notes = found
            if selectedId == nil { selectedId = notes.first?.id }
        }
    }

    private func create() {
        let note = Note(title: "")
        query = ""
        notes.insert(note, at: 0)
        selectedId = note.id
        Task {
            try? await model.agent.save(note)
            reload()
        }
    }
}

/// Edits one note; changes are saved a moment after typing stops.
private struct NoteEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let noteId: String
    let onSaved: () -> Void
    let onDelete: () -> Void
    @Local private var note: Note?
    @Local private var title = ""
    @Local private var text = ""
    @Local private var pendingSave: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Title", text: $title)
                    .textFieldStyle(.plain)
                    .font(EvaFont.voice(28, .semibold))
                    .foregroundStyle(palette.text)
                Spacer()
                Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }
                    .buttonStyle(IconButtonStyle())
                    .help("Delete note")
            }
            if let note {
                Text("Edited \(note.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(EvaFont.ui(11.5))
                    .foregroundStyle(palette.textTertiary)
            }
            TextEditor(text: $text)
                .font(EvaFont.ui(14.5))
                .foregroundStyle(palette.text)
                .scrollContentBackground(.hidden)
                .lineSpacing(4)
                .padding(.top, 6)
        }
        .padding(.horizontal, 40)
        .padding(.top, 34)
        .padding(.bottom, 20)
        .frame(maxWidth: 860, alignment: .leading)
        .frame(maxWidth: .infinity)
        .task {
            guard let loaded = try? await model.agent.note(noteId) else { return }
            note = loaded
            title = loaded.title
            text = loaded.body
        }
        .onChange(of: title) { scheduleSave() }
        .onChange(of: text) { scheduleSave() }
        .onDisappear { save() }
        .onChange(of: model.organizerRevision) {
            // Eva may have added to this note.
            Task {
                guard let fresh = try? await model.agent.note(noteId), fresh.body != text, pendingSave == nil else { return }
                note = fresh
                text = fresh.body
            }
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        pendingSave = nil
        guard var changed = note, changed.title != title || changed.body != text else { return }
        changed.title = title
        changed.body = text
        changed.updatedAt = Date()
        note = changed
        Task {
            try? await model.agent.save(changed)
            onSaved()
        }
    }
}
