import SwiftUI
import PodcastCore

/// One note: its one line as the heading, where it is from, "Play this bit again", the words, what he said right
/// after the press, his own words, and what can be done with it (copy, share, to PARAGON, remove).
struct NoteScreen: View {
    var noteID: String
    /// He chose it himself; one the page opened by itself counts as looked at after three seconds.
    var chosen = true
    var onRemoved: () -> Void = {}

    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(Feeds.self) private var feeds
    @Environment(NoteMaker.self) private var noteMaker
    @Environment(Clips.self) private var clips
    @Environment(\.openURL) private var openURL
    @State private var asksRemove = false
    @State private var asksAgain = false
    @State private var paragonLine: String?
    @State private var sending: SendSheet?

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
        .task(id: "\(noteID)|\(chosen)") {
            if !chosen { try? await Task.sleep(for: .seconds(3)) }
            if !Task.isCancelled { store.lookAt(noteID) }
        }
    }

    /// Apple's grouped form. On top the episode it is from, then its line, what can be done with it, and the words.
    private func page(_ note: Note) -> some View {
        Form {
            Section {
                head(note).listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)).listRowBackground(Color.clear)
            }
            Section {
                if !note.shownWords.trimmed.isEmpty { SpokenWords(note: note) }
                if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status, lines: nil) }
                if canTryAgain(note) {
                    Button("Try again", systemImage: "arrow.clockwise") { noteMaker.retry(note.id) }.accessibilityIdentifier("note-retry")
                }
                if canChange(note) {
                    Button("Correct a word", systemImage: "character.cursor.ibeam") { desk.writing = NoteWriting(id: note.id, what: .words) }.accessibilityIdentifier("note-correct")
                }
            } header: { SmallHeading(text: "The words", colour: Theme.note).accessibilityIdentifier("note-words") } footer: {
                let line = wordsLine(note)
                if !line.isEmpty { Text(line).accessibilityIdentifier("note-words-line") }
            }
            comment(note)
            Section {
                if !note.ownWords.trimmed.isEmpty { Text(note.ownWords).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("note-own-text") }
                Button(note.ownWords.trimmed.isEmpty ? "Write" : "Change", systemImage: "square.and.pencil") { desk.writing = NoteWriting(id: note.id, what: .own) }.accessibilityIdentifier("note-own-edit")
            } header: { SmallHeading(text: "My own words", colour: Theme.note) }
        }
        .formStyle(.grouped).compactSections().contentMargins(.top, 4, for: .scrollContent)
        #if os(macOS)
        .buttonStyle(.borderless)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { sendMenu(note) }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Change the title", systemImage: "textformat") { desk.writing = NoteWriting(id: note.id, what: .title) }.accessibilityIdentifier("note-title-edit")
                    #if os(iOS)
                    if canChange(note), note.hasSound {
                        Button("Make the words again", systemImage: "arrow.clockwise") { if note.fixedWords.trimmed.isEmpty { noteMaker.makeAgain(note.id) } else { asksAgain = true } }.accessibilityIdentifier("note-again")
                    }
                    #endif
                    Button(note.archived ? "Out of the archive" : "Archive", systemImage: note.archived ? "tray.and.arrow.up" : "archivebox") { if store.archive([note.id], !note.archived) { onRemoved() } }.accessibilityIdentifier("note-archive")
                    Divider()
                    Button("Remove", systemImage: "trash") { asksRemove = true }.accessibilityIdentifier("note-remove")
                } label: { Label("More", systemImage: "ellipsis") }.accessibilityIdentifier("note-more")
            }
        }
        .tint(Theme.note)
        .sendSheets($sending, note: note) { store.say($0) }
        .onAppear {
            AnnaBook.address = store.data.settings.anna
            for s in SendSheet.allCases where PictureArgs.sheet("send" + s.rawValue) { sending = s }
            for what in NoteWriting.What.allCases where PictureArgs.sheet(what == .own ? "words" : what == .words ? "correct" : "title") { desk.writing = NoteWriting(id: note.id, what: what) }
            if Store.isSample, LaunchArg.has("-hear") { clips.play(note) }
        }
        .confirmationDialog("Make the words again?", isPresented: $asksAgain, titleVisibility: .visible) {
            Button("Make them again") { noteMaker.makeAgain(note.id) }.accessibilityIdentifier("note-again-yes")
            Button("Cancel", role: .cancel) {}
        } message: { Text("The words you corrected are replaced by the new ones.") }
        .confirmationDialog("Remove this note?", isPresented: $asksRemove, titleVisibility: .visible) {
            Button("Remove") {
                if clips.isPlaying(note) { clips.stop() }
                if store.removeNote(note.id) { onRemoved() }
            }
            .accessibilityIdentifier("note-remove-yes")
            Button("Cancel", role: .cancel) {}
        } message: { Text("It stays in the bin for 30 days.") }
    }

    /// The words are there and nobody is working on them.
    private func canChange(_ note: Note) -> Bool { note.state == .ready && !note.words.trimmed.isEmpty }
    /// Under the words: what a tap does, and where the words come from.
    private func wordsLine(_ note: Note) -> String {
        var lines: [String] = []
        if note.timedWords != nil, note.hasSound { lines.append("Tap a word to hear it from there.") }
        if note.fromShow { lines.append("From the show’s own transcript.") }
        if !note.fixedWords.trimmed.isEmpty { lines.append("Corrected by you.") }
        return lines.joined(separator: " ")
    }

    /// Failed or sound only; or left waiting for an hour (by a phone that is gone, for example). Only a device that listens can do it.
    private func canTryAgain(_ note: Note) -> Bool {
        #if os(iOS)
        switch note.state {
        case .ready: false
        case .failed, .soundOnly: true
        case .waitingForSound, .makingWords: Date().timeIntervalSince(max(note.pressedAt, note.wordsChangedAt)) > 3600
        }
        #else
        false
        #endif
    }

    // MARK: The top of the page

    private func head(_ note: Note) -> some View {
        let playing = clips.isPlaying(note) && !clips.isPlayingComment, has = note.hasSound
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
                    .accessibilityLabel(playing ? "Stop" : "Play this bit again").accessibilityHint(has ? "" : note.soundGoneAt != nil ? "Its sound was removed" : "Not ready yet").accessibilityIdentifier("note-play")
                tile("Copy", "doc.on.doc.fill", Theme.note) { Clipboard.copy(ShareText.text(note)); store.say("Copied") }.accessibilityIdentifier("note-copy")
                tile("PARAGON", "arrow.up.forward.app.fill", Theme.note) { toParagon(note) }.accessibilityLabel("To PARAGON").accessibilityIdentifier("note-paragon")
                tile("Anna", "message.fill", Theme.note) { toAnna(note) }.accessibilityLabel("Send to Anna").accessibilityIdentifier("note-anna")
                #if os(iOS)
                tile("Episode", "headphones", Theme.note) { openEpisode(note) }.accessibilityLabel("Open the episode here").accessibilityIdentifier("note-open-episode")
                #endif
            }
            if !has { quiet(note.soundGoneAt != nil ? "The sound was removed after a year." : "The sound bit is not ready yet.", "note-no-sound") }
            // Mostly a wait ("Still coming from iCloud"), so plain grey words without the red mark.
            if let problem = clips.problem { quiet(problem, "note-sound-problem") }
            if let paragonLine { quiet(paragonLine, "note-paragon-line") }
        }
        .buttonStyle(.plain)
    }
    private func quiet(_ text: String, _ id: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(id)
    }
    private func tile(_ word: String, _ symbol: String, _ colour: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { TileLabel(word: word, symbol: symbol, colour: colour) }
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

    /// Everywhere else it can go.
    private func sendMenu(_ note: Note) -> some View {
        let others = store.data.liveNotes.filter { $0.episodeID == note.episodeID }
        return Menu {
            ShareLink(item: ShareText.text(note)) { Label("Share the words", systemImage: "square.and.arrow.up") }
            Button("Share as a picture", systemImage: "photo") { sending = .picture }.accessibilityIdentifier("send-picture")
            Button("Apple Notes", systemImage: "note.text.badge.plus") {
                #if os(macOS)
                if !AppleNotes.add(ShareText.text(note)) { store.say("Apple Notes did not open. Use Share the words.") }
                #else
                sending = .apps
                #endif
            }
            .accessibilityIdentifier("send-notes")
            Divider()
            Button("Task in PARAGON", systemImage: "checklist") { sending = .task }.accessibilityIdentifier("send-task")
            if others.count > 1 {
                Button("All \(others.count) notes of this episode to PARAGON", systemImage: "square.stack.3d.up") {
                    guard let url = URL(string: Paragon.noteLink(Paragon.digest(others))) else { return }
                    openURL(url) { opened in paragonLine = opened ? nil : "PARAGON is not on this device" }
                }
                .accessibilityIdentifier("send-episode")
            }
            #if os(iOS)
            Button("Book tip to Reading Companion", systemImage: "book") { sending = .book }.accessibilityIdentifier("send-book")
            #endif
        } label: { Label("Send", systemImage: "square.and.arrow.up") }.accessibilityIdentifier("note-share")
    }
    /// One tap: a message to her with the note in it. The first time it asks for her number.
    private func toAnna(_ note: Note) {
        let address = store.data.settings.anna
        AnnaBook.address = address
        if address.isEmpty { sending = .anna; return }
        guard Messages.canSend else { store.say("This device cannot send messages."); return }
        #if os(iOS)
        sending = .message
        #else
        if !Messages.open(to: address, text: ShareText.text(note)) { store.say("Messages did not open.") }
        #endif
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
