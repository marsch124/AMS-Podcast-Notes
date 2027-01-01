import SwiftUI
import PodcastCore

/// Shows: his podcasts as compact rows; a tap opens a show's episodes. "+" adds a show; the gear
/// opens Settings. Pull down to look for new episodes.
struct ShowsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Feeds.self) private var feeds
    @State private var path: [String] = []
    @State private var adding = PictureArgs.sheet("add")
    @State private var openedWanted = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                StorageRow()
                if let problem = feeds.lastProblem { ProblemLine(text: problem, id: "shows-problem") }
                let shows = store.data.liveShows
                if shows.isEmpty {
                    empty
                } else {
                    Section {
                        ForEach(shows) { show in
                            NavigationLink(value: show.id) { ShowRow(show: show) }.accessibilityIdentifier("show-\(show.id)")
                        }
                    } footer: {
                        Text(feeds.isRefreshing ? "Looking for new episodes …" : "Pull down to look for new episodes.").accessibilityIdentifier("shows-hint")
                    }
                }
            }
            
            .refreshable { await feeds.refreshAll() }
            .navigationTitle("Shows")
            .navigationDestination(for: String.self) { id in ShowPage(showID: id) { path.removeAll() } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { adding = true } label: { Label("Add a show", systemImage: "plus") }.accessibilityIdentifier("shows-add")
                }
                #if os(iOS)
                SettingsButton()
                #endif
            }
            .sheet(isPresented: $adding) { AddShowSheet().notSavedAlert().testLook() }
        }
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
        .accessibilityElement(children: .contain).accessibilityIdentifier("shows-empty")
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
            Artwork(address: show.artwork, seed: show.title, size: 56, colour: Theme.shows)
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
    @Environment(Desk.self) private var desk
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
                HStack(spacing: 12) {
                    Artwork(address: show.artwork, seed: show.title, size: 84, colour: Theme.shows)
                    VStack(alignment: .leading, spacing: 2) {
                        if !show.author.isEmpty { Text(show.author).lineLimit(1) }
                        Text(count(episodes.count, "episode")).font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            Button { setting = true } label: { Label("Settings", systemImage: "slider.horizontal.3") }
                                .buttonStyle(SoftButton(colour: Theme.shows)).fixedSize().accessibilityLabel("Show settings").accessibilityIdentifier("show-settings")
                            let all = store.data.liveNotes.count { $0.showID == show.id }
                            if all > 0 {
                                Button { desk.openNotes(ofShow: show.id) } label: { Label(count(all, "note"), systemImage: Part.notes.symbol) }
                                    .buttonStyle(SoftButton(colour: Theme.notes)).fixedSize().accessibilityIdentifier("show-notes")
                            }
                        }
                        .padding(.top, 3)
                    }
                    Spacer(minLength: 0)
                }
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 6, trailing: 10))
                if let problem = feeds.problem(for: show) { ProblemLine(text: problem, id: "show-feed-problem") }
            }
            Section {
                ForEach(episodes) { e in row(e, notes: kept[e.id] ?? 0) }
                if episodes.isEmpty {
                    Text("No episodes here yet. Pull down to read the feed again.").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("show-no-episodes")
                }
            } header: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    SmallHeading(text: "Episodes", colour: Theme.shows)
                    Text("newest first").font(.subheadline).quietDetail().textCase(nil)
                }
            } footer: {
                if !episodes.isEmpty { Text("Tap plays. Swipe or hold an episode for the queue, the download and “played”.").accessibilityIdentifier("show-hint") }
            }
        }
        .compactSections().contentMargins(.top, 4, for: .scrollContent)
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
                    HeardLine(episode: e, mark: mark, isCurrent: isCurrent)
                    if case .failed(let why) = state { ProblemLine(text: why, id: "episode-problem-\(e.id)") }
                }
                Spacer(minLength: 4)
                if notes > 0 { KeptCount(n: notes) }
                if played { Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.ink(Theme.shows, scheme)).accessibilityLabel("Played") }
                DownloadMark(state: state)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

