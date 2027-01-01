import Foundation
import Observation
import PodcastCore
#if os(iOS)
import UIKit
#endif

/// The shows' feeds: each show's list of episodes (kept on this device in Application Support, not shared), and
/// the search for new shows. Read at the start, when he pulls, when a new show arrives ("Bring in"), and by
/// itself at most every three hours. With `-sample` it gives invented episodes and never asks the network.
@MainActor @Observable
final class Feeds {
    private(set) var isRefreshing = false
    /// When the feeds were last read on this device.
    private(set) var lastRefreshed: Date?
    /// Why the last refresh did not work, in plain words ("No internet"); nil when it did.
    private(set) var lastProblem: String?

    nonisolated static let noInternet = "No internet"
    nonisolated static let unreadable = "This feed could not be read"

    private var lists: [String: [FeedEpisode]] = [:]
    private var problems: [String: String] = [:]
    @ObservationIgnored private var byID: [String: FeedEpisode] = [:]
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var running = Set<String>()
    @ObservationIgnored private var tried = Set<String>()
    /// What the server said last time, so that an unchanged feed is not sent again.
    @ObservationIgnored private var marks: [String: Mark] = [:]
    private struct Mark: Codable, Sendable { var etag: String?; var modified: String?; var readAt: Date?; var reads: Int? }
    /// Raised when a feed's list holds something new (2 = the shows' own transcripts, 3 = chapters and texts): every feed is then read afresh once.
    private static let reads = 3

