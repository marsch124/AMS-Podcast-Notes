import Foundation
import Observation
import AVFoundation
import PodcastCore

/// The notes' sound bits: one small file per note in `Clips/` of the app's iCloud folder (`store.clipsFolder`),
/// written once and never rewritten. Plays one at a time, on iPhone, iPad and Mac. A note's spoken comment has
/// its own small file beside it (`NoteWords.commentName`).
@MainActor @Observable
final class Clips: NSObject, AVAudioPlayerDelegate {
    /// The note whose sound bit (or comment) is playing now.
    private(set) var playingNoteID: String?
    /// Why a sound bit could not be played, in plain words ("Coming from iCloud"); nil when all is well.
    private(set) var problem: String?
    /// True while the playing sound is the note's spoken comment, not the podcast's sound bit.
    private(set) var isPlayingComment = false

    static let coming = "Coming from iCloud"

    /// Called before a sound bit plays: the podcast pauses.
    @ObservationIgnored var beforePlaying: (() -> Void)?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var then: URL?
    @ObservationIgnored private var turn = 0
    /// Which notes have a comment sound, looked up off the screen's thread (asked again after a while).
    private var withComment = Set<String>()
    @ObservationIgnored private var asked: [String: Date] = [:]

    private let store: Store
    init(store: Store) {
        self.store = store
        super.init()
    }

    // MARK: What the screens ask

    /// Where the note's sound bit lies; nil when the note has none (yet) or the folder is not known yet.
    func url(for note: Note) -> URL? {
        guard note.hasSound, let dir = store.clipsFolder else { return nil }
        return dir.appendingPathComponent(note.clipFile)
    }
    /// Where the sound of the note's spoken comment lies (whether or not there is one).
    func commentURL(for note: Note) -> URL? { store.clipsFolder?.appendingPathComponent(NoteWords.commentName(note.id)) }
    /// The note has a spoken comment whose sound is kept. (Looked up once; the first answer may be false for a moment.)
    func hasComment(_ note: Note) -> Bool {
        if withComment.contains(note.id) { return true }
        guard !Engine.isQuiet, let url = commentURL(for: note) else { return false }
        if let last = asked[note.id], Date().timeIntervalSince(last) < 20 { return false }
        asked[note.id] = Date()
        let id = note.id
        Task { if await Files.exists(url) { self.withComment.insert(id) } }
        return false
    }

    /// Where the playing sound bit is, in seconds of its file; nil while none plays. Asked again and again by the words that light up.
    var time: Double? { Engine.isQuiet ? (playingNoteID == nil ? nil : 28.5) : player?.currentTime }

    /// He tapped a word: the sound goes on (or begins) there.
    func play(_ note: Note, at time: Double) {
        if isPlaying(note), !isPlayingComment, let player { player.currentTime = min(max(0, time), player.duration); return }
        play(note, from: time)
    }
    /// Plays the note's sound bit — and after it his spoken comment, when no words could be made of that.
    func play(_ note: Note) { play(note, from: nil) }
    private func play(_ note: Note, from time: Double?) {
        guard !Engine.isQuiet else { playingNoteID = note.hasSound ? note.id : nil; return }
        let comment = note.comment == NoteWords.commentAsSound ? commentURL(for: note) : nil
        if let clip = url(for: note) { start(note.id, clip, then: comment, isComment: false, part: (time ?? note.clipPart?.from ?? 0, note.clipPart?.to)) }
        else if let comment { start(note.id, comment, then: nil, isComment: true) }
        else { stop(); problem = note.soundGoneAt != nil ? "The sound was removed after a year." : note.statusLine ?? "This note has no sound." }
    }
    /// Plays only what he said right after the press.
    func playComment(_ note: Note) {
        guard !Engine.isQuiet else { playingNoteID = note.id; isPlayingComment = true; return }
        guard let url = commentURL(for: note) else { return }
        start(note.id, url, then: nil, isComment: true)
    }
    func stop() {
        turn += 1
        player?.stop(); player = nil; then = nil
        playingNoteID = nil; isPlayingComment = false
    }
    func isPlaying(_ note: Note) -> Bool { playingNoteID == note.id }

    // MARK: Playing

    private func start(_ noteID: String, _ url: URL, then next: URL?, isComment: Bool, part: (from: Double, to: Double?) = (0, nil)) {
        stop()
        problem = nil
        let mine = turn
        playingNoteID = noteID; isPlayingComment = isComment; then = next
        Task {
            // On a device the file has not reached yet: ask iCloud for it and wait, at most a minute.
            var waited = 0
            while await !Files.isHere(url) {
                guard self.turn == mine else { return }
                if waited == 0 {
                    guard await Files.exists(url) else { self.stop(); self.problem = isComment ? "The comment's sound is not there." : "The sound is not there (yet)."; return }
                    self.problem = Clips.coming
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                }
                waited += 1
                guard waited < 60 else { self.stop(); self.problem = "Still coming from iCloud. Try again in a moment."; return }
                try? await Task.sleep(for: .seconds(1))
            }
            guard self.turn == mine else { return }
            self.problem = nil
            self.beforePlaying?()
            #if os(iOS)
            Sound.playbackNow()
            #endif
            guard let p = try? AVAudioPlayer(contentsOf: url) else { self.stop(); self.problem = "This sound could not be played."; return }
            p.delegate = self
            self.player = p
            if part.from > 0, part.from < p.duration { p.currentTime = part.from }
            guard p.play() else { self.stop(); self.problem = "This sound could not be played."; return }
            // The file holds a little more than the note: stop where the note ends.
            // Silent for half a second without having ended: a call or Siri has taken the sound, so this is over.
            let to = part.to ?? .greatestFiniteMagnitude
            var silent = 0
            while self.player === p {
                if p.currentTime >= to { p.stop(); self.ended(p); return }
                silent = p.isPlaying ? 0 : silent + 1
                if silent > 10 { self.stop(); return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func ended(_ finished: AVAudioPlayer) {
        guard finished === player else { return }
        let noteID = playingNoteID, next = then
        if let noteID, let next { start(noteID, next, then: nil, isComment: true) } else { stop() }
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.ended(player) } }
    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { Task { @MainActor in self.ended(player) } }
}
