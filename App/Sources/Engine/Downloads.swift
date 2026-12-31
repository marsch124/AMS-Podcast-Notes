import Foundation
import Observation
import PodcastCore

/// The episodes' audio files on this device (never in iCloud, never shared).
/// 🚧 STUB (0.1 foundation): the engine lane fills every body. With `-sample` two episodes look fetched.
@MainActor @Observable
final class Downloads {
    /// What the audio files on this device take, in bytes.
    private(set) var bytesUsed: Int64 = 0

    private let store: Store
    init(store: Store) {
        self.store = store
        if Store.isSample, !LaunchArg.has("-empty") { bytesUsed = 412_000_000 }
    }

    /// `episodeID` is `EpisodeMark.id` / `FeedEpisode.id`.
    func state(of episodeID: String) -> DownloadState {
        guard Store.isSample, let i = store.data.queue.ids.firstIndex(of: episodeID) else { return .none }
        return i == 0 ? .here : i == 1 ? .loading(0.4) : .none
    }
    func fetch(_ episode: FeedEpisode) {}
    func remove(_ episodeID: String) {}
    /// The audio file when it is on this device.
    func localFile(for episodeID: String) -> URL? { nil }
}
