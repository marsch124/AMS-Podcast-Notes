import SwiftUI
import PodcastCore

/// Shows: his podcasts as compact rows; a tap opens a show's episodes. "+" adds a show; on the iPhone the gear
/// opens Settings. Pull down to look for new episodes.
struct ShowsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Feeds.self) private var feeds
    @Environment(\.horizontalSizeClass) private var width
    @State private var path: [String] = []
    @State private var adding = PictureArgs.sheet("add")
    @State private var openedWanted = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if let problem = feeds.lastProblem { ProblemLine(text: problem, id: "shows-problem").tightRow() }
                let shows = store.data.liveShows
                if shows.isEmpty {
                    empty
                } else {
                    Section {
                        ForEach(shows) { show in
                            NavigationLink(value: show.id) { ShowRow(show: show) }.tightRow().accessibilityIdentifier("show-\(show.id)")
                        }
                    } footer: {
                        Text(feeds.isRefreshing ? "Looking for new episodes …" : "Pull down to look for new episodes.").accessibilityIdentifier("shows-hint")
                    }
                }
            }
            .compactSections()
            .refreshable { await feeds.refreshAll() }
            .navigationTitle("Shows").inlineTitle()
            .navigationDestination(for: String.self) { id in ShowPage(showID: id) { path.removeAll() } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { adding = true } label: { Label("Add a show", systemImage: "plus") }.accessibilityIdentifier("shows-add")
                }
                // The side bar has Settings itself.
                if width == .compact {
                    ToolbarItem(placement: .primaryAction) {
                        Button { desk.showsSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Settings").accessibilityIdentifier("shows-settings")
                    }
                }
            }
            .sheet(isPresented: $adding) { AddShowSheet().notSavedAlert().testLook() }
        }
        .miniPlayer()
        .screenID("shows-screen")
        // `-show first` or `-show <id>` opens a show's page for a picture.
        .onChange(of: store.data.shows.items.count, initial: true) { _, _ in
            guard Store.isSample, !openedWanted, let wanted = LaunchArg.value("-show") else { return }
            guard let id = wanted == "first" ? store.data.liveShows.first?.id : store.data.show(wanted)?.id else { return }
            openedWanted = true; path = [id]
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No shows yet").font(.headline)
            Text("Add a show by its name, or paste its feed address.").font(.subheadline).foregroundStyle(.secondary)
            Button { adding = true } label: { Label("Add a show", systemImage: "plus") }.mainButton(Theme.shows).accessibilityIdentifier("shows-empty-add")
        }
        .tightRow().accessibilityElement(children: .contain).accessibilityIdentifier("shows-empty")
    }
}

