import Foundation
import Observation
import PodcastCore

/// From a press to a finished note: cuts the sound bit out of the episode, makes the words of the sound bit and
/// of his spoken comment, and the one-line summary — all on the iPhone.
///
/// Nothing here remembers "where it was": what a note still needs is read from the note's state and the files
/// that are there (`NoteWork.next`), at every start and whenever something changes. So a note is finished
/// whatever happened in between — the app closed mid-save, the iPhone off, the episode not loaded yet.
/// Only the device a note was pressed on works on it (`mine`); "Try again" on another iPhone takes it over.
@MainActor @Observable
final class NoteMaker {
    /// Notes that are still on their way (sound being cut, words being made).
    private(set) var pending = 0

    /// What this iPhone is doing for a note right now, when that is more than the note itself can say.
    private var lines: [String: String] = [:]
    /// Why a recorded comment has no words yet, said on the note.
    private var commentLines: [String: String] = [:]
    func commentLine(for note: Note) -> String? { commentLines[note.id] }
    /// Asked by the player: are the seconds after this note's press still playing?
    @ObservationIgnored var isTailPlaying: ((Note) -> Bool)?
    /// Asked of the feeds: the show's own transcript of this episode.
    @ObservationIgnored var transcript: ((String) -> FeedTranscript?)?
    @ObservationIgnored private var mine: Set<String>
    @ObservationIgnored private var working = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var lookAgain: Task<Void, Never>?
    /// When a failed fetch of an episode was last started again, so that it is not asked for in a loop.
    @ObservationIgnored private var fetchTried: [String: Date] = [:]

    private let store: Store
    private let downloads: Downloads?
    private nonisolated static var mineURL: URL { Engine.folder("Notes").appendingPathComponent("made here.json") }
    /// True while the list of this iPhone's notes could not be read yet: it must not be saved (that would wipe it).
    @ObservationIgnored private var mineOutOfReach = false
    private func saveMine() { if !mineOutOfReach { LocalFile.write(Array(mine), to: NoteMaker.mineURL) } }
    /// What each note's cut gave, while the cut file waits to be put into the iCloud folder.
    @ObservationIgnored private var cutParts: [String: (from: Double, to: Double, length: Double)] = [:]
    /// How often a note's cut could not read the episode.
    @ObservationIgnored private var readTries: [String: Int] = [:]
    private nonisolated static var commentsFolder: URL { Engine.folder("Comments") }
    private nonisolated static var cuttingFolder: URL { Engine.folder("Cutting") }
    private nonisolated static var recordingFolder: URL { Engine.folder("Recording") }

    init(store: Store, downloads: Downloads? = nil) {
        self.store = store; self.downloads = downloads
        mine = []
        if Engine.plays {
            switch LocalFile.look([String].self, NoteMaker.mineURL) {
            case .value(let known): mine = Set(known)
            case .absent: break
            case .outOfReach:
                // The list is there but locked (a button woke the app on an iPhone not unlocked since it was
                // switched on): nothing is written over it; it is read, and joined with the new presses, when it opens.
                mineOutOfReach = true
                Task { [weak self] in
                    while let self, self.mineOutOfReach {
                        try? await Task.sleep(for: .seconds(4))
                        switch LocalFile.look([String].self, NoteMaker.mineURL) {
                        case .outOfReach: continue
                        case .value(let known): self.mineOutOfReach = false; self.mine.formUnion(known)
                        case .absent: self.mineOutOfReach = false
                        }
                        self.saveMine()
                        self.kick()
                    }
                }
            }
        }
        if Store.isSample { pending = store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.count }
        guard Engine.plays else { return }
        downloads?.onChange { [weak self] in self?.kick() }
        // What was left unfinished when the app closed.
        Task { [weak self] in
            await NoteMaker.sweep()
            self?.kick()
        }
    }

    // MARK: What the screens ask

    /// Where a note stands, in plain words: what this iPhone is doing for it right now ("Words come when the
    /// episode has loaded", "Getting the German words ready"), else the note's own `statusLine`. nil = ready.
    func line(for note: Note) -> String? { lines[note.id] ?? note.statusLine ?? (note.soundMayBeOff ? NoteWords.advertsDiffer : nil) }

