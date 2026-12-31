import SwiftUI
import PodcastCore

/// What he has typed and not saved, kept on this device only, in case the app ends in the middle.
struct WordsDraft: Codable, Equatable {
    var start: String, text: String
    /// `id`: the note's id for his own words (as before 0.3), else `NoteWriting.id`.
    private static func key(_ id: String) -> String { "words-draft-" + id }
    static func read(_ id: String) -> WordsDraft? {
        guard !Store.isSample else { return nil }
        return UserDefaults.standard.data(forKey: key(id)).flatMap { try? JSONDecoder().decode(WordsDraft.self, from: $0) }
    }
    static func write(_ draft: WordsDraft?, _ id: String) {
        guard !Store.isSample else { return }
        if let draft, let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: key(id)) }
        else { UserDefaults.standard.removeObject(forKey: key(id)) }
    }
}

/// Writing on a note: his own words, a title, or the heard words put right. Enter is a new line in the long ones;
/// Cancel (Escape on the Mac) leaves everything as it was.
struct NoteEditor: View {
    var writing: NoteWriting
    @State private var text: String
    /// The text when he began, also when he began before the app ended.
    @State private var before: String
    @State private var fromLastTime: Bool
    /// The note was removed on another device while he was writing.
    @State private var noteIsGone = false
    /// Names in his correction he wants written that way from now on.
    @State private var taught = Set<String>()
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    private var what: NoteWriting.What { writing.what }

    init(_ writing: NoteWriting, note: Note?) {
        self.writing = writing
        let now = switch writing.what { case .own: note?.ownWords ?? ""; case .title: note?.title ?? ""; case .words: note?.shownWords ?? "" }
        let draft = WordsDraft.read(writing.id)
        _before = State(initialValue: draft?.start ?? now)
        _text = State(initialValue: draft?.text ?? now)
        _fromLastTime = State(initialValue: draft != nil)
    }

    var body: some View {
        NavigationStack {
            field
                .background(Theme.page)
                .safeAreaInset(edge: .top, spacing: 0) { line }
                .safeAreaInset(edge: .bottom, spacing: 0) { if what == .words { lessons } }
                .onChange(of: text) { _, new in WordsDraft.write(new == before ? nil : WordsDraft(start: before, text: new), writing.id) }
                .navigationTitle(what == .own ? "My own words" : what == .title ? "Title" : "Correct a word").inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { WordsDraft.write(nil, writing.id); dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("words-cancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }.mainButton(Theme.note).keyboardShortcut(.return, modifiers: .command).accessibilityIdentifier("words-save")
                    }
                }
        }
        .macSheet(width: 460, height: what == .title ? 160 : 340)
        #if os(iOS)
        .presentationDetents(what == .title ? [.height(210), .medium] : [.medium, .large])
        #endif
        .interactiveDismissDisabled(text != before)
        .onAppear {
            typing = true
            // For a picture: a corrected name.
            if Store.isSample, LaunchArg.has("-teach") { text = text.replacingOccurrences(of: "Quiet Kiln", with: "Quiet Ylva") }
        }
        .screenID("words-screen")
    }

    @ViewBuilder private var field: some View {
        if what == .title {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $text, prompt: Text(appLine), axis: .vertical).lineLimit(1...3)
                    .focused($typing).textFieldStyle(.plain).submitLabel(.done)
                    .onChange(of: text) { _, new in if new.contains("\n") { text = new.replacingOccurrences(of: "\n", with: ""); save() } }
                    .padding(10).background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .accessibilityIdentifier("title-field")
                Text("Empty: the app’s own line is the title.").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 6)
                Spacer(minLength: 0)
            }
            .padding(8)
        } else {
            TextEditor(text: $text).font(.body)
                .focused($typing)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                .padding(8)
                .accessibilityIdentifier("words-editor")
        }
    }
    /// What the title would be without his.
    private var appLine: String { var n = store.data.note(writing.noteID); n?.title = ""; return n?.firstLine ?? "Title" }

    // MARK: What a correction teaches

    /// The names in his correction that the app does not know yet.
    private var learned: [NameFix] {
        guard text != before else { return [] }
        let known = store.data.liveNames
        return NameFix.learned(from: before, to: text).filter { l in !known.contains { Align.key($0.heard) == Align.key(l.heard) && $0.right == l.right } }
    }
    @ViewBuilder private var lessons: some View {
        let list = learned, heard = store.data.note(writing.noteID).flatMap { $0.fixedWords.trimmed.isEmpty ? nil : $0.words }
        if !list.isEmpty || (heard != nil && text != heard) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(list, id: \.heard) { l in
                    Toggle(isOn: Binding(get: { taught.contains(l.heard) }, set: { if $0 { taught.insert(l.heard) } else { taught.remove(l.heard) } })) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Always write “\(l.right)”")
                            Text("when it hears “\(l.heard)”").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .tint(Theme.note).accessibilityIdentifier("words-teach")
                }
                if let heard, text != heard {
                    Button("Put back the words as they were heard", systemImage: "arrow.uturn.backward") { text = heard }.buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("words-as-heard")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8).background(Theme.page)
        }
    }

    private func save() {
        // A newer version of the app has saved the data: the alert is up and the page stays open.
        guard !store.refusesChanges() else { return }
        // Removed on another device meanwhile: the page stays, with his words to copy.
        guard let now = store.data.note(writing.noteID) else { noteIsGone = true; return }
        switch what {
        case .own: store.setOwnWords(now.id, OwnWords.merged(start: before.trimmed, mine: text.trimmed, stored: now.ownWords))
        case .title: guard text.trimmed == before.trimmed || store.setTitle(now.id, text) else { return }
        case .words:
            if text.trimmed != before.trimmed {
                let lessons = learned.filter { taught.contains($0.heard) }
                guard store.setFixedWords(now.id, text) else { return }
                for l in lessons { store.teach(l) }
            }
        }
        WordsDraft.write(nil, writing.id)
        dismiss()
    }

    @ViewBuilder private var line: some View {
        if noteIsGone {
            HStack(spacing: 8) {
                Label("This note was removed on another device.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm)
                Button("Copy my words") { Clipboard.copy(text) }.buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("words-copy")
            }
            .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 4)
            .accessibilityElement(children: .contain).accessibilityIdentifier("words-gone")
        } else if fromLastTime {
            Text("From last time, not saved yet.").font(.subheadline).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 4).accessibilityIdentifier("words-draft")
        }
    }
}