/// One show: its picture, its name, and in grey "3 new · last 12 Dec".
struct ShowRow: View {
    var show: Show
    @Environment(Store.self) private var store
    @Environment(Feeds.self) private var feeds
    var body: some View {
        let list = feeds.episodes(for: show)
        let new = ShowLine.newCount(list, addedAt: show.addedAt) { store.data.episode($0) }
        HStack(spacing: 8) {
            Artwork(address: show.artwork, size: 44, colour: Theme.shows)
            VStack(alignment: .leading, spacing: 1) {
                Text(show.title).lineLimit(1)
                if feeds.problem(for: show) != nil {
                    ProblemLine(text: "The feed could not be read", id: "show-problem-\(show.id)")
                } else {
                    Text(ShowLine.text(new: new, last: list.compactMap(\.date).max())).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - A show's page

/// A show's episodes, newest first. A tap plays; swipe or hold for the queue, the download and "played".
struct ShowPage: View {
    var showID: String
    var onRemoved: () -> Void
    @Environment(Store.self) private var store
    @Environment(Feeds.self) private var feeds
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player
    @Environment(\.colorScheme) private var scheme
    @State private var setting = PictureArgs.sheet("showsettings")

    var body: some View {
        Group {
            if let show = store.data.show(showID) {
                list(show)
            } else {
                Text("This show is not in your list any more.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("show-gone")
            }
        }
        .screenID("show-page")
    }

    private func list(_ show: Show) -> some View {
        let episodes = feeds.episodes(for: show)
        let kept = Dictionary(grouping: store.data.liveNotes, by: \.episodeID).mapValues(\.count)
        return List {
            Section {
                Spread {
                    HStack(spacing: 8) {
                        Artwork(address: show.artwork, size: 52, colour: Theme.shows)
                        VStack(alignment: .leading, spacing: 1) {
                            if !show.author.isEmpty { Text(show.author).lineLimit(1) }
                            Text(count(episodes.count, "episode") + (show.downloadsBySelf ? " · downloads by themselves" : "")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                } second: {
                    Button { setting = true } label: { Label("Show settings", systemImage: "slider.horizontal.3") }
                        .buttonStyle(SoftButton(colour: Theme.shows)).fixedSize().accessibilityIdentifier("show-settings")
                }
                .tightRow()
                if let problem = feeds.problem(for: show) { ProblemLine(text: problem, id: "show-feed-problem").tightRow() }
            }
            Section {
                ForEach(episodes) { e in row(e, notes: kept[e.id] ?? 0) }
                if episodes.isEmpty {
                    Text("No episodes here yet. Pull down to read the feed again.").font(.subheadline).foregroundStyle(.secondary).tightRow().accessibilityIdentifier("show-no-episodes")
                }
            } header: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    SmallHeading(text: "Episodes", colour: Theme.shows)
                    Text("newest first").font(.subheadline).foregroundStyle(.secondary).textCase(nil)
                }
            } footer: {
                if !episodes.isEmpty { Text("Tap plays. Swipe or hold an episode for the queue, the download and “played”.").accessibilityIdentifier("show-hint") }
            }
        }
        .compactSections()
        .refreshable { await feeds.refresh(show: show) }
        .navigationTitle(show.title).inlineTitle()
        .sheet(isPresented: $setting) { ShowSettingsSheet(show: show, onRemoved: onRemoved).notSavedAlert().testLook() }
    }

    private func row(_ e: FeedEpisode, notes: Int) -> some View {
        let mark = store.data.episode(e.id)
        let state = downloads.state(of: e.id)
        let played = mark?.played == true, queued = store.data.queue.contains(e.id)
        let isCurrent = player.current?.id == e.id
        return Button { player.play(e) } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.title).lineLimit(2).foregroundStyle(isCurrent ? Theme.ink(Theme.listen, scheme) : Color.primary)
                    Text(EpisodeLine.text(date: e.date, duration: e.duration, position: mark?.position ?? 0, played: played) + (isCurrent ? " · in the player" : ""))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if case .failed(let why) = state { ProblemLine(text: why, id: "episode-problem-\(e.id)") }
                }
                Spacer(minLength: 4)
                if notes > 0 { KeptCount(n: notes) }
                if played { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.ink(Theme.shows, scheme)).accessibilityLabel("Played") }
                DownloadMark(state: state)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).tightRow()
        .accessibilityIdentifier("episode-\(e.id)")
        .swipeActions(edge: .trailing) {
            Button("Add to queue") { toQueue(e, next: false) }.tint(Theme.shows)
            Button("Play next") { toQueue(e, next: true) }.tint(Theme.settings)
        }
        .swipeActions(edge: .leading) {
            Button(played ? "Not played" : "Mark played") { setPlayed(e, !played) }.tint(Theme.settings)
        }
        .contextMenu {
            Button { player.play(e) } label: { Label("Play", systemImage: "play") }
            Button { toQueue(e, next: true) } label: { Label("Play next", systemImage: "text.insert") }
            if queued {
                Button { store.queueRemove(e.id) } label: { Label("Take out of the queue", systemImage: "text.badge.minus") }
            } else {
                Button { toQueue(e, next: false) } label: { Label("Add to queue", systemImage: "text.badge.plus") }
            }
            switch state {
            case .here, .loading: Button { downloads.remove(e.id) } label: { Label("Remove download", systemImage: "trash") }
            case .none, .failed: Button { downloads.fetch(e) } label: { Label("Download", systemImage: "arrow.down.circle") }
            }
            Button { setPlayed(e, !played) } label: { Label(played ? "Mark not played" : "Mark played", systemImage: played ? "circle" : "checkmark") }
        }
    }

    private func toQueue(_ e: FeedEpisode, next: Bool) {
        if store.queueAdd(e, next: next) { store.say(next ? "Plays next" : "Added to the queue") }
    }
    private func setPlayed(_ e: FeedEpisode, _ played: Bool) {
        guard store.remember(e) != nil else { _ = store.refusesChanges(); return }
        store.editEpisode(e.id) { $0.played = played }
    }
}

/// A show's own settings: fetch its new episodes by themselves, or remove the show.
struct ShowSettingsSheet: View {
    var show: Show
    var onRemoved: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var bySelf: Bool
    @State private var asksRemove = false

    init(show: Show, onRemoved: @escaping () -> Void) {
        self.show = show; self.onRemoved = onRemoved
        _bySelf = State(initialValue: show.downloadsBySelf)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Downloads by themselves", isOn: $bySelf).tint(Theme.shows).accessibilityIdentifier("show-downloads")
                } footer: {
                    Text("The newest \(count(store.data.settings.downloadsPerShow, "episode")) of this show \(store.data.settings.downloadsPerShow == 1 ? "is" : "are") kept on the iPhone.")
                }
                Section {
                    RemoveButton(text: "Remove show") { asksRemove = true }.accessibilityIdentifier("show-remove")
                } footer: { Text("Your notes from this show stay.") }
            }
            .formStyle(.grouped).tightPage()
            .navigationTitle(show.title).inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("show-settings-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if store.editShow(show.id, { $0.downloadsBySelf = bySelf }) { dismiss() } }
                        .mainButton(Theme.shows).accessibilityIdentifier("show-settings-save")
                }
            }
            .confirmationDialog("Remove “\(show.title)”?", isPresented: $asksRemove, titleVisibility: .visible) {
                Button("Remove show") { if store.removeShow(show.id) { dismiss(); onRemoved() } }.accessibilityIdentifier("show-remove-yes")
                Button("Cancel", role: .cancel) {}
            } message: { Text("Your notes from this show stay. You can undo it for 10 seconds.") }
        }
        .macSheet(width: 420, height: 300)
        .screenID("show-settings-screen")
    }
}