    /// Told after each feed that was read.
    @ObservationIgnored var onRead: ((Show, [FeedEpisode]) -> Void)?
    private let store: Store
    private let downloads: Downloads
    private static let lastKey = "feedsLastRefreshed"
    private nonisolated static var folder: URL { Engine.folder("Feeds") }
    private nonisolated static var marksURL: URL { folder.appendingPathComponent("marks.json") }
    private nonisolated static func listURL(_ showID: String) -> URL { folder.appendingPathComponent(showID + ".json") }
    private nonisolated static func textsURL(_ showID: String) -> URL { folder.appendingPathComponent(showID + ".texts.json") }
    /// The episode's text as its feed writes it, from this device; nil when there is none. Read only when he opens it.
    nonisolated static func text(showID: String, key: String) async -> String? {
        await Task.detached(priority: .userInitiated) { LocalFile.read([String: String].self, textsURL(showID))?[key] }.value
    }
    private nonisolated static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 25
        c.timeoutIntervalForResource = 90
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c)
    }()

    init(store: Store, downloads: Downloads) {
        self.store = store; self.downloads = downloads
        guard Engine.plays else { return }
        lastRefreshed = UserDefaults.standard.object(forKey: Feeds.lastKey) as? Date
        Task { await self.start() }
        #if os(iOS)
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.refreshIfDue() }
        }
        #endif
    }

    // MARK: What the screens ask

    /// The show's episodes as its feed listed them last, newest first. Empty until it was read once.
    func episodes(for show: Show) -> [FeedEpisode] { Store.isSample ? Sample.feedEpisodes(for: show) : lists[show.id] ?? [] }
    /// One episode by its id (`EpisodeMark.id`), from the lists on this device.
    func episode(_ id: String) -> FeedEpisode? {
        if Store.isSample { return store.data.liveShows.flatMap { Sample.feedEpisodes(for: $0) }.first { $0.id == id } }
        _ = lists.count     // so that a screen asking for one episode is told when the lists change
        return byID[id]
    }
    /// Why this show's feed could not be read last time; nil when it could.
    func problem(for show: Show) -> String? { problems[show.id] }

    /// Reads one feed again (and fills the show's title, author, picture and language through `store.fillShow`).
    func refresh(show: Show) async {
        guard Engine.plays, !running.contains(show.id) else { return }
        running.insert(show.id); defer { running.remove(show.id) }
        tried.insert(show.id)
        let mark = lists[show.id] == nil || marks[show.id]?.reads != Feeds.reads ? nil : marks[show.id]
        let result = await Feeds.read(show.feed, etag: mark?.etag, modified: mark?.modified)
        // He removed the show while its feed was on its way.
        guard let now = store.data.show(show.id) else { return }
        switch result {
        case .same:
            problems[show.id] = nil
            marks[show.id]?.readAt = Date()
            downloads.fetchBySelf(show: now, episodes: lists[show.id] ?? [])
            onRead?(now, lists[show.id] ?? [])
        case .feed(let feed, let etag, let modified):
            let list = feed.episodes(for: now)
            problems[show.id] = nil
            setList(list, for: show.id)
            marks[show.id] = Mark(etag: etag, modified: modified, readAt: Date(), reads: Feeds.reads)
            LocalFile.write(list, to: Feeds.listURL(show.id))
            LocalFile.write(feed.texts, to: Feeds.textsURL(show.id))
            store.fillShow(show.id) { s in
                // Added by its address: until the feed is read, the address stands in for the name.
                if s.title.trimmed.isEmpty || s.title == URL(string: Feed.addresses(s.feed).first ?? "")?.host, !feed.title.isEmpty { s.title = feed.title }
                if !feed.author.isEmpty { s.author = feed.author }
                if !feed.artwork.isEmpty { s.artwork = feed.artwork }
                if !feed.language.isEmpty { s.language = feed.language }
            }
            downloads.fetchBySelf(show: store.data.show(show.id) ?? now, episodes: list)
            onRead?(store.data.show(show.id) ?? now, list)
        case .problem(let why):
            problems[show.id] = why
        case .stopped:
            tried.remove(show.id)
            return
        }
        LocalFile.write(marks, to: Feeds.marksURL)
    }

    func refreshAll() async {
        guard Engine.plays, !isRefreshing else { return }
        isRefreshing = true; defer { isRefreshing = false }
        await whenLoaded()
        let shows = store.data.liveShows
        // Six feeds at a time.
        var rest = shows[...]
        while !rest.isEmpty {
            let batch = rest.prefix(6); rest = rest.dropFirst(6)
            await withTaskGroup(of: Void.self) { group in
                for s in batch { group.addTask { await self.refresh(show: s) } }
            }
        }
        // Stopped on the way (he let go of the list): nothing is known, so the next look comes as if this one had not been.
        guard !Task.isCancelled else { return }
        let failed = shows.filter { problems[$0.id] != nil }
        if failed.isEmpty { lastProblem = nil }
        else if failed.allSatisfy({ problems[$0.id] == Feeds.noInternet }) { lastProblem = Feeds.noInternet }
        else if failed.count == 1 { lastProblem = "\(failed[0].title): \(problems[failed[0].id] ?? Feeds.unreadable)" }
        else { lastProblem = "\(failed.count) feeds could not be read" }
        if failed.count < shows.count || shows.isEmpty {
            lastRefreshed = Date()
            UserDefaults.standard.set(lastRefreshed, forKey: Feeds.lastKey)
        }
        downloads.tidy()
    }

    /// In the background: only the shows he wants to be told of, six at a time (iOS gives about half a minute).
    func readTold() async {
        guard Engine.plays else { return }
        for _ in 0..<100 where !loaded { try? await Task.sleep(for: .milliseconds(50)) }
        guard loaded else { return }
        var rest = store.data.liveShows.filter(\.tells)[...]
        while !rest.isEmpty, !Task.isCancelled {
            let batch = rest.prefix(6); rest = rest.dropFirst(6)
            await withTaskGroup(of: Void.self) { group in for s in batch { group.addTask { await self.refresh(show: s) } } }
            // One that was being read already is waited for.
            while !Task.isCancelled, batch.contains(where: { running.contains($0.id) }) { try? await Task.sleep(for: .milliseconds(100)) }
        }
    }

    /// Episodes of all his shows by word: in the title, the show's name or the text. At most a hundred, the best first, then the newest.
    func searchEpisodes(_ query: String) async -> [FeedEpisode] {
        let words = EpisodeSearch.words(query)
        guard !words.isEmpty else { return [] }
        let shows = store.data.liveShows.map { (id: $0.id, title: $0.title, list: episodes(for: $0)) }, sample = Store.isSample
        let work = Task.detached(priority: .userInitiated) { () -> [FeedEpisode] in
            var hits: [(e: FeedEpisode, rank: Int)] = []
            for s in shows {
                if Task.isCancelled { return [] }
                let texts = sample ? [:] : LocalFile.read([String: String].self, Feeds.textsURL(s.id)) ?? [:]
                for e in s.list { let r = EpisodeSearch.rank(e, show: s.title, text: texts[e.key] ?? "", words: words); if r > 0 { hits.append((e, r)) } }
            }
            return hits.sorted { ($0.rank, $0.e.date ?? .distantPast) > ($1.rank, $1.e.date ?? .distantPast) }.prefix(100).map(\.e)
        }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    /// Apple's podcast search, by name.
    /// `quiet`: asked by the app itself, so nothing is said about it.
    func search(_ words: String, quiet: Bool = false) async -> [FoundShow] {
        let wanted = words.trimmed
        guard !wanted.isEmpty else { return [] }
        if Store.isSample { return FoundShow.sample }
        guard !Engine.isQuiet else { return [] }
        var parts = URLComponents(string: "https://itunes.apple.com/search")!
        parts.queryItems = [URLQueryItem(name: "media", value: "podcast"), URLQueryItem(name: "entity", value: "podcast"),
                            URLQueryItem(name: "limit", value: "30"), URLQueryItem(name: "term", value: wanted)]
        guard let url = parts.url else { return [] }
        struct Answer: Decodable {
            struct Item: Decodable { var collectionName: String?; var artistName: String?; var feedUrl: String?; var artworkUrl600: String?; var artworkUrl100: String? }
            var results: [Item]
        }
        do {
            let (data, response) = try await Feeds.session.data(from: url)
            guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false else { if !quiet { lastProblem = "The search did not answer. Try again in a moment." }; return [] }
            let answer = try JSONDecoder().decode(Answer.self, from: data)
            if !quiet { lastProblem = nil }
            var seen = Set<String>()
            return answer.results.compactMap { r in
                guard let feed = r.feedUrl?.trimmed, !feed.isEmpty, let title = r.collectionName?.trimmed, !title.isEmpty else { return nil }
                let found = FoundShow(title: title, author: r.artistName?.trimmed ?? "", feed: feed, artwork: r.artworkUrl600 ?? r.artworkUrl100 ?? "")
                return seen.insert(found.id).inserted ? found : nil
            }
        } catch {
            if (error as? URLError)?.code == .cancelled || error is CancellationError { return [] }
            if !quiet { lastProblem = Engine.isNoInternet(error) ? Feeds.noInternet : "The search did not answer. Try again in a moment." }
            return []
        }
    }

    /// Adds a found show to his list (once) and reads its feed.
    func add(_ found: FoundShow) {
        let show = Show(title: found.title, author: found.author, feed: found.feed, artwork: found.artwork)
        guard store.addShow(show), Engine.plays else { return }
        Task { if let s = self.store.data.show(show.id) { await self.refresh(show: s) } }
    }

    // MARK: By itself

    private func start() async {
        // The lists kept on this device, read off the screen's thread.
        let ids = store.data.shows.items.map(\.id)
        let (lists, marks) = await Task.detached(priority: .userInitiated) { () -> ([String: [FeedEpisode]], [String: Mark]) in
            var out: [String: [FeedEpisode]] = [:]
            for id in ids { if let l = LocalFile.read([FeedEpisode].self, Feeds.listURL(id)) { out[id] = l } }
            return (out, LocalFile.read([String: Mark].self, Feeds.marksURL) ?? [:])
        }.value
        for (id, l) in lists where self.lists[id] == nil { setList(l, for: id) }
        self.marks = marks.merging(self.marks) { _, mine in mine }
        loaded = true
        watchShows()
        await refreshIfDue()
    }
    private func whenLoaded() async { while !loaded { try? await Task.sleep(for: .milliseconds(50)) } }

    private func refreshIfDue() async {
        // Started by iOS in the background: only the shows he is told of are read (`readTold`).
        guard Engine.plays, loaded, !Engine.isInBack else { return }
        if Refresh.isDue(last: lastRefreshed, now: Date()), !store.data.liveShows.isEmpty { await refreshAll() } else { await readNewShows() }
    }

    /// A show whose feed was never read on this device (just added, brought in, or added on another device).
    private func readNewShows() async {
        guard loaded else { return }
        let fresh = store.data.liveShows.filter { lists[$0.id] == nil && !tried.contains($0.id) && !running.contains($0.id) }
        guard !fresh.isEmpty else { return }
        // One that was read on this device before only needs its list from the disk.
        var rest = fresh[...]
        while !rest.isEmpty {
            let batch = rest.prefix(6); rest = rest.dropFirst(6)
            await withTaskGroup(of: Void.self) { group in
                for s in batch { group.addTask { await self.refresh(show: s) } }
            }
        }
    }

    /// Told whenever the list of shows changes ("Bring in" puts 28 there at once).
    private func watchShows() {
        withObservationTracking { _ = store.data.shows.items.count } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.watchShows()
                await self.readNewShows()
            }
        }
    }

    private func setList(_ list: [FeedEpisode], for showID: String) {
        for e in lists[showID] ?? [] { byID[e.id] = nil }
        for e in list { byID[e.id] = e }
        lists[showID] = list
    }

    // MARK: Reading a feed

    private enum Read: Sendable {
        case feed(ParsedFeed, etag: String?, modified: String?)
        /// The server says nothing changed.
        case same
        case problem(String)
        /// iOS ended the time the app had in the background: nothing is known.
        case stopped
    }

    /// Asks https first; plain http only for an address that was given as http.
    private nonisolated static func read(_ address: String, etag: String?, modified: String?) async -> Read {
        var last = Read.problem(unreadable)
        for a in Feed.addresses(address) {
            guard let url = URL(string: a) else { continue }
            var request = URLRequest(url: url)
            request.setValue("application/rss+xml, application/xml;q=0.9, */*;q=0.5", forHTTPHeaderField: "Accept")
            if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
            if let modified { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
            do {
                let (data, response) = try await session.data(for: request)
                let http = response as? HTTPURLResponse
                if http?.statusCode == 304 { return .same }
                guard http.map({ (200..<300).contains($0.statusCode) }) ?? true else { last = .problem(unreadable); continue }
                guard let feed = Feed.parse(data) else { last = .problem(unreadable); continue }
                return .feed(feed, etag: http?.value(forHTTPHeaderField: "ETag"), modified: http?.value(forHTTPHeaderField: "Last-Modified"))
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { return .stopped }
                last = .problem(Engine.isNoInternet(error) ? noInternet : unreadable)
            }
        }
        return last
    }
}
