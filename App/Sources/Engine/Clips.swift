import Foundation
import Observation
import PodcastCore

/// The notes' sound bits: one small file per note in `Clips/` of the app's iCloud folder (`store.clipsFolder`),
/// written once and never rewritten. Plays one at a time, on iPhone, iPad and Mac.
/// 🚧 STUB (0.1 foundation): the engine lane fills every body.
@MainActor @Observable
final class Clips {
    /// The note whose sound bit is playing now.
    private(set) var playingNoteID: String?
    /// Why a sound bit could not be played, in plain words ("Still coming from iCloud"); nil when all is well.
    private(set) var problem: String?

    private let store: Store
    init(store: Store) { self.store = store }

    /// Where the note's sound bit lies; nil when the note has none (yet) or the folder is not known yet.
    func url(for note: Note) -> URL? {
        guard !note.clipFile.isEmpty, let dir = store.clipsFolder else { return nil }
        return dir.appendingPathComponent(note.clipFile)
    }
    func play(_ note: Note) { playingNoteID = note.clipFile.isEmpty ? nil : note.id }
    func stop() { playingNoteID = nil }
    func isPlaying(_ note: Note) -> Bool { playingNoteID == note.id }
}
