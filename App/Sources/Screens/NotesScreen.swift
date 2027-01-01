import SwiftUI
import PodcastCore

/// Notes: every kept note under its episode, or by date. iPhone: a tap opens the note. iPad and Mac: the list on the
/// left, the note on the right. The same page shows one show's notes, the archive and the bin (`desk.notesPlace`).
/// Search is a tab of its own on iPhone and iPad, and stands above the list on the Mac.
struct NotesScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var query = Store.isSample ? LaunchArg.value("-search") ?? "" : ""
    @State private var look = SearchPlace.everything
    @State private var filter = NoteFilter(period: Store.isSample ? NotePeriod(rawValue: LaunchArg.value("-period") ?? "") ?? .any : .any, topic: Store.isSample ? Topic(rawValue: LaunchArg.value("-topic") ?? "") : nil)
    /// Notes opened since "Not looked at" was switched on: they stay in the list until it is switched off.
    @State private var opened = Set<String>()
    /// The notes he has chosen; nil = he is not choosing.
    @State private var marked: Set<String>? = Store.isSample && LaunchArg.has("-choose") ? ["note_sample1", "note_sample2"] : nil
    @State private var showsCounts = PictureArgs.sheet("counts")
    /// iPhone: the open note. iPad and Mac: the chosen one.
    @State private var path: [String] = []
    @State private var chosen: String?
    /// The note the page chose by itself (the first of the list), not he.
    @State private var choseItself: String?
    #if os(iOS)
    @State private var columns = NavigationSplitViewVisibility.all
    #endif

    private var isWide: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }
    private var place: NotesPlace { desk.notesPlace }
    private var byDate: Bool { store.data.settings.notesByDate }
    private var title: String {
        switch place {
        case .all: "Notes"
        case .show(let id): store.data.show(id)?.title ?? store.data.liveNotes.first { $0.showID == id }?.showTitle ?? "Notes"
        case .archive: "Archive"
        case .bin: "Bin"
        }
    }
    /// The notes of this place, before search and filter.
    /// A search in all notes looks in the archive too; such a note says so.
    private var all: [Note] { place == .all && !query.trimmed.isEmpty ? store.data.liveNotes : store.data.notes(in: place, now: AppClock.now) }
    /// What the list shows, worked out once for each change, not at each drawing.
    private var shown: [Note] {
        let key = ShownMemo.Key(notes: store.data.notes, place: place, filter: filter, query: query, look: look, opened: opened, time: Int(AppClock.now.timeIntervalSince1970 / 600))
        if memo.key == key { return memo.notes }
        let list = filtered(all)
        memo.key = key; memo.notes = list
        return list
    }
    @State private var memo = ShownMemo()
    @State private var topicCounts: [Topic: Int] = [:]
    private func filtered(_ all: [Note]) -> [Note] {
        guard place != .bin else { return all }
        let now = AppClock.now
        return all.filter { n in
            var f = filter
            if opened.contains(n.id) { f.onlyNew = false }
            return f.holds(n, now: now, topics: TopicBook.of) && NoteSearch.matches(n, query, in: look)
        }
    }

    var body: some View {
        Group {
            if isWide { wide } else { narrow }
        }
        .screenID("notes-screen")
        .sheet(isPresented: $showsCounts) { NotesByShowSheet().testLook() }
        // The first note stays open when a newer one arrives above it.
        .onChange(of: isWide ? shownID ?? "" : "narrow", initial: true) { _, _ in
            // Also when the open one was removed on another device: the one shown now is the open one.
            if isWide, let id = shownID, chosen != id {
                chosen = id; choseItself = id
                // It stays in "Not looked at yet" once it is looked at: else the next one would open, and the next.
                opened.insert(id)
            }
        }
        // A window made narrow or wide keeps the open note.
        .onChange(of: isWide) { _, wide in
            if wide { if let id = path.last { chosen = id; choseItself = nil }; path = [] }
            else if let id = chosen, id != choseItself, store.data.note(id) != nil { path = [id] }
        }
        // Another place: its list, nothing chosen, nothing narrowed.
        .onChange(of: desk.notesPlace) { _, _ in path = []; marked = nil; filter = NoteFilter(); opened = []; query = "" }
        .onChange(of: filter.onlyNew) { _, _ in opened = Set(store.data.liveNotes.filter { $0.isNew && $0.id == chosen }.map(\.id)) }
        // The topics for the menu, found beside the screen's own work.
        .task(id: "\(place)|\(store.data.notes.items.count)|\(store.data.notes.items.map(\.changedAt).max()?.timeIntervalSince1970 ?? 0)") {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await TopicBook.fill(all)
            guard !Task.isCancelled else { return }
            topicCounts = Dictionary(all.flatMap { TopicBook.of($0) }.map { ($0, 1) }, uniquingKeysWith: +)
        }
        // A link or `-note` names a note; it opens as soon as the data has it.
        .onChange(of: "\(desk.openNoteID ?? "")|\(store.data.notes.items.count)|\(desk.writing == nil)", initial: true) { _, _ in openWanted() }
    }

    private var narrow: some View {
        NavigationStack(path: $path) {
            page.navigationDestination(for: String.self) { id in NoteScreen(noteID: id) { path.removeAll() } }
        }
    }

    private var wide: some View {
        split {
            page
                #if os(macOS)
                .searchable(text: $query, placement: .sidebar, prompt: "Search your notes")
                .searchScopes($look) { ForEach([SearchPlace.everything, .comments], id: \.self) { Text($0.title).tag($0) } }
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 460)
                #else
                .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 440)
                #endif
        } detail: {
            NavigationStack {
                if place != .bin, let id = shownID, store.data.note(id) != nil {
                    NoteScreen(noteID: id, chosen: id != choseItself) { chosen = nil }.id(id)
                } else {
                    ContentUnavailableView(place == .bin ? "Put a note back to read it" : store.data.liveNotes.isEmpty ? "No notes yet" : "No note here", systemImage: place == .bin ? "trash" : Part.notes.symbol)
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
        let ids = ordered(shown).map(\.id)
        if let chosen, ids.contains(chosen) { return chosen }
        return ids.first
    }
    private func ordered(_ notes: [Note]) -> [Note] {
        byDate ? NoteGroups.byDay(notes, now: AppClock.now).flatMap(\.notes) : NoteGroups.byEpisode(notes).flatMap(\.notes)
    }

    private func openWanted() {
        // While he writes, the wanted note waits: it would open behind the page.
        guard let wanted = desk.openNoteID, desk.writing == nil else { return }
        let id = wanted == "first" ? NoteGroups.byEpisode(store.data.notes(in: .all, now: AppClock.now)).first?.notes.first?.id : wanted
        guard let id, let note = store.data.note(id) else {
            // Not there (yet). Once the shared file is read it will not come any more: say so, never silently.
            if store.hasReadSharedFile, wanted != "first" { desk.openNoteID = nil; store.say("This note is not here any more.") }
            return
        }
        let home = note.archived ? NotesPlace.archive : .all
        // The place first: its change empties the list's state, then the note opens.
        guard place == home else { desk.notesPlace = home; Task { openWanted() }; return }
        desk.openNoteID = nil
        query = ""; filter = NoteFilter(); marked = nil
        if isWide { chosen = id; choseItself = nil } else { path = [id] }
    }

    // MARK: The list with its bars

    private var page: some View {
        list.navigationTitle(title)
            .toolbar { bar }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let marked { ChosenBar(ids: marked.intersection(shown.map(\.id)), place: place) { self.marked = nil } } else { listeningLine }
            }
    }
    @ViewBuilder private var listeningLine: some View {
        #if os(macOS)
        Label("Listening is on the iPhone and iPad", systemImage: "iphone").font(.subheadline).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 6).background(.bar)
            .accessibilityIdentifier("mac-listening-line")
        #endif
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if marked != nil {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { marked = nil }.accessibilityIdentifier("choose-done") }
            ToolbarItem(placement: .primaryAction) {
                let ids = Set(shown.map(\.id))
                Button(marked == ids ? "Choose none" : "Choose all") { marked = marked == ids ? [] : ids }.accessibilityIdentifier("choose-all")
            }
        } else {
            if place != .all {
                ToolbarItem(placement: .navigation) { Button { desk.notesPlace = .all } label: { Label("All notes", systemImage: "chevron.left") }.accessibilityIdentifier("notes-all") }
            }
            if place != .bin { ToolbarItem(placement: .primaryAction) { filterMenu } }
            ToolbarItem(placement: .primaryAction) { moreMenu }
            #if os(iOS)
            if place == .all { SettingsButton() }
            #endif
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Order", selection: Binding(get: { byDate }, set: { v in store.editSettings { $0.notesByDate = v } })) {
                Text("By episode").tag(false); Text("By date").tag(true)
            }
            .pickerStyle(.inline)
            Picker("When", selection: $filter.period) { ForEach(NotePeriod.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.menu)
            let topics = topicCounts
            Picker("Topic", selection: $filter.topic) {
                Text("Any topic").tag(Topic?.none)
                ForEach(Topic.allCases.filter { t in topics[t] != nil || filter.topic == t }) { t in
                    Label("\(t.title) (\(topics[t] ?? 0))", systemImage: t.symbol).tag(Topic?.some(t))
                }
            }
            .pickerStyle(.menu)
            Toggle("Not looked at yet (\(all.count(where: \.isNew)))", isOn: $filter.onlyNew)
        } label: { Label("Order and filter", systemImage: filter.isOn ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease") }
            .accessibilityIdentifier("notes-filter")
    }

    private var moreMenu: some View {
        Menu {
            Button("Choose several", systemImage: "checkmark.circle") { marked = [] }.disabled(shown.isEmpty).accessibilityIdentifier("notes-choose")
            Divider()
            Button("Notes by show", systemImage: Part.shows.symbol) { showsCounts = true }.accessibilityIdentifier("notes-by-show")
            if place != .archive { Button("Archive (\(store.data.liveNotes.count(where: \.archived)))", systemImage: "archivebox") { desk.notesPlace = .archive }.accessibilityIdentifier("notes-archive") }
            if place != .bin { Button("Bin (\(store.data.notes(in: .bin, now: AppClock.now).count))", systemImage: "trash") { desk.notesPlace = .bin }.accessibilityIdentifier("notes-bin") }
        } label: { Label("More", systemImage: "ellipsis") }
            .accessibilityIdentifier("notes-more")
    }

    /// Only the wide list selects: on the iPhone a list with a selection takes the tap, and the note would not open.
    @ViewBuilder private var list: some View {
        if isWide, marked == nil, place != .bin {
            List(selection: Binding(get: { shownID }, set: { if let id = $0 { chosen = id; choseItself = nil; opened.insert(id) } })) { rows }
        } else {
            List { rows }
        }
    }

    @ViewBuilder private var rows: some View {
        let all = self.all
        let found = shown
        StorageRow()
        if place == .bin {
            Section { ForEach(found) { BinRow(note: $0, marked: mark($0.id)) } } footer: {
                Text(found.isEmpty ? "The bin is empty." : "A removed note stays here for 30 days. Then it is gone.").accessibilityIdentifier("bin-line")
            }
        } else {
            if case .show(let id) = place { showHead(id, all.count) }
            if filter.isOn { filterRow(found.count, all.count) }
            #if os(macOS)
            if !query.trimmed.isEmpty, !found.isEmpty, !filter.isOn {
                Text(SearchCount.text(found: found.count, total: all.count)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).accessibilityIdentifier("notes-count")
            }
            #endif
            if all.isEmpty {
                if place == .all, store.data.liveNotes.isEmpty { empty } else {
                    Text(place == .archive ? "Nothing in the archive. Swipe a note, or open it: Archive." : "No notes here.").foregroundStyle(.secondary).accessibilityIdentifier("notes-none-here")
                }
            } else if found.isEmpty {
                Text(query.trimmed.isEmpty ? "No note fits." : "No note has these words.").foregroundStyle(.secondary).accessibilityIdentifier("notes-none-found")
            }
            if byDate {
                ForEach(NoteGroups.byDay(found, now: AppClock.now)) { day in
                    Section { ForEach(day.notes) { row($0) } } header: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            SmallHeading(text: day.title, colour: Theme.notes)
                            Text(count(day.notes.count, "note")).font(.subheadline).quietDetail()
                        }
                        .textCase(nil).accessibilityElement(children: .combine).accessibilityIdentifier("notes-day-\(day.id)")
                    }
                }
            } else {
                ForEach(NoteGroups.byEpisode(found)) { group in
                    Section { ForEach(group.notes) { row($0) } } header: { EpisodeHead(group: group, namesShow: !isShow) }
                }
            }
        }
    }
    private var isShow: Bool { if case .show = place { true } else { false } }

    private func showHead(_ id: String, _ n: Int) -> some View {
        Section {
            HStack(spacing: 12) {
                Artwork(address: store.data.show(id)?.artwork ?? "", seed: title, size: 64, colour: Theme.shows)
                VStack(alignment: .leading, spacing: 1) {
                    Text(count(n, "note")).font(.headline).foregroundStyle(Color.primary)
                    Text("Every note from this show").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 6, trailing: 10))
            .accessibilityElement(children: .combine).accessibilityIdentifier("show-notes-head")
        }
    }
    private func filterRow(_ n: Int, _ total: Int) -> some View {
        Section {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(filter.line).foregroundStyle(Color.primary).lineLimit(2)
                    Text(SearchCount.text(found: n, total: total)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine).accessibilityIdentifier("notes-filter-line")
                Spacer(minLength: 4)
                Button("Show all") { filter = NoteFilter() }.buttonStyle(SoftButton(colour: Theme.notes)).fixedSize().accessibilityIdentifier("notes-filter-off")
            }
        }
    }

    private func mark(_ id: String) -> Binding<Bool>? {
        guard marked != nil else { return nil }
        return Binding(get: { marked?.contains(id) ?? false }, set: { if $0 { marked?.insert(id) } else { marked?.remove(id) } })
    }

    @ViewBuilder private func row(_ note: Note) -> some View {
        if let mark = mark(note.id) {
            Button { mark.wrappedValue.toggle() } label: { HStack(spacing: 8) { ChosenMark(on: mark.wrappedValue); NoteRow(note: note, byDate: byDate, saysArchive: isShow || !query.trimmed.isEmpty) } }
                .buttonStyle(.plain).accessibilityAddTraits(mark.wrappedValue ? .isSelected : []).accessibilityIdentifier("choose-\(note.id)")
        } else if isWide {
            NoteRow(note: note, byDate: byDate, saysArchive: isShow || !query.trimmed.isEmpty).tag(note.id).noteActions(note).accessibilityIdentifier("note-\(note.id)")
        } else {
            // Simultaneous, so that "Not looked at" keeps the row while he reads it.
            NavigationLink(value: note.id) { NoteRow(note: note, byDate: byDate, saysArchive: isShow || !query.trimmed.isEmpty) }
                .onChange(of: path) { _, p in if p == [note.id] { opened.insert(note.id) } }
                .noteActions(note).accessibilityIdentifier("note-\(note.id)")
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("No notes yet").font(.headline).foregroundStyle(Color.primary)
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

// MARK: - The pieces of the list

/// An episode over its notes: the show's cover, the episode, and in grey the show and how many.
private struct EpisodeHead: View {
    var group: EpisodeNotes
    var namesShow: Bool
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 10) {
            if namesShow { Artwork(address: store.data.show(group.showID)?.artwork ?? "", seed: group.showTitle, size: 36, colour: Theme.shows) }
            VStack(alignment: .leading, spacing: 0) {
                Text(group.episodeTitle).font(.headline).foregroundStyle(scheme == .dark ? Color.white : Color.black).lineLimit(1).accessibilityAddTraits(.isHeader)
                Text((namesShow ? group.showTitle : group.episodeDate.map { DayText.brief($0, now: AppClock.now) } ?? group.showTitle) + " · \(count(group.notes.count, "note"))").font(.subheadline).quietDetail().lineLimit(1)
            }
        }
        .textCase(nil).accessibilityIdentifier("notes-group-\(group.id)")
    }
}

