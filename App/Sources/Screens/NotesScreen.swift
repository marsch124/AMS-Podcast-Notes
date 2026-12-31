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
    /// The note the page chose by itself (the first of the list), not he.
    @State private var choseItself: String?
    #if os(iOS)
    @State private var columns = NavigationSplitViewVisibility.all
    #endif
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
        // The first note stays open when a newer one arrives above it.
        .onChange(of: isWide ? shownID ?? "" : "narrow", initial: true) { _, _ in
            // Also when the open one was removed on another device: the one shown now is the open one.
            if isWide, chosen.flatMap({ store.data.note($0) }) == nil, let id = shownID { chosen = id; choseItself = id }
        }
        // A window made narrow or wide keeps the open note.
        .onChange(of: isWide) { _, wide in
            if wide { if let id = path.last { chosen = id; choseItself = nil }; path = [] }
            else if let id = chosen, id != choseItself, store.data.note(id) != nil { path = [id] }
        }
        // A link or `-note` names a note; it opens as soon as the data has it.
        .onChange(of: "\(desk.openNoteID ?? "")|\(store.data.notes.items.count)|\(desk.writing == nil)", initial: true) { _, _ in openWanted() }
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
        split {
            list.navigationTitle("Notes")
                #if os(macOS)
                .searchable(text: $query, placement: .sidebar, prompt: "Search your notes")
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 440)
                .safeAreaInset(edge: .bottom) {
                    Label("Listening is on the iPhone and iPad", systemImage: "iphone").font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 6).background(.bar)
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
                    ContentUnavailableView(store.data.liveNotes.isEmpty ? "No notes yet" : "No note has these words", systemImage: Part.notes.symbol)
                        .accessibilityIdentifier("note-none")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
    private func split(@ViewBuilder _ side: () -> some View, @ViewBuilder detail: () -> some View) -> some View {
        #if os(iOS)
        NavigationSplitView(columnVisibility: $columns, sidebar: side, detail: detail)
        #else
        NavigationSplitView(sidebar: side, detail: detail)
        #endif
    }
    /// The note on the right: the chosen one while the list shows it, else the first of the list.
    private var shownID: String? {
        let ids = groups.flatMap(\.notes).map(\.id)
        if let chosen, ids.contains(chosen) { return chosen }
        return ids.first
    }

    private func openWanted() {
        // While he writes, the wanted note waits: it would open behind the page.
        guard let wanted = desk.openNoteID, desk.writing == nil else { return }
        let id = wanted == "first" ? NoteGroups.byEpisode(store.data.liveNotes).first?.notes.first?.id : wanted
        guard let id, store.data.note(id) != nil else {
            // Not there (yet). Once the shared file is read it will not come any more: say so, never silently.
            if store.hasReadSharedFile, wanted != "first" { desk.openNoteID = nil; store.say("This note is not here any more.") }
            return
        }
        desk.openNoteID = nil
        query = ""
        if isWide { chosen = id; choseItself = nil } else { path = [id] }
    }

    // MARK: The list

    /// Only the wide list selects: on the iPhone a list with a selection takes the tap, and the note would not open.
    @ViewBuilder private var list: some View {
        if isWide {
            List(selection: Binding(get: { shownID }, set: { if let id = $0 { chosen = id; choseItself = nil } })) { rows }
        } else {
            List { rows }
        }
    }

    @ViewBuilder private var rows: some View {
        let all = store.data.liveNotes
        let shown = groups
        StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        if all.isEmpty {
            empty
        } else if shown.isEmpty {
            Text("No note has these words.").foregroundStyle(.secondary).accessibilityIdentifier("notes-none-found")
        }
        #if os(macOS)
        if !query.trimmed.isEmpty, !shown.isEmpty {
            Text(SearchCount.text(found: shown.reduce(0) { $0 + $1.notes.count }, total: all.count)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).accessibilityIdentifier("notes-count")
        }
        #endif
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
    /// At most so many lines in a list; all of them on the note's own page.
    var lines: Int? = 4
    var body: some View {
        if case .failed = note.state {
            ProblemLine(text: text, id: "note-status-\(note.id)")
        } else {
            Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(lines).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("note-status-\(note.id)")
        }
    }
}
