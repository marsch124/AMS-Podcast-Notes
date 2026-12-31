import Foundation
import Observation
import PodcastCore

/// The shows' feeds: each show's list of episodes (kept on this device, not shared), and the search for new shows.
/// 🚧 STUB (0.1 foundation): the engine lane fills every body. With `-sample` it gives invented episodes.
@MainActor @Observable
final class Feeds {
    private(set) var isRefreshing = false
    /// When the feeds were last read on this device.
    private(set) var lastRefreshed: Date?
    /// Why the last refresh did not work, in plain words ("No internet"); nil when it did.
    private(set) var lastProblem: String?

    private let store: Store
    init(store: Store) { self.store = store }

    /// The show's episodes as its feed listed them last, newest first. Empty until it was read once.
    func episodes(for show: Show) -> [FeedEpisode] { Store.isSample ? Sample.feedEpisodes(for: show) : [] }
    /// One episode by its id (`EpisodeMark.id`), from the lists on this device.
    func episode(_ id: String) -> FeedEpisode? {
        guard Store.isSample else { return nil }
        return store.data.liveShows.flatMap { Sample.feedEpisodes(for: $0) }.first { $0.id == id }
    }
    /// Why this show's feed could not be read last time; nil when it could.
    func problem(for show: Show) -> String? { nil }
    /// Reads one feed again (and fills the show's title, author, picture and language through `store.fillShow`).
    func refresh(show: Show) async {}
    func refreshAll() async {}
    /// Apple's podcast search, by name.
    func search(_ words: String) async -> [FoundShow] { Store.isSample && !words.trimmed.isEmpty ? FoundShow.sample : [] }
    /// Adds a found show to his list (once) and reads its feed.
    func add(_ found: FoundShow) { store.addShow(Show(title: found.title, author: found.author, feed: found.feed, artwork: found.artwork)) }
}
