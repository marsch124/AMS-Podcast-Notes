import SwiftUI
import PodcastCore

/// One note: its one line as the heading, where it is from, "Play this bit again", the words, what he said right
/// after the press, his own words, and what can be done with it (copy, share, to PARAGON, remove).
struct NoteScreen: View {
    var noteID: String
    var onRemoved: () -> Void = {}

    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(Feeds.self) private var feeds
    @Environment(NoteMaker.self) private var noteMaker
    @Environment(Clips.self) private var clips
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @State private var asksRemove = false
    @State private var paragonLine: String?

    var body: some View {
        Group {
            if let note = store.data.note(noteID) {
                page(note)
            } else {
                Text("This note is not here any more.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("note-gone")
            }
        }
        .background(Theme.page)
        .navigationTitle("Note").inlineTitle()
        .screenID("note-screen")
    }

    /// Apple's grouped form. On top the episode it is from, then its line, what can be done with it, and the words.
    private func page(_ note: Note) -> some View {
        Form {
            Section {
                head(note).listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)).listRowBackground(Color.clear)
            }
            Section {
                if !note.words.trimmed.isEmpty { Text(note.words).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-words-text") }
                if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status, lines: nil) }
                if canTryAgain(note) {
                    Button("Try again", systemImage: "arrow.clockwise") { noteMaker.retry(note.id) }.accessibilityIdentifier("note-retry")
                }
            } header: { SmallHeading(text: "The words", colour: Theme.note).accessibilityIdentifier("note-words") }
            comment(note)
            Section {
                if !note.ownWords.trimmed.isEmpty { Text(note.ownWords).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-own-text") }
                Button(note.ownWords.trimmed.isEmpty ? "Write" : "Change", systemImage: "square.and.pencil") { desk.writing = NoteWriting(id: note.id) }.accessibilityIdentifier("note-own-edit")
            } header: { SmallHeading(text: "My own words", colour: Theme.note) }
        }
        .formStyle(.grouped).compactSections().contentMargins(.top, 4, for: .scrollContent)
        #if os(macOS)
        .buttonStyle(.borderless)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { ShareLink(item: ShareText.text(note)).accessibilityIdentifier("note-share") }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Remove", systemImage: "trash") { asksRemove = true }.accessibilityIdentifier("note-remove")
                } label: { Label("More", systemImage: "ellipsis") }.accessibilityIdentifier("note-more")
            }
        }
        .tint(Theme.note)
        .onAppear { if PictureArgs.sheet("words") { desk.writing = NoteWriting(id: note.id) } }
        .confirmationDialog("Remove this note?", isPresented: $asksRemove, titleVisibility: .visible) {
            Button("Remove") {
                if clips.isPlaying(note) { clips.stop() }
                if store.removeNote(note.id) { onRemoved() }
            }
            .accessibilityIdentifier("note-remove-yes")
            Button("Cancel", role: .cancel) {}
        } message: { Text("You can undo it for 10 seconds.") }
    }

    /// Failed or sound only; or left waiting for an hour (by a phone that is gone, for example). Only a device that listens can do it.
    private func canTryAgain(_ note: Note) -> Bool {
        #if os(iOS)
        switch note.state {
        case .ready: false
        case .failed, .soundOnly: true
        case .waitingForSound, .makingWords: Date().timeIntervalSince(note.pressedAt) > 3600
        }
        #else
        false
        #endif
    }

    // MARK: The top of the page

    private func head(_ note: Note) -> some View {
        let playing = clips.isPlaying(note) && !clips.isPlayingComment, has = !note.clipFile.isEmpty
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Artwork(address: store.data.show(note.showID)?.artwork ?? "", seed: note.showTitle, size: 52, colour: Theme.shows)
                VStack(alignment: .leading, spacing: 1) {
                    Text(note.episodeTitle).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text([note.showTitle, note.span].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).accessibilityIdentifier("note-source")
                }
            }
            Text(note.firstLine ?? "Note at " + TimeText.text(note.from)).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("note-heading")
            HStack(spacing: 8) {
                tile(playing ? "Stop" : "Play", playing ? "stop.fill" : "play.fill", Theme.listen) { if playing { clips.stop() } else { clips.play(note) } }
                    .opacity(has ? 1 : 0.45).allowsHitTesting(has)
                    .accessibilityLabel(playing ? "Stop" : "Play this bit again").accessibilityHint(has ? "" : "Not ready yet").accessibilityIdentifier("note-play")
                tile("Copy", "doc.on.doc.fill", Theme.note) { Clipboard.copy(ShareText.text(note)); store.say("Copied") }.accessibilityIdentifier("note-copy")
                tile("PARAGON", "arrow.up.forward.app.fill", Theme.note) { toParagon(note) }.accessibilityLabel("To PARAGON").accessibilityIdentifier("note-paragon")
                #if os(iOS)
                tile("Episode", "headphones", Theme.note) { openEpisode(note) }.accessibilityLabel("Open the episode here").accessibilityIdentifier("note-open-episode")
                #endif
            }
            if !has { quiet("The sound bit is not ready yet.", "note-no-sound") }
            // Mostly a wait ("Still coming from iCloud"), so plain grey words without the red mark.
            if let problem = clips.problem { quiet(problem, "note-sound-problem") }
            if let paragonLine { quiet(paragonLine, "note-paragon-line") }
        }
        .buttonStyle(.plain)
    }
    private func quiet(_ text: String, _ id: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(id)
    }
    /// One thing to do with the note: its symbol over its word, all of the same width.
    private func tile(_ word: String, _ symbol: String, _ colour: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(spacing: 2) { Image(systemName: symbol).font(.title3).frame(minHeight: 24); Text(word).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
                .foregroundStyle(Theme.ink(colour, scheme)).frame(maxWidth: 120, minHeight: 50)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: What he said right after the press

    @ViewBuilder private func comment(_ note: Note) -> some View {
        let waiting = note.comment.trimmed.isEmpty ? noteMaker.commentLine(for: note) : nil
        if !note.comment.trimmed.isEmpty || waiting != nil {
            Section {
                if let waiting { quiet(waiting, "note-comment-waits") } else {
                    Text(note.comment).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-comment-text")
                    if clips.hasComment(note) {
                        let on = clips.isPlaying(note) && clips.isPlayingComment
                        Button(on ? "Stop" : "Play my comment", systemImage: on ? "stop.fill" : "play.fill") { if on { clips.stop() } else { clips.playComment(note) } }
                            .tint(Theme.listen).accessibilityIdentifier("note-comment-play")
                    }
                }
            } header: { SmallHeading(text: "What I said", colour: Theme.note).accessibilityIdentifier("note-comment") }
        }
    }

    private func toParagon(_ note: Note) {
        guard let url = URL(string: Paragon.captureLink(ShareText.paragonText(note))) else { paragonLine = "PARAGON is not on this device"; return }
        openURL(url) { opened in paragonLine = opened ? nil : "PARAGON is not on this device" }
    }

    /// Plays the episode from where the note starts, and shows the player.
    private func openEpisode(_ note: Note) {
        if let mark = store.data.episode(note.episodeID) { player.play(mark, at: note.from) }
        else if let episode = feeds.episode(note.episodeID) { player.play(episode, at: note.from) }
        else { store.say("This episode is not in your shows any more."); return }
        desk.showsPlayer = true
    }
}

/// What he has typed and not saved, kept on this device only, in case the app ends in the middle.
struct WordsDraft: Codable, Equatable {
    var start: String, text: String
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

/// His own words for a note. Enter is a new line; Cancel (Escape on the Mac) leaves them as they were.
struct OwnWordsEditor: View {
    var noteID: String
    @State private var text: String
    /// The words when he began, also when he began before the app ended.
    @State private var before: String
    @State private var fromLastTime: Bool
    /// The note was removed on another device while he was writing.
    @State private var noteIsGone = false
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool

    init(noteID: String, text: String) {
        self.noteID = noteID
        let draft = WordsDraft.read(noteID)
        _before = State(initialValue: draft?.start ?? text)
        _text = State(initialValue: draft?.text ?? text)
        _fromLastTime = State(initialValue: draft != nil)
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .focused($typing)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                .padding(8)
                .background(Theme.page)
                .accessibilityIdentifier("words-editor")
                .safeAreaInset(edge: .top, spacing: 0) { line }
                .onChange(of: text) { _, new in WordsDraft.write(new == before ? nil : WordsDraft(start: before, text: new), noteID) }
                .navigationTitle("My own words").inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { WordsDraft.write(nil, noteID); dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("words-cancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }.mainButton(Theme.note).keyboardShortcut(.return, modifiers: .command).accessibilityIdentifier("words-save")
                    }
                }
        }
        .macSheet(width: 460, height: 340)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
        .interactiveDismissDisabled(text != before)
        .onAppear { typing = true }
        .screenID("words-screen")
    }

    private func save() {
        // A newer version of the app has saved the data: the alert is up and the page stays open.
        guard !store.refusesChanges() else { return }
        // Removed on another device meanwhile: the page stays, with his words to copy.
        guard let now = store.data.note(noteID) else { noteIsGone = true; return }
        store.setOwnWords(noteID, OwnWords.merged(start: before.trimmed, mine: text.trimmed, stored: now.ownWords))
        WordsDraft.write(nil, noteID)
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