    /// Tries a note again that failed or has sound only (or that another iPhone never finished).
    func retry(_ noteID: String) {
        guard Engine.plays, let note = store.data.note(noteID) else { return }
        Task {
            let clipOnDisk = await Files.isHere(self.clipURL(noteID))
            guard let fresh = self.store.data.note(noteID), let state = NoteWork.again(state: fresh.state, clipOnDisk: clipOnDisk) else { return }
            // The sound could not be cut out: his tap fetches the episode afresh, also when that was done once before.
            if CutTrouble.wantsFreshFile(fresh.state) {
                self.readTries[noteID] = nil
                self.downloads?.mayFetchAgain(note.episodeID)
                _ = self.downloads?.fetchAgainOnce(note.episodeID)
            }
            if state != fresh.state, !self.store.fillNote(noteID, { $0.setWords(state: state) }) { return }
            self.adopt(noteID)
            self.fetchTried[note.episodeID] = nil
            // A fetch that failed is asked for afresh — his tap is the "again".
            if let downloads = self.downloads, case .failed = downloads.state(of: note.episodeID), let audio = self.store.data.episodes[note.episodeID]?.audio {
                downloads.fetch(id: note.episodeID, audio: audio, auto: false)
            }
            self.kick()
        }
    }

    /// Makes the words again from the kept sound: with what Apple has made better since, with the names he has taught,
    /// and with the show's own transcript when there is one now. The old words stay until the new ones are there.
    func makeAgain(_ noteID: String) {
        guard Engine.plays, let note = store.data.note(noteID), note.hasSound, note.state != .makingWords else { return }
        guard store.fillNote(noteID, { $0.setWords(state: .makingWords) }) else { return }
        adopt(noteID)
        kick()
    }

    // MARK: What the player asks

