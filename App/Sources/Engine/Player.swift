import Foundation
import Observation
import PodcastCore

/// The podcast player. 🚧 STUB (0.1 foundation): the engine lane fills every body; the properties and the
/// signatures are the contract (Docs/INTERFACES.md). With `-sample` it shows an invented episode at 23:41.
@MainActor @Observable
final class Player {
    private(set) var current: PlayingEpisode?
    private(set) var isPlaying = false
    /// In seconds of the episode.
    private(set) var position: TimeInterval = 0
    /// 0 = not known yet.
    private(set) var duration: TimeInterval = 0
    private(set) var speed: Double = 1
    /// When the sleep timer stops the podcast; nil = off.
    private(set) var sleepEndsAt: Date?
    /// The moments of the notes kept in the current episode (seconds), for marks on the time line.
    private(set) var notesKeptInCurrent: [TimeInterval] = []
    /// The short line after a press: "Kept", or why not ("Nothing is playing"). Goes by itself after a moment.
    private(set) var lastKeepMessage: String?
    /// Why it does not play, in plain words; nil when all is well.
    private(set) var problem: String?

    private let store: Store
    private let downloads: Downloads
    private let noteMaker: NoteMaker

    init(store: Store, downloads: Downloads, noteMaker: NoteMaker) {
        self.store = store; self.downloads = downloads; self.noteMaker = noteMaker
        speed = store.data.settings.speed
        if Store.isSample, !LaunchArg.has("-empty"), let e = store.data.inProgress.first, let show = store.data.show(e.showID) {
            current = PlayingEpisode(show: show, episode: e, artwork: nil)
            position = e.position; duration = e.duration
            notesKeptInCurrent = store.data.noteTimes(inEpisode: e.id)
        }
    }

    /// Plays an episode from a feed's list, from where he stopped. (Remembers it in the store.)
    func play(_ episode: FeedEpisode) { if let m = store.remember(episode) { play(m) } }
    /// Plays an episode he touched before (the queue, "carry on").
    func play(_ episode: EpisodeMark) {
        guard let show = store.data.show(episode.showID) else { problem = "This show is not in your list any more."; return }
        current = PlayingEpisode(show: show, episode: episode, artwork: URL(string: show.artwork))
        position = episode.position; duration = episode.duration
        notesKeptInCurrent = store.data.noteTimes(inEpisode: episode.id)
        isPlaying = true
    }
    /// Play or pause.
    func toggle() { if current != nil { isPlaying.toggle() } }
    func seek(to seconds: TimeInterval) { position = max(0, duration > 0 ? min(seconds, duration) : seconds) }
    /// Back 15 = `jump(by: -15)`, ahead 30 = `jump(by: 30)`.
    func jump(by seconds: TimeInterval) { seek(to: position + seconds) }
    /// 0.8 … 2.5; remembered in Settings.
    func setSpeed(_ wanted: Double) { speed = AppSettings.speed(wanted); store.editSettings { $0.speed = self.speed } }
    /// nil or 0 = off.
    func setSleep(minutes: Int?) { sleepEndsAt = minutes.flatMap { $0 > 0 ? Date().addingTimeInterval(Double($0) * 60) : nil } }
    /// The next episode of the queue.
    func playNext() { if let next = store.data.queued.first { store.queueTake(next.id); play(next) } }
    /// Keeps the half minute before now and the seconds after as a note. The result shows through the store
    /// (a new note) and in `lastKeepMessage`.
    func keep(from source: KeepSource) {
        lastKeepMessage = current == nil ? "Nothing is playing" : "Kept"
    }
}
