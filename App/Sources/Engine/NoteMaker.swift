import Foundation
import Observation
import PodcastCore

/// From a press to a finished note: cuts the sound bit, listens for the spoken comment, makes the words and the
/// one-line summary, all on the device. 🚧 STUB (0.1 foundation): the engine lane fills it.
@MainActor @Observable
final class NoteMaker {
    /// Notes that are still on their way (sound being cut, words being made).
    private(set) var pending = 0

    private let store: Store
    init(store: Store) {
        self.store = store
        if Store.isSample { pending = store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.count }
    }

    /// Tries a note again that failed or has sound only.
    func retry(_ noteID: String) {}
}
