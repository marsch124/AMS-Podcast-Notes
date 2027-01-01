#if os(iOS)
import SwiftUI
import PodcastCore

/// What the player said after a press ("Kept"), shown for four seconds on whichever page is open.
private struct Said: ViewModifier {
    @Binding var text: String?
    @Environment(Player.self) private var player
    @State private var round = 0
    func body(content: Content) -> some View {
        content.onChange(of: player.lastKeepMessage) { _, new in
            guard let new else { return }
            text = new; round += 1
            let mine = round
            Task { try? await Task.sleep(for: .seconds(4)); if mine == round { text = nil } }
        }
    }
}

private extension String {
    /// The press was kept: gold and the bookmark. Anything else a press says is a warning.
    var isKept: Bool { hasPrefix("Kept") }
}

/// The player: a page on top, opened from the small player. The show's cover and its colour, the time line,
/// Apple's transport symbols, ONE main button (Keep), and speed, sleep and queue at the foot.
struct PlayerSheet: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(EpisodeFacts.self) private var facts
    @Environment(Downloads.self) private var downloads
    @Environment(\.dismiss) private var dismiss
    @State private var showsEpisode = PictureArgs.sheet("episode")
    /// `-kept` keeps the line up for a picture.
    @State private var said: String? = Store.isSample && LaunchArg.has("-kept") ? "Kept" : nil
    @State private var showsSpeed = PictureArgs.sheet("speed")
    @State private var tone = Color(CoverTone.plain)

    var body: some View {
        Group { if let now = player.current { playing(now) } else { nothing } }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { LinearGradient(colors: [tone.mix(with: .black, by: 0.18), tone.mix(with: .black, by: 0.62)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
            .environment(\.colorScheme, .dark)
            .task(id: player.current?.id) { await takeColour() }
            .task(id: "\(player.current?.id ?? "") \(TimeText.text(player.duration)) \(player.current.map { downloads.state(of: $0.id) == .here } ?? false)") {
                if let now = player.current { await facts.look(now.episode, duration: player.duration) }
            }
            .sheet(isPresented: $showsEpisode) { EpisodeSheet().notSavedAlert().testLook() }
            .modifier(Said(text: $said))
            .presentationDragIndicator(.visible)
            .onAppear { PictureArgs.apply(player) }
            .accessibilityAction(.escape) { dismiss() }
            .screenID("player-sheet")
    }

    private func takeColour() async {
        guard let now = player.current else { return }
        if Store.isSample { tone = Cover.colour(now.show.title); return }
        // No picture within a moment (no internet): the calm colour, never the one of the show before.
        let calm = Task {
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled, player.current?.id == now.id { withAnimation(.easeInOut(duration: 0.4)) { tone = Color(CoverTone.plain) } }
        }
        defer { calm.cancel() }
        var found: CoverTone.RGB?
        if let url = now.artwork { found = await Pictures.shared.tone(url) }
        if !Task.isCancelled { withAnimation(.easeInOut(duration: 0.4)) { tone = Color(found ?? CoverTone.plain) } }
    }

    // MARK: Something is loaded

    /// The largest cover that leaves everything on the screen; with very large text the page scrolls.
    private func playing(_ now: PlayingEpisode) -> some View {
        GeometryReader { geo in
            let widest = min(geo.size.width - 56, 460)
            // The iPad's window has no safe edge at the foot: the last row needs its own air there.
            let under: CGFloat = geo.safeAreaInsets.bottom > 0 ? 8 : 24
            ViewThatFits(in: .vertical) {
                page(now, cover: min(widest, geo.size.height * 0.44), under: under)
                page(now, cover: min(widest, geo.size.height * 0.3), under: under)
                page(now, cover: 110, under: under)
                ScrollView { page(now, cover: 110, under: under) }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func page(_ now: PlayingEpisode, cover: CGFloat, under: CGFloat) -> some View {
        VStack(spacing: 0) {
            StorageBanner().padding(.top, 24)
            Spacer(minLength: 24)
            Artwork(url: now.artwork, seed: now.show.title, size: cover)
                .scaleEffect(player.isPlaying ? 1 : 0.92).animation(.spring(duration: 0.35), value: player.isPlaying)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(now.episode.title).font(.title2.bold()).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("listen-title")
                Text([now.show.title, now.episode.date.map { DayText.brief($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .foregroundStyle(.white.opacity(0.75)).lineLimit(1).accessibilityIdentifier("listen-show")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !chapters.isEmpty { chapterLine.padding(.top, 6) }
            TimeLine(position: player.position, duration: player.duration, marks: player.notesKeptInCurrent, chapters: chapters.map(\.start)) { player.seek(to: $0) }.padding(.top, chapters.isEmpty ? 8 : 0)
            controls
            Button { player.keep(from: .button) } label: {
                Label(ListenText.keepButton(secondsBefore: store.data.settings.secondsBefore), systemImage: "bookmark.fill")
                    .font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent).tint(Theme.keepBright).controlSize(.extraLarge).accessibilityIdentifier("listen-keep")
            line.padding(.top, 6)
            Spacer(minLength: 10)
            foot
        }
        .padding(.horizontal, 28).padding(.bottom, under).frame(maxWidth: 516)
    }

    /// One line under the main button: what the press did, else what the player waits for or could not do, else the other way to press.
    @ViewBuilder private var line: some View {
        Group {
            if player.isListeningForComment {
                Label("Kept. Say your comment, or wait", systemImage: "bookmark.fill").fontWeight(.semibold).foregroundStyle(Theme.keepBright).accessibilityIdentifier("listen-comment")
            } else if let said {
                if said.isKept {
                    Label(said == "Kept" ? "Kept. Press again for half a minute more" : said, systemImage: "bookmark.fill").fontWeight(.semibold).foregroundStyle(Theme.keepBright).accessibilityIdentifier("listen-kept")
                } else {
                    Label { Text(said) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm) }.accessibilityIdentifier("listen-not-kept")
                }
            } else if let problem = player.problem {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm).accessibilityHidden(true)
                    Text(problem).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine).accessibilityIdentifier("listen-problem")
            } else {
                Text(store.data.settings.doubleKeeps ? "or double press on the AirPods" : "or triple press on the AirPods").foregroundStyle(.white.opacity(0.75)).accessibilityIdentifier("listen-keep-hint")
            }
        }
        .font(.footnote).labelStyle(.titleAndIcon)
    }

    private var chapters: [Chapter] { facts.episodeID == player.current?.id ? facts.chapters : [] }
    /// The chapter that plays, between "one back" and "one on"; a tap on its name opens the list.
    private var chapterLine: some View {
        let i = Chapters.index(at: player.position, in: chapters)
        return HStack(spacing: 4) {
            Button { player.chapter(next: false, of: chapters) } label: { Image(systemName: "backward.end.fill").frame(width: 36, height: 36).contentShape(Rectangle()) }
                .accessibilityLabel("Chapter before").accessibilityIdentifier("chapter-back")
            Button { showsEpisode = true } label: {
                Text(i.map { "\($0 + 1) of \(chapters.count) · \(chapters[$0].title)" } ?? "\(chapters.count) chapters").font(.subheadline.weight(.medium)).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 36).contentShape(Rectangle())
            }
            .accessibilityHint("Opens the chapters").accessibilityIdentifier("chapter-now")
            Button { player.chapter(next: true, of: chapters) } label: { Image(systemName: "forward.end.fill").frame(width: 36, height: 36).contentShape(Rectangle()) }
                .disabled(Chapters.next(from: player.position, in: chapters) == nil).accessibilityLabel("Next chapter").accessibilityIdentifier("chapter-next")
        }
        .buttonStyle(.plain)
    }

    private var controls: some View {
        let back = store.data.settings.jumpBack, ahead = store.data.settings.jumpAhead
        return controls(back, ahead)
    }
    private func controls(_ back: Int, _ ahead: Int) -> some View {
        HStack(spacing: 0) {
            Spacer()
            Button { player.jumpBack() } label: { Image(systemName: "gobackward.\(back)").font(.title).frame(width: 60, height: 60).contentShape(Rectangle()) }
                .accessibilityLabel("Back \(back) seconds").accessibilityIdentifier("listen-back")
            Spacer()
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 44)).frame(width: 76, height: 64).contentShape(Rectangle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("listen-play")
            Spacer()
            Button { player.jumpAhead() } label: { Image(systemName: "goforward.\(ahead)").font(.title).frame(width: 60, height: 60).contentShape(Rectangle()) }
                .accessibilityLabel("Ahead \(ahead) seconds").accessibilityIdentifier("listen-ahead")
            Spacer()
        }
        .buttonStyle(.plain).padding(.vertical, 4)
    }

    /// Speed (and sound), sleep, the speaker, the episode's page and the queue: a figure or a symbol with its word, on one piece of glass.
    private var foot: some View {
        HStack(spacing: 0) {
            Button { showsSpeed = true } label: { item("Speed") { Text(ListenText.speed(player.speed) + "×").font(.headline).monospacedDigit() } }
                .accessibilityLabel("Speed " + ListenText.speed(player.speed)).accessibilityIdentifier("listen-speed")
                .popover(isPresented: $showsSpeed) { SpeedPicker().environment(\.colorScheme, .dark).presentationCompactAdaptation(.popover).presentationBackground(Color(white: 0.15)) }
            Menu {
                Button("Off") { player.setSleep(minutes: nil) }.accessibilityIdentifier("sleep-off")
                ForEach([15, 30, 45, 60], id: \.self) { m in Button("\(m) min") { player.setSleep(minutes: m) }.accessibilityIdentifier("sleep-\(m)") }
                Button("End of episode") { player.setSleepAtEndOfEpisode() }.accessibilityIdentifier("sleep-end")
            } label: {
                TimelineView(.periodic(from: .now, by: 20)) { time in
                    let on = player.sleepsAtEndOfEpisode || (player.sleepEndsAt.map { $0 > time.date } ?? false)
                    item(player.sleepsAtEndOfEpisode ? "At the end" : on ? ListenText.sleep(endsAt: player.sleepEndsAt, now: time.date) : "Sleep") {
                        Image(systemName: on ? "moon.fill" : "moon").font(.title3)
                    }
                }
            }
            .accessibilityIdentifier("listen-sleep")
            item(player.speakerName ?? "Speaker") { Image(systemName: "airplay.audio").font(.title3) }
                .accessibilityHidden(true)
                .overlay { SpeakerButton() }
            Button { showsEpisode = true } label: { item("Episode") { Image(systemName: "text.alignleft").font(.title3) } }
                .accessibilityLabel("Chapters and text of the episode").accessibilityIdentifier("listen-episode")
            Button { dismiss(); desk.part = .queue } label: { item("Queue \(store.data.queued.count)") { Image(systemName: "list.bullet").font(.title3) } }
                .accessibilityIdentifier("listen-queue")
        }
        .buttonStyle(.plain).padding(.vertical, 4).glassEffect(.regular, in: Capsule())
    }
    private func item(_ word: String, @ViewBuilder _ top: () -> some View) -> some View {
        VStack(spacing: 1) { top().frame(minHeight: 24); Text(word).font(.caption).lineLimit(1).minimumScaleFactor(0.8) }
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
    }

    // MARK: Nothing is loaded

    private var nothing: some View {
        ContentUnavailableView {
            Label("Nothing is playing", systemImage: "play.circle")
        } description: { Text(player.problem ?? "Choose an episode from your shows.") } actions: {
            Button("Choose an episode") { dismiss(); desk.part = .shows }.mainButton(Theme.listen).accessibilityIdentifier("listen-choose")
        }
        .accessibilityIdentifier("listen-empty")
    }
}

/// The small player in Apple's own place for it: the glass above the tab bar. A tap opens the player.
struct SmallPlayer: View {
    @Environment(Player.self) private var player
    @Environment(Desk.self) private var desk
    @Environment(\.tabViewBottomAccessoryPlacement) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var said: String?

    var body: some View {
        HStack(spacing: 10) {
            if let now = player.current {
                Button { desk.showsPlayer = true } label: {
                    HStack(spacing: 10) {
                        Artwork(url: now.artwork, seed: now.show.title, size: 30)
                        VStack(alignment: .leading, spacing: 0) {
                            // Folded there is one line only: what a press did goes before the title.
                            if place != .inline || message == nil { Text(now.episode.title).font(.subheadline.weight(.semibold)).lineLimit(1) }
                            if place != .inline || message != nil { detail }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Open the player: \(now.episode.title)").accessibilityValue(message ?? "").accessibilityIdentifier("mini-open")
                Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("mini-play")
                Button { player.keep(from: .button) } label: {
                    Label("Keep", systemImage: "bookmark.fill").labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold)).foregroundStyle(gold).frame(minHeight: 44).contentShape(Rectangle())
                }
                .fixedSize().accessibilityIdentifier("mini-keep")
            } else if let problem = player.problem {
                ProblemLine(text: problem, id: "mini-problem")
                Spacer(minLength: 0)
            } else {
                Label("Nothing is playing", systemImage: "play.circle").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("mini-empty")
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 14)
        // Apple's glass bar has one height; larger words would be cut in it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .modifier(Said(text: $said))
        .onAppear { PictureArgs.apply(player) }
        .accessibilityElement(children: .contain).accessibilityIdentifier("mini-player")
    }

    private var gold: Color { Theme.ink(Theme.keep, scheme) }
    /// What the last press did, or what the player waits for or could not do; nil when there is nothing to say.
    private var message: String? { player.isListeningForComment ? "Say your comment, or wait" : said ?? player.problem }
    private var detail: some View {
        Group {
            if player.isListeningForComment || said?.isKept == true {
                Text(message ?? "").foregroundStyle(gold).fontWeight(.semibold).accessibilityIdentifier("mini-kept")
            } else if let problem = said ?? player.problem {
                HStack(spacing: 4) { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm); Text(problem).foregroundStyle(.secondary) }.accessibilityIdentifier("mini-problem")
            } else {
                Text(player.duration > 0 ? TimeText.text(max(0, player.duration - player.position)) + " left" : player.current?.show.title ?? "").foregroundStyle(.secondary)
            }
        }
        .font(.caption).monospacedDigit().lineLimit(1)
    }
}

/// Search, in its own place at the end of the tab bar: the notes by any word, and the shows by name.
struct SearchScreen: View {
    @Environment(Store.self) private var store
    @Environment(NoteMaker.self) private var noteMaker
    enum Place: Hashable { case note(String), show(String) }
    @State private var path: [Place] = []
    @State private var query = Store.isSample ? LaunchArg.value("-search") ?? "" : ""
    @State private var look = Store.isSample ? SearchPlace(rawValue: LaunchArg.value("-look-in") ?? "") ?? .everything : .everything
    @State private var episodes: [FeedEpisode] = []
    @State private var searching = false
    @Environment(Feeds.self) private var feeds

    var body: some View {
        NavigationStack(path: $path) {
            let asked = !query.trimmed.isEmpty
            let notes = asked && look != .episodes ? NoteGroups.byEpisode(NoteSearch.filter(store.data.liveNotes, query, in: look)).flatMap(\.notes) : []
            let shows = look != .everything ? [] : ShowSearch.filter(store.data.liveShows, query)
            List {
                StorageRow()
                if !notes.isEmpty {
                    Section {
                        ForEach(notes) { note in
                            NavigationLink(value: Place.note(note.id)) {
                                VStack(alignment: .leading, spacing: 1) {
                                    if let line = note.firstLine { Text(line).lineLimit(2) }
                                    if let status = noteMaker.line(for: note) { NoteStatus(note: note, text: status) }
                                    Text((note.archived ? "Archive · " : "") + note.episodeTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            .accessibilityIdentifier("found-\(note.id)")
                        }
                    } header: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            PartHeading(text: "Notes", symbol: Part.notes.symbol, colour: Theme.notes)
                            Text(SearchCount.text(found: notes.count, total: store.data.liveNotes.count)).font(.subheadline).quietDetail().textCase(nil).accessibilityIdentifier("notes-count")
                        }
                    }
                }
                if asked, look == .episodes, !episodes.isEmpty { FoundEpisodes(episodes: episodes) }
                if !shows.isEmpty {
                    Section {
                        ForEach(shows) { show in NavigationLink(value: Place.show(show.id)) { ShowRow(show: show) }.accessibilityIdentifier("found-\(show.id)") }
                    } header: { PartHeading(text: "Shows", symbol: Part.shows.symbol, colour: Theme.shows) }
                }
            }
            .compactSections()
            .overlay {
                if !asked { ContentUnavailableView("Search", systemImage: "magnifyingglass", description: Text(look == .comments ? "Any word you said or wrote yourself." : look == .episodes ? "Any word in the title or the text of an episode of your shows." : "Any word in a note, or the name of a show.")) }
                else if look == .episodes, searching { ProgressView() }
                else if notes.isEmpty, shows.isEmpty, look != .episodes || episodes.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Search").searchable(text: $query, prompt: "Notes and shows")
            .searchScopes($look, activation: .onSearchPresentation) { ForEach(SearchPlace.allCases, id: \.self) { Text($0.title).tag($0) } }
            .task(id: look == .episodes ? query : "") {
                guard look == .episodes, !query.trimmed.isEmpty else { episodes = []; searching = false; return }
                searching = episodes.isEmpty
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
                let found = await feeds.searchEpisodes(query)
                if !Task.isCancelled { episodes = found; searching = false }
            }
            .navigationDestination(for: Place.self) { p in
                switch p {
                case .note(let id): NoteScreen(noteID: id) { path.removeAll() }
                case .show(let id): ShowPage(showID: id) { path.removeAll() }
                }
            }
        }
        .screenID("search-screen")
    }
}
#endif