/// The grey line and the bar of an episode. A view of its own: only the one in the player follows the seconds, not the whole list.
private struct HeardLine: View {
    @Environment(Player.self) private var player
    var episode: FeedEpisode, mark: EpisodeMark?, isCurrent: Bool
    var body: some View {
        let at = isCurrent ? player.position : mark?.position ?? 0, played = mark?.played == true
        Text(EpisodeLine.text(date: episode.date, duration: episode.duration, position: at, played: played) + (episode.isVideo ? " · video" : "") + (isCurrent ? " · in the player" : ""))
            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        if let part = EpisodeLine.part(position: at, duration: episode.duration > 0 ? episode.duration : mark?.duration ?? 0, played: played) { HeardBar(part: part) }
    }
}

/// A show's own settings: its new episodes by themselves, its speed, its opening and its end, or remove the show.
struct ShowSettingsSheet: View {
    var show: Show
    var onRemoved: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var bySelf: Bool
    @State private var speed: Double?
    @State private var opening: Double
    @State private var end: Double
    @State private var asksRemove = false

    init(show: Show, onRemoved: @escaping () -> Void) {
        self.show = show; self.onRemoved = onRemoved
        _bySelf = State(initialValue: show.downloadsBySelf); _speed = State(initialValue: show.speed)
        _opening = State(initialValue: show.skipStart); _end = State(initialValue: show.skipEnd)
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
                    Toggle("Its own speed", isOn: Binding(get: { speed != nil }, set: { speed = $0 ? store.data.settings.speed : nil })).tint(Theme.shows).accessibilityIdentifier("show-own-speed")
                    if let now = speed {
                        Stepper(value: Binding(get: { now }, set: { speed = AppSettings.speed($0) }), in: AppSettings.speeds, step: 0.1) { value("Speed", ListenText.speed(now)) }.accessibilityIdentifier("show-speed")
                    }
                } footer: { if speed == nil { Text("Now it plays at the speed of all shows, \(ListenText.speed(store.data.settings.speed)).") } }
                Section {
                    Stepper(value: $opening, in: 0...ShowEnds.longest, step: ShowEnds.step) { value("Jump over the opening", seconds(opening)) }.accessibilityIdentifier("show-opening")
                    Stepper(value: $end, in: 0...ShowEnds.longest, step: ShowEnds.step) { value("Jump over the end", seconds(end)) }.accessibilityIdentifier("show-end")
                } footer: { Text("For music and adverts that are the same every time. An episode then begins later and counts as played earlier.") }
                Section {
                    RemoveButton(text: "Remove show") { asksRemove = true }.accessibilityIdentifier("show-remove")
                } footer: { Text("Your notes from this show stay.") }
            }
            .formStyle(.grouped).tightPage()
            .navigationTitle(show.title).inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("show-settings-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if store.editShow(show.id, { $0.downloadsBySelf = bySelf; $0.speed = speed; $0.skipStart = opening; $0.skipEnd = end }) { dismiss() } }
                        .mainButton(Theme.shows).accessibilityIdentifier("show-settings-save")
                }
            }
            .confirmationDialog("Remove “\(show.title)”?", isPresented: $asksRemove, titleVisibility: .visible) {
                Button("Remove show") { if store.removeShow(show.id) { dismiss(); onRemoved() } }.accessibilityIdentifier("show-remove-yes")
                Button("Cancel", role: .cancel) {}
            } message: { Text("Your notes from this show stay. You can undo it for 10 seconds.") }
        }
        .macSheet(width: 420, height: 460)
        .screenID("show-settings-screen")
    }
    private func value(_ title: String, _ now: String) -> some View { HStack { Text(title); Spacer(minLength: 8); Text(now).monospacedDigit().foregroundStyle(.secondary) } }
    private func seconds(_ s: Double) -> String { s <= 0 ? "Off" : TimeText.text(s) }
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
                        TextField("Name of the show", text: $words, prompt: Text("The Morning Desk")).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).autocorrectionDisabled().submitLabel(.search)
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
                    TextField("Feed address", text: $address, prompt: Text(verbatim: "https://feeds.example.com/show")).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).addressPad().accessibilityIdentifier("add-address")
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
            Artwork(address: f.artwork, seed: f.title, size: 48, colour: Theme.shows)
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
