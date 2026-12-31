import SwiftUI
import PodcastCore

/// Notes: every kept note under its episode, with a search field on top. iPhone: a tap opens the note.
/// iPad and Mac: the list on the left, the note on the right.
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
                .toolbar { ToolbarItem(placement: .primaryAction) { Button { desk.showsSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings") } }
                .navigationDestination(for: String.self) { id in NoteScreen(noteID: id) { path.removeAll() } }
        }
        .miniPlayer()
    }

    private var wide: some View {
        NavigationStack {
            HStack(spacing: 0) {
                list.frame(width: 340)
                Divider()
                Group {
                    if let id = chosen ?? groups.first?.notes.first?.id, store.data.note(id) != nil {
                        NoteScreen(noteID: id, titled: false) { chosen = nil }.id(id)
                    } else {
                        Text(store.data.liveNotes.isEmpty ? "No notes yet" : "Choose a note on the left").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.page).accessibilityIdentifier("note-none")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle("Notes").inlineTitle()
        }
        .miniPlayer()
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
        let found = shown.reduce(0) { $0 + $1.notes.count }
        return List {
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
                    Artwork(seed: group.showTitle, size: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.episodeTitle).font(.headline).foregroundStyle(scheme == .dark ? Color.white : Color.black).lineLimit(1).accessibilityAddTraits(.isHeader)
                        Text("\(group.showTitle) · \(count(group.notes.count, "note"))").font(.subheadline).quietDetail().lineLimit(1)
                    }
                    }
                    .textCase(nil).accessibilityIdentifier("notes-group-\(group.id)")
                }
            }
        }
        
        .safeAreaInset(edge: .top, spacing: 0) { if !all.isEmpty, isWide { searchBar(found: found, total: all.count) } }
    }

    private func searchBar(found: Int, total: Int) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search your notes", text: $query).textFieldStyle(.plain).autocorrectionDisabled().accessibilityIdentifier("notes-search")
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the search").accessibilityIdentifier("notes-search-clear")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            if !query.trimmed.isEmpty {
                Text(SearchCount.text(found: found, total: total)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize().accessibilityIdentifier("notes-count")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.bar)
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
            let isChosen = (chosen ?? groups.first?.notes.first?.id) == note.id
            Button { chosen = note.id } label: { words }
                .buttonStyle(.plain)
                .listRowBackground(isChosen ? Theme.wash(Theme.notes, scheme) : nil)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier("note-\(note.id)")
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
            Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("note-status-\(note.id)")
        }
    }
}