/// One note in the list: its time in the episode and its line; by date: the show's cover, its line and where it is from.
private struct NoteRow: View {
    var note: Note
    var byDate: Bool
    var saysArchive = false
    @Environment(Store.self) private var store
    @Environment(NoteMaker.self) private var noteMaker
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 42
    var body: some View {
        HStack(alignment: byDate ? .center : .firstTextBaseline, spacing: 8) {
            if byDate { Artwork(address: store.data.show(note.showID)?.artwork ?? "", seed: note.showTitle, size: 40, colour: Theme.shows) }
            else { Text(TimeText.text(note.from)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).frame(minWidth: timeWidth, alignment: .trailing) }
            VStack(alignment: .leading, spacing: 1) {
                if let line = note.firstLine { Text(line).foregroundStyle(scheme == .dark ? Color.white : Color.black).lineLimit(2) }
                if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status) }
                if byDate { Text(note.showTitle + " · " + note.episodeTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                if note.archived, saysArchive { Text("In the archive").font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if note.isNew { NewDot() }
        }
        .contentShape(Rectangle())
    }
}

/// A removed note: its line, when it goes for good, and the way back.
private struct BinRow: View {
    var note: Note
    var marked: Binding<Bool>?
    @Environment(Store.self) private var store
    var body: some View {
        if let marked {
            Button { marked.wrappedValue.toggle() } label: { HStack(spacing: 8) { ChosenMark(on: marked.wrappedValue); words; Spacer(minLength: 0) }.contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityAddTraits(marked.wrappedValue ? .isSelected : []).accessibilityIdentifier("choose-\(note.id)")
        } else {
            HStack(spacing: 8) {
                words
                Spacer(minLength: 4)
                Button("Put back") { store.putBackNotes([note.id]) }.buttonStyle(SoftButton(colour: Theme.notes)).fixedSize().accessibilityIdentifier("bin-back-\(note.id)")
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("bin-\(note.id)")
        }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            // The Mac's side list makes text without a colour of its own pale.
            Text(note.headline).foregroundStyle(Color.primary).lineLimit(3)
            Text(Bin.line(note, now: AppClock.now) + " · " + note.showTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

/// The circle in front of a note while he chooses several: filled with a tick = chosen.
@MainActor private final class ShownMemo {
    struct Key: Equatable { var notes: Records<Note>, place: NotesPlace, filter: NoteFilter, query: String, look: SearchPlace, opened: Set<String>, time: Int }
    var key: Key?
    var notes: [Note] = []
}

private struct ChosenMark: View {
    var on: Bool
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? AnyShapeStyle(Theme.notes) : AnyShapeStyle(.tertiary)).accessibilityHidden(true)
    }
}

/// What can be done with the chosen notes, at the foot of the list.
private struct ChosenBar: View {
    var ids: Set<String>
    var place: NotesPlace
    var done: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    private var notes: [Note] { store.data.liveNotes.filter { ids.contains($0.id) } }
    var body: some View {
        let none = ids.isEmpty
        VStack(spacing: 6) {
            Text(none ? "Tap the notes you want" : count(ids.count, "note") + " chosen").font(.subheadline.weight(.semibold)).accessibilityIdentifier("choose-count")
            HStack(spacing: 8) {
                if place == .bin {
                    Button { if store.putBackNotes(Array(ids)) { done() } } label: { TileLabel(word: "Put back", symbol: "arrow.uturn.backward", colour: Theme.notes) }.accessibilityIdentifier("choose-back")
                } else {
                    Button { Clipboard.copy(ShareText.many(notes)); store.say("Copied"); done() } label: { TileLabel(word: "Copy", symbol: "doc.on.doc.fill", colour: Theme.notes) }.accessibilityIdentifier("choose-copy")
                    ShareLink(item: ShareText.many(notes)) { TileLabel(word: "Share", symbol: "square.and.arrow.up", colour: Theme.notes) }.accessibilityIdentifier("choose-share")
                    Button { sendToParagon(ShareText.many(notes, links: true), with: openURL, store: store); done() } label: { TileLabel(word: "PARAGON", symbol: "arrow.up.forward.app.fill", colour: Theme.notes) }.accessibilityLabel("To PARAGON").accessibilityIdentifier("choose-paragon")
                    Button { if store.archive(Array(ids), place != .archive) { done() } } label: { TileLabel(word: place == .archive ? "To notes" : "Archive", symbol: place == .archive ? "tray.and.arrow.up.fill" : "archivebox.fill", colour: Theme.notes) }.accessibilityIdentifier("choose-archive")
                    Button { if store.removeNotes(Array(ids)) { done() } } label: { TileLabel(word: "Remove", symbol: "trash.fill", colour: Theme.settings) }.accessibilityIdentifier("choose-remove")
                }
            }
            .buttonStyle(.plain).opacity(none ? 0.45 : 1).allowsHitTesting(!none)
        }
        .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity).background(.bar)
        .accessibilityElement(children: .contain).accessibilityIdentifier("choose-bar")
    }
}

/// Swipe a note, or hold it (on the Mac: right click): copy, PARAGON, archive, remove.
private struct NoteActions: ViewModifier {
    var note: Note
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                Button("Remove", systemImage: "trash") { store.removeNote(note.id) }.tint(Theme.settings).accessibilityIdentifier("swipe-remove")
                archive.tint(Theme.shows)
            }
            .swipeActions(edge: .leading) {
                copy.tint(Theme.notes)
                paragon.tint(Theme.note)
            }
            .contextMenu {
                copy; paragon; archive
                Divider()
                Button("Remove", systemImage: "trash") { store.removeNote(note.id) }
            }
    }
    private var copy: some View { Button("Copy", systemImage: "doc.on.doc") { Clipboard.copy(ShareText.text(note)); store.say("Copied") }.accessibilityIdentifier("swipe-copy") }
    private var paragon: some View { Button("PARAGON", systemImage: "arrow.up.forward.app") { sendToParagon(ShareText.paragonText(note), with: openURL, store: store) }.accessibilityIdentifier("swipe-paragon") }
    private var archive: some View { Button(note.archived ? "To notes" : "Archive", systemImage: note.archived ? "tray.and.arrow.up" : "archivebox") { store.archive([note.id], !note.archived) }.accessibilityIdentifier("swipe-archive") }
}
private extension View { func noteActions(_ note: Note) -> some View { modifier(NoteActions(note: note)) } }

/// Every show he kept notes from, with how many; a tap shows them.
private struct NotesByShowSheet: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                let shows = store.data.notesByShow
                ForEach(shows) { s in
                    Button { desk.notesPlace = .show(s.id); dismiss() } label: {
                        HStack(spacing: 10) {
                            Artwork(address: store.data.show(s.id)?.artwork ?? "", seed: s.title, size: 44, colour: Theme.shows)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.title).lineLimit(1)
                                Text("last " + DayText.brief(s.last, now: AppClock.now)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            if s.new > 0 { NewDot() }
                            Text(count(s.count, "note")).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("counts-\(s.id)")
                }
                if shows.isEmpty { Text("No notes yet").foregroundStyle(.secondary) }
            }
            .navigationTitle("Notes by show").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.mainButton(Theme.notes).keyboardShortcut(.cancelAction).accessibilityIdentifier("counts-done") } }
        }
        .macSheet(width: 420, height: 480)
        .screenID("counts-screen")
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
