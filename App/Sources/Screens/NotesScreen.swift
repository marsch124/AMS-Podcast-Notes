import SwiftUI
import PodcastCore

/// Notes: every kept note under its episode. iPhone: a tap opens the note. iPad and Mac: the list on the left, the
/// note on the right. Search is a tab of its own on iPhone and iPad, and stands above the list on the Mac.
struct NotesScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(NoteMaker.self) private var noteMaker
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var scheme
    @State private var query = Store.isSample ? LaunchArg.value("-search") ?? "" : ""
    /// iPhone: the open note. iPad and Mac: the chosen one.
    @State private var path: [String] = []
    @State private var chosen: String?
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 42

    private var isWide: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }
    private var groups: [EpisodeNotes] { NoteGroups.byEpisode(NoteSearch.filter(store.data.liveNotes, query)) }

    var body: some View {
        Group {
            if isWide { wide } else { narrow }
        }
        .screenID("notes-screen")
        // A link or `-note` names a note; it opens as soon as the data has it.
        .onChange(of: "\(desk.openNoteID ?? "")|\(store.data.notes.items.count)", initial: true) { _, _ in openWanted() }
    }

    private var narrow: some View {
        NavigationStack(path: $path) {
            list.navigationTitle("Notes")
                #if os(iOS)
                .toolbar { SettingsButton() }
                #endif
                .navigationDestination(for: String.self) { id in NoteScreen(noteID: id) { path.removeAll() } }
        }
    }

    private var wide: some View {
        NavigationSplitView {
            list.navigationTitle("Notes")
                #if os(macOS)
                .searchable(text: $query, placement: .sidebar, prompt: "Search your notes")
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 440)
                .safeAreaInset(edge: .bottom) {
                    Label("Listening is on the iPhone", systemImage: "iphone").font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 6)
                        .accessibilityIdentifier("mac-listening-line")
                }
                #else
                .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
                .toolbar { SettingsButton() }
                #endif
        } detail: {
            NavigationStack {
                if let id = shownID, store.data.note(id) != nil {
                    NoteScreen(noteID: id) { chosen = nil }.id(id)
                } else {
                    ContentUnavailableView(store.data.liveNotes.isEmpty ? "No notes yet" : "Choose a note", systemImage: Part.notes.symbol)
                        .accessibilityIdentifier("note-none")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
    /// The note on the right: the chosen one while the list shows it, else the first of the list.
    private var shownID: String? {
        let ids = groups.flatMap(\.notes).map(\.id)
        if let chosen, ids.contains(chosen) { return chosen }
        return ids.first
    }

    private func openWanted() {
        guard let wanted = desk.openNoteID else { return }
        let id = wanted == "first" ? NoteGroups.byEpisode(store.data.liveNotes).first?.notes.first?.id : wanted
        guard let id, store.data.note(id) != nil else {
            // Not there (yet). Once the shared file is read it will not come any more: say so, never silently.
            if store.hasReadSharedFile, wanted != "first" { desk.openNoteID = nil; store.say("This note is not here any more.") }
            return
        }
        desk.openNoteID = nil
        query = ""
        if isWide { chosen = id } else { path = [id] }
    }

    // MARK: The list

    private var list: some View {
        let all = store.data.liveNotes
        let shown = groups
        return List(selection: isWide ? Binding(get: { shownID }, set: { if let id = $0 { chosen = id } }) : .constant(nil)) {
            StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            if all.isEmpty {
                empty
            } else if shown.isEmpty {
                Text("No note has these words.").foregroundStyle(.secondary).accessibilityIdentifier("notes-none-found")
            }
            ForEach(shown) { group in
                Section {
                    ForEach(group.notes) { note in row(note) }
                } header: {
                    HStack(spacing: 10) {
                        Artwork(address: store.data.show(group.showID)?.artwork ?? "", seed: group.showTitle, size: 36, colour: Theme.shows)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(group.episodeTitle).font(.headline).foregroundStyle(scheme == .dark ? Color.white : Color.black).lineLimit(1).accessibilityAddTraits(.isHeader)
                            Text("\(group.showTitle) · \(count(group.notes.count, "note"))").font(.subheadline).quietDetail().lineLimit(1)
                        }
                    }
                    .textCase(nil).accessibilityIdentifier("notes-group-\(group.id)")
                }
            }
        }
    }

    @ViewBuilder private func row(_ note: Note) -> some View {
        let words = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(TimeText.text(note.from)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                .frame(minWidth: timeWidth, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                if let line = note.firstLine { Text(line).lineLimit(2) }
                if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        if isWide {
            words.tag(note.id).accessibilityIdentifier("note-\(note.id)")
        } else {
            NavigationLink(value: note.id) { words }.accessibilityIdentifier("note-\(note.id)")
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("No notes yet").font(.headline)
            #if os(macOS)
            Text("Keep notes on the iPhone while you listen.").font(.subheadline).foregroundStyle(.secondary)
            Text("They come here through iCloud.").font(.subheadline).foregroundStyle(.secondary)
            #else
            Text("While you listen, press Keep or triple press on the AirPods.").font(.subheadline).foregroundStyle(.secondary)
            Text("The last half minute lands here as a note.").font(.subheadline).foregroundStyle(.secondary)
            #endif
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier("notes-empty")
    }
}

/// Where a note stands while its words are not there, in plain grey words. Only a real failure gets the red mark.
struct NoteStatus: View {
    var note: Note
    var text: String
    var body: some View {
        if case .failed = note.state {
            ProblemLine(text: text, id: "note-status-\(note.id)")
        } else {
            Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("note-status-\(note.id)")
        }
    }
}