// MARK: - Add a show

/// Add a show: search by its name and choose, or paste its feed address. Done adds what was chosen; Cancel adds nothing.
struct AddShowSheet: View {
    @Environment(Store.self) private var store
    @Environment(Feeds.self) private var feeds
    @Environment(\.dismiss) private var dismiss
    @State private var words = PictureArgs.sheet("add") ? "morning" : ""
    @State private var found: [FoundShow] = []
    @State private var searching = false
    @State private var searchedFor = ""
    @State private var chosen: [FoundShow] = []
    @State private var address = ""
    @State private var addressLine: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 8) {
                        TextField("Name of the show", text: $words).textFieldStyle(.plain).autocorrectionDisabled().submitLabel(.search)
                            .onSubmit { search() }.accessibilityIdentifier("add-name")
                        Button { search() } label: { Label("Search", systemImage: "magnifyingglass") }
                            .buttonStyle(SoftButton(colour: Theme.shows)).fixedSize().disabled(words.trimmed.isEmpty).accessibilityIdentifier("add-search")
                    }
                    if searching {
                        Text("Searching …").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("add-searching")
                    } else if !searchedFor.isEmpty, found.isEmpty {
                        if let problem = feeds.lastProblem { ProblemLine(text: problem, id: "add-problem") }
                        else { Text("Nothing found for “\(searchedFor)”.").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("add-nothing") }
                    }
                    ForEach(found) { f in result(f) }
                } header: { PartHeading(text: "Search by name", symbol: "magnifyingglass", colour: Theme.shows) }
                Section {
                    TextField("https://…", text: $address).textFieldStyle(.plain).addressPad().accessibilityIdentifier("add-address")
                    if let addressLine { Text(addressLine).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("add-address-problem") }
                } header: { PartHeading(text: "Or paste a feed address", symbol: "link", colour: Theme.shows) } footer: {
                    Text(chosen.isEmpty ? "Done adds what you chose." : "Done adds \(count(chosen.count, "show")).").accessibilityIdentifier("add-hint")
                }
            }
            .formStyle(.grouped).tightPage()
            .navigationTitle("Add a show").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("add-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { done() }.mainButton(Theme.shows).accessibilityIdentifier("add-done") }
            }
        }
        .macSheet(width: 480, height: 520)
        .interactiveDismissDisabled(!chosen.isEmpty || !address.trimmed.isEmpty)
        .task { if !words.isEmpty { search() } }
        .screenID("add-show-screen")
    }

    private func result(_ f: FoundShow) -> some View {
        let inList = store.data.show(f.id) != nil
        let isChosen = chosen.contains { $0.id == f.id }
        return HStack(spacing: 8) {
            Artwork(address: f.artwork, size: 36, colour: Theme.shows)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.title).lineLimit(1)
                Text(inList ? "In your list" : isChosen ? "Will be added" : f.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if !inList {
                Button {
                    if isChosen { chosen.removeAll { $0.id == f.id } } else { chosen.append(f) }
                } label: { Label(isChosen ? "Don’t add" : "Add", systemImage: isChosen ? "arrow.uturn.backward" : "plus") }
                    .buttonStyle(SoftButton(colour: isChosen ? Theme.settings : Theme.shows)).fixedSize().accessibilityIdentifier("add-result-\(f.id)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func search() {
        let wanted = words.trimmed
        guard !wanted.isEmpty, !searching else { return }
        searching = true
        Task {
            let list = await feeds.search(wanted)
            found = list; searchedFor = wanted; searching = false
        }
    }

    private func done() {
        var list = chosen
        let pasted = address.trimmed
        if !pasted.isEmpty {
            guard let first = Feed.addresses(pasted).first, let url = URL(string: first), let host = url.host, host.contains(".") else {
                addressLine = "This does not look like a feed address."
                return
            }
            if store.data.show(Show.id(forFeed: pasted)) == nil { list.append(FoundShow(title: host, author: "", feed: pasted, artwork: "")) }
        }
        guard !list.isEmpty else { dismiss(); return }
        // A newer version of the app has saved the data: the alert is up and the page stays open.
        guard !store.refusesChanges() else { return }
        for f in list { feeds.add(f) }
        store.say(list.count == 1 ? "Added “\(list[0].title)”" : "Added \(list.count) shows")
        dismiss()
    }
}
