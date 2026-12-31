import SwiftUI
import PodcastCore

/// One note: its one line as the heading, where it is from, "Play this bit again", the words, what he said right
/// after the press, his own words, and what can be done with it (copy, share, to PARAGON, remove).
struct NoteScreen: View {
    var noteID: String
    /// iPhone: a page of its own with a title. iPad and Mac: the right half of Notes.
    var titled = true
    var onRemoved: () -> Void = {}

    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(Feeds.self) private var feeds
    @Environment(NoteMaker.self) private var noteMaker
    @Environment(Clips.self) private var clips
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @State private var editing = PictureArgs.sheet("words")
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
        .navigationTitle(titled ? "Note" : "Notes").inlineTitle()
        .screenID("note-screen")
    }

    @ViewBuilder private func page(_ note: Note) -> some View {
        #if os(iOS)
        if titled { applePage(note) } else { widePage(note) }
        #else
        widePage(note)
        #endif
    }

    #if os(iOS)
    /// iPhone: Apple's grouped list. On top the episode it is from, then its line, the four things to do with it, and the words.
    private func applePage(_ note: Note) -> some View {
        let playing = clips.isPlaying(note) && !clips.isPlayingComment
        return List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Artwork(seed: note.showTitle, size: 52)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(note.episodeTitle).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text(note.showTitle + " · " + TimeText.text(note.from)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Text(note.firstLine ?? "Note at " + TimeText.text(note.from)).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("note-heading")
                    HStack(spacing: 8) {
                        tile(playing ? "Stop" : "Play", playing ? "stop.fill" : "play.fill", Theme.listen) { if playing { clips.stop() } else { clips.play(note) } }.accessibilityIdentifier("note-play")
                        tile("Copy", "doc.on.doc.fill", Theme.note) { Clipboard.copy(ShareText.text(note)); store.say("Copied") }.accessibilityIdentifier("note-copy")
                        tile("PARAGON", "arrow.up.forward.app.fill", Theme.note) { toParagon(note) }.accessibilityIdentifier("note-paragon")
                        tile("Episode", "headphones", Theme.note) { openEpisode(note); desk.showsPlayer = true }.accessibilityIdentifier("note-open-episode")
                    }
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)).listRowBackground(Color.clear)
            }
            Section("The words") {
                if !note.words.trimmed.isEmpty { Text(note.words).textSelection(.enabled).accessibilityIdentifier("note-words-text") }
                if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status) }
                if canTryAgain(note) { Button("Try again", systemImage: "arrow.clockwise") { noteMaker.retry(note.id) } }
            }
            if !note.comment.trimmed.isEmpty { Section("What I said") { Text(note.comment).textSelection(.enabled) } }
            Section("My own words") {
                if !note.ownWords.trimmed.isEmpty { Text(note.ownWords).textSelection(.enabled) }
                Button(note.ownWords.trimmed.isEmpty ? "Write" : "Change", systemImage: "square.and.pencil") { editing = true }.accessibilityIdentifier("note-own-edit")
            }
        }
        .headerProminence(.increased).contentMargins(.top, 4, for: .scrollContent).listSectionSpacing(.compact)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { ShareLink(item: ShareText.text(note)) }
            ToolbarItem(placement: .primaryAction) {
                Menu { Button("Remove", systemImage: "trash") { asksRemove = true } } label: { Label("More", systemImage: "ellipsis") }
            }
        }
        .tint(Theme.note)
    }
    /// One thing to do with the note: its symbol over its word, four of the same width.
    private func tile(_ word: String, _ symbol: String, _ colour: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(spacing: 3) { Image(systemName: symbol).font(.title3).frame(height: 24); Text(word).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8) }
                .foregroundStyle(Theme.ink(colour, scheme)).frame(maxWidth: .infinity, minHeight: 56)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
    #endif

    private func widePage(_ note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.firstLine ?? "Note at " + TimeText.text(note.from)).font(.title3.weight(.semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("note-heading")
                    Text([note.episodeTitle, note.showTitle, note.span].filter { !$0.trimmed.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-source")
                }
                play(note)
                card("The words", id: "note-words") {
                    if !note.words.trimmed.isEmpty {
                        Text(note.words).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-words-text")
                    }
                    if let status = noteMaker.line(for: note) {
                        NoteStatus(note: note, text: status)
                        if canTryAgain(note) {
                            Button { noteMaker.retry(note.id) } label: { Label("Try again", systemImage: "arrow.clockwise") }
                                .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-retry")
                        }
                    }
                }
                if !note.comment.trimmed.isEmpty {
                    card("What I said", id: "note-comment") {
                        Text(note.comment).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-comment-text")
                        if clips.hasComment(note) {
                            let on = clips.isPlaying(note) && clips.isPlayingComment
                            Button { if on { clips.stop() } else { clips.playComment(note) } } label: { Label(on ? "Stop" : "Play my comment", systemImage: on ? "stop.fill" : "play.fill") }
                                .buttonStyle(SoftButton(colour: Theme.listen)).fixedSize().accessibilityIdentifier("note-comment-play")
                        }
                    }
                }
                if note.comment.trimmed.isEmpty, let waiting = noteMaker.commentLine(for: note) {
                    card("What I said", id: "note-comment-waits") { Text(waiting).foregroundStyle(.secondary) }
                }
                ownWords(note)
                actions(note)
                if let paragonLine { Text(paragonLine).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("note-paragon-line") }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $editing) { OwnWordsEditor(noteID: note.id, text: note.ownWords).notSavedAlert().testLook() }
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

    // MARK: The sound bit

    @ViewBuilder private func play(_ note: Note) -> some View {
        let playing = clips.isPlaying(note) && !clips.isPlayingComment, has = !note.clipFile.isEmpty
        Spread {
            Button { if playing { clips.stop() } else { clips.play(note) } } label: {
                Label(playing ? "Stop" : "Play this bit again", systemImage: playing ? "stop.fill" : "play.fill")
            }
            .mainButton(Theme.listen, ready: has).accessibilityIdentifier("note-play")
        } second: {
            Text(TimeText.length(max(0, note.to - note.from))).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).accessibilityIdentifier("note-length")
        }
        if !has { Text("The sound bit is not ready yet.").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("note-no-sound") }
        // Mostly a wait ("Still coming from iCloud"), so plain grey words without the red mark.
        if let problem = clips.problem { Text(problem).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("note-sound-problem") }
    }

    // MARK: His own words

    private func ownWords(_ note: Note) -> some View {
        let has = !note.ownWords.trimmed.isEmpty
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                SmallHeading(text: "My own words", colour: Theme.note)
                Spacer(minLength: 8)
                Button { editing = true } label: { Label(has ? "Change" : "Write", systemImage: "square.and.pencil") }
                    .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-own-edit")
            }
            if has { Text(note.ownWords).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-own-text") }
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(Rectangle()).onTapGesture { editing = true }
        .accessibilityElement(children: .contain).accessibilityIdentifier("note-own")
    }

    private func card<Content: View>(_ title: String, id: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            SmallHeading(text: title, colour: Theme.note)
            content()
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }

    // MARK: What can be done with it

    private func actions(_ note: Note) -> some View {
        Flow(spacing: 6) {
            Button { Clipboard.copy(ShareText.text(note)); store.say("Copied") } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-copy")
            ShareLink(item: ShareText.text(note)) { Label("Share", systemImage: "square.and.arrow.up") }
                .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-share")
            Button { toParagon(note) } label: { Label("To PARAGON", systemImage: "arrow.up.forward.app") }
                .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-paragon")
            #if os(iOS)
            Button { openEpisode(note) } label: { Label("Open the episode here", systemImage: "play.circle") }
                .buttonStyle(SoftButton(colour: Theme.note)).fixedSize().accessibilityIdentifier("note-open-episode")
            #endif
            RemoveButton(text: "Remove") { asksRemove = true }.fixedSize().padding(.vertical, 4).accessibilityIdentifier("note-remove")
        }
        .padding(.top, 2)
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
        desk.part = .listen
    }
}

/// His own words for a note. Enter is a new line; Cancel (Escape on the Mac) leaves them as they were.
struct OwnWordsEditor: View {
    var noteID: String
    @State private var text: String
    private let before: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool

    init(noteID: String, text: String) {
        self.noteID = noteID; before = text
        _text = State(initialValue: text)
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
                .navigationTitle("My own words").inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("words-cancel")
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
        store.setOwnWords(noteID, text.trimmed)
        dismiss()
    }
}