    @ObservationIgnored var onPressed: ((String) -> Void)?
    /// What he said after the press is recorded and not yet words.
    func hasOpenComment(_ noteID: String) -> Bool {
        [NoteMaker.commentInTheMaking(noteID), NoteMaker.commentFinished(noteID)].contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// A note was pressed on this iPhone: it is this iPhone's to finish.
    func adopt(_ noteID: String) {
        guard mine.insert(noteID).inserted else { return }
        saveMine()
        count()
    }
    /// Where his spoken comment for a note is recorded to (a name that is not yet "finished") …
    static func commentInTheMaking(_ noteID: String) -> URL { recordingFolder.appendingPathComponent(noteID + ".m4a") }
    /// … and where it lies when it is whole, waiting for its words.
    static func commentFinished(_ noteID: String) -> URL { commentsFolder.appendingPathComponent(noteID + ".m4a") }

    /// Something changed (a press, a file arrived, the seconds after the press have played): look what can be done.
    func kick() {
        guard Engine.plays else { return }
        if working {
            again = true
            // Words are being made, which can take long: the sound of a new note is cut beside it.
            if inWords, sideCuts == nil {
                sideCuts = Task {
                    for id in mine.sorted() where store.data.notes[id]?.isRemoved == false { _ = await step(id, words: false) }
                    sideCuts = nil
                }
            }
            return
        }
        working = true
        Task { await self.run() }
    }

    // MARK: The work, one note at a time

    private func clipURL(_ noteID: String) -> URL? { store.clipsFolder?.appendingPathComponent(Note.clipName(noteID)) }

    /// True while words are made (only then may `sideCuts` cut).
    @ObservationIgnored private var inWords = false
    @ObservationIgnored private var sideCuts: Task<Void, Never>?

    private func run() async {
        let hold = BackgroundHold("Finishing notes")
        var waits = false
        repeat {
            inWords = false
            await sideCuts?.value
            again = false
            waits = false
            let notes = mine.compactMap { store.data.notes[$0] }.sorted { $0.pressedAt < $1.pressedAt }
            // First every sound bit is cut (quick, and then the sound is safe); the words, which take long, after.
            for words in [false, true] {
                inWords = words
                for note in notes {
                    // A new press came while words were being made: its sound is cut first.
                    if words, again { break }
                    if let now = store.data.notes[note.id], !now.isRemoved {} else {
                        // In the bin everything of it is kept: he may put it back.
                        if !words, !(store.data.notes[note.id].map { Bin.holds($0, now: Date()) } ?? false) { forget(note.id) }
                        continue
                    }
                    if await step(note.id, words: words) { waits = true }
                }
            }
            if await comments() { waits = true }
        } while again
        inWords = false
        working = false
        count()
        hold.end()
        // Waiting for the iCloud folder, an episode or a better moment: look again in a while.
        lookAgain?.cancel()
        if waits {
            lookAgain = Task { [weak self] in
                try? await Task.sleep(for: .seconds(self?.store.clipsFolder == nil ? 2 : 30))
                if !Task.isCancelled { self?.kick() }
            }
        }
    }

    /// Does what one note needs now. True when it has to wait for something that no one will announce.
    private func step(_ id: String, words: Bool) async -> Bool {
        // At most: take the sound bit in, cut, make words.
        for _ in 0..<4 {
            guard let note = store.data.notes[id], !note.isRemoved else { return false }
            guard let clip = clipURL(id) else { return true }
            let clipOnDisk = await Files.isHere(clip)
            if !clipOnDisk, note.state == .makingWords || note.state == .waitingForSound {
                // The sound bit exists but its content is still in iCloud: never cut a second one, wait for this one.
                if await Files.exists(clip) {
                    lines[id] = "The sound is coming from iCloud"
                    try? FileManager.default.startDownloadingUbiquitousItem(at: clip)
                    return true
                }
                // Words were being made again and the sound is gone everywhere: the note stays as it was.
                if !note.words.trimmed.isEmpty { giveUp(id, note.state, why: "The sound of this note is not there any more. The words stay."); return false }
            }
            let episode = downloads?.localFile(for: note.episodeID)
            switch NoteWork.next(state: note.state, clipOnDisk: clipOnDisk, tailPlaying: isTailPlaying?(note) ?? false, episodeHere: episode != nil) {
            case .nothing:
                lines[id] = nil
                if await !Files.exists(NoteMaker.commentFinished(id)) { forget(id, files: false) }
                return false
            case .waitForTail:
                lines[id] = nil
                return false            // the player says when they have played
            case .waitForEpisode:
                return waitForEpisode(note)
            case .cut:
                guard let episode else { return true }
                if words { return true }        // cutting is the first round's work, or `sideCuts`'
                lines[id] = nil
                let made = NoteMaker.cuttingFolder.appendingPathComponent(Note.clipName(id))
                var trouble: CutTrouble.Kind?
                    var cut = cutParts[id]
                    if cut != nil, await !Files.isHere(made) { cut = nil }
                    if cut == nil {
                        do { cut = try await ClipCutter.cut(episode, from: note.from - Clip.spare, to: note.to + Clip.spare, into: made); cutParts[id] = cut }
                        catch {
                            switch error as? ClipCutter.Problem {
                            case .tooShort?: trouble = .tooShort
                            case .writing?: trouble = .writing
                            case .noSound?: trouble = .noSound
                            default: trouble = .reading
                            }
                        }
                    }
                    // The loaded copy is so much shorter that what he heard is not in it.
                    if trouble == nil, let c = cut, min(note.to, c.to) - max(note.from, c.from) < 0.5 { trouble = .tooShort }
                    // The cut file is kept until it lies in the iCloud folder: a move that fails is tried again.
                    if trouble == nil { do { try await Files.moveIntoPlace(made, clip) } catch { trouble = .moving } }
                    if let trouble {
                        if trouble == .reading { readTries[id, default: 0] += 1 }
                        switch CutTrouble.answer(trouble, tries: readTries[id] ?? 1, inUse: downloads?.isPlayingNow(note.episodeID) ?? false) {
                        case .wait: return true
                        case .fetchAgain:
                            // A file that cannot be opened is fetched once more before the note gives up.
                            if downloads?.fetchAgainOnce(note.episodeID) == true { readTries[id] = nil; lines[id] = NoteWords.waitingForEpisode; return true }
                            fallthrough
                        case .fail:
                            Files.remove(made); cutParts[id] = nil
                            store.fillNote(id) { $0.setWords(state: .failed(NoteWords.cutFailed)) }
                            return false
                        }
                    }
                    guard let part = cut else { return true }
                    cutParts[id] = nil; readTries[id] = nil
                    // He heard it from the internet; the loaded copy has another length (other adverts): say so.
                    let off = Clip.lengthsDiffer(streamed: note.streamedLength ?? 0, file: part.length)
                    guard store.fillNote(id, {
                        // The file holds a little more; the note is the part he pressed for, until the words show its sentences.
                        $0.clipFrom = part.from; $0.clipTo = part.to
                        $0.from = max(note.from, part.from); $0.to = min(note.to, part.to)
                        if off { $0.soundMayBeOff = true }
                        $0.setWords(state: .makingWords, clipFile: Note.clipName(id))
                    }) else { return false }
            case .words:
                if note.state != .makingWords || note.clipFile.isEmpty {
                    // The app closed between the cut and this line: which part the file holds is worked out from its length.
                    let long = note.clipFile.isEmpty && note.clipFrom == nil ? await ClipCutter.length(clip) : 0
                    guard store.fillNote(id, {
                        if long > $0.to - $0.from + 1 { $0.clipFrom = max(0, $0.from - Clip.spare); $0.clipTo = max(0, $0.from - Clip.spare) + long }
                        $0.setWords(state: .makingWords, clipFile: Note.clipName(id))
                    }) else { return false }
                }
                guard words else { return false }       // its turn comes in the second round
                return await makeWords(note, clip: clip)
            }
        }
        return false
    }

    private func waitForEpisode(_ note: Note) -> Bool {
        let id = note.id, episodeID = note.episodeID
        guard let downloads else { return false }
        func ask() -> Bool {
            guard let audio = store.data.episodes[episodeID]?.audio, !audio.trimmed.isEmpty else {
                // Nothing knows where the episode's sound is any more.
                if store.hasReadSharedFile {
                    lines[id] = nil
                    store.fillNote(id) { $0.setWords(state: .failed("The episode is not on this iPhone, so its sound could not be kept. Play the episode again, then tap Try again.")) }
                }
                return false
            }
            fetchTried[episodeID] = Date()
            downloads.fetch(id: episodeID, audio: audio, auto: false)
            return true
        }
        switch downloads.state(of: episodeID) {
        case .loading:
            lines[id] = NoteWords.waitingForEpisode
        case .none, .here:
            guard ask() else { return false }
            lines[id] = NoteWords.waitingForEpisode
        case .failed(let why):
            // The episode was taken off the internet: waiting will not bring it.
            if why == NoteWords.episodeGone {
                lines[id] = nil
                store.fillNote(id) { $0.setWords(state: .failed(NoteWords.episodeGoneNote)) }
                return false
            }
            // Tried again every ten minutes, not in a loop. Meanwhile the note says the real reason.
            if fetchTried[episodeID].map({ Date().timeIntervalSince($0) > 600 }) ?? true { guard ask() else { return false } }
            lines[id] = NoteWords.waiting(why: why)
        }
        return true
    }

    /// True when the note has to wait (its language is still being fetched).
    private func makeWords(_ note: Note, clip: URL) async -> Bool {
        let id = note.id
        #if os(iOS)
        let show = store.data.show(note.showID)?.language ?? ""
        let languages = WordsLanguage.candidates(show: note.language.isEmpty ? show : note.language, preferred: Locale.preferredLanguages)
        let names = store.data.liveNames
        let outcome = await Words.make(from: clip, languages: languages, names: names.map(\.right)) { [weak self] language in
            Task { @MainActor in self?.lines[id] = WordsLanguage.gettingReady(language) }
        }
        lines[id] = nil
        switch outcome {
        case .later(let language):
            // Being made again: the finished note is not held up; he can ask again when Apple's words are here.
            if !note.words.trimmed.isEmpty { giveUp(id, note.state, why: "The \(WordsLanguage.name(language)) words from Apple are not here yet. Try again later."); return false }
            lines[id] = WordsLanguage.gettingReady(language)
            return true
        case .words(let heard, let language):
            if heard.isEmpty { giveUp(id, .soundOnly(NoteWords.nothingHeard)); return false }
            // The words are safe first; what comes after may take a moment.
            let words = NameFix.apply(names, to: heard)
            store.fillNote(id) { $0.setHeard(words, language: language) }
            // The show's own transcript, where it says the same: its names are spelled right.
            if let link = transcript?(note.episodeID), let theirs = await ShowTranscript.words(link, heard: words) {
                store.fillNote(id) { $0.setHeard(theirs, language: language, fromShow: true) }
            }
            guard let made = store.data.note(id) else { return false }
            let summary = await Words.summary(of: made.words, language: language)
            store.fillNote(id) { $0.setWords(state: .ready, summary: summary) }
        case .cannot(let language): giveUp(id, .soundOnly(WordsLanguage.cannot(language, device: Device.word)))
        case .speechOff: giveUp(id, .soundOnly(NoteWords.speechOff))
        case .failed: giveUp(id, .failed(NoteWords.wordsFailed))
        }
        return false
        #else
        lines[id] = nil
        return false
        #endif
    }

    /// No words. A note that has words already (they were being made again) simply keeps them.
    private func giveUp(_ id: String, _ state: Note.State, why: String = "No new words. The old ones stay.") {
        lines[id] = nil
        let had = !(store.data.note(id)?.words.trimmed.isEmpty ?? true)
        store.fillNote(id) { $0.setWords(state: had ? .ready : state) }
        if had { store.say(why) }
    }

    /// His spoken comments that are recorded but have no words yet. True when one has to wait.
    private func comments() async -> Bool {
        #if os(iOS)
        let folder = NoteMaker.commentsFolder
        let files = await Task.detached { ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "m4a" } }.value
        var waits = false
        for file in files {
            let id = file.deletingPathExtension().lastPathComponent
            guard let note = store.data.notes[id] else {
                // The notes are not read yet (also: this iPhone's own copy is still locked) — the comment waits.
                // Only when everything is read and the note is truly gone, its comment goes too.
                if store.hasReadSharedFile, !store.ownCopyOutOfReach { Files.remove(file) } else { waits = true }
                continue
            }
            if note.isRemoved { if !Bin.holds(note, now: Date()) { Files.remove(file) }; continue }
            guard let folder = store.clipsFolder else { waits = true; continue }
            // A voice was heard in it, so it is never thrown away: no words in any language = kept as sound.
            var text = NoteWords.commentAsSound
            // After a day it no longer waits for a language pack: the best hearing, or the sound alone.
            let patient = Date().timeIntervalSince(note.pressedAt) < 86_400
            switch await Words.best(from: file, languages: WordsLanguage.candidates(show: "", preferred: Locale.preferredLanguages), names: store.data.liveNames.map(\.right), patient: patient) {
            case .words(let said, _): if !said.isEmpty { text = NameFix.apply(store.data.liveNames, to: said).map(\.text).joined(separator: " ") }
            case .later(let language): commentLines[id] = "Your comment waits for the \(WordsLanguage.name(language)) words from Apple"; waits = true; continue
            default: break
            }
            commentLines[id] = nil
            guard store.fillNote(id, { $0.setWords(state: $0.state, comment: text) }) else { continue }
            // The sound of the comment is kept beside the note's sound bit, for every device.
            do { try await Files.moveIntoPlace(file, folder.appendingPathComponent(NoteWords.commentName(id))) } catch { waits = true }
        }
        return waits
        #else
        return false
        #endif
    }

    /// The note is finished (or removed): this iPhone has nothing more to do for it.
    private func forget(_ id: String, files: Bool = true) {
        lines[id] = nil
        if files {
            Files.remove(NoteMaker.commentFinished(id))
            Files.remove(NoteMaker.cuttingFolder.appendingPathComponent(Note.clipName(id)))
        }
        cutParts[id] = nil; readTries[id] = nil
        if mine.remove(id) != nil { saveMine() }
    }

    private func count() {
        let n = mine.compactMap { store.data.notes[$0] }.filter { !$0.isRemoved && ($0.state == .waitingForSound || $0.state == .makingWords) }.count
        if pending != n { pending = n }
    }

    /// Half-written files from a start that was cut short: a comment that was still being recorded, a sound bit
    /// that was still being cut. (A whole comment and every finished sound bit are untouched.)
    private nonisolated static func sweep() async {
        await Task.detached(priority: .utility) {
            let fm = FileManager.default
            for f in (try? fm.contentsOfDirectory(at: recordingFolder, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: f) }
            for f in (try? fm.contentsOfDirectory(at: cuttingFolder, includingPropertiesForKeys: nil)) ?? [] { try? fm.removeItem(at: f) }
        }.value
    }
}
