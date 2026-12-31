import Foundation

// The engine's small rules: when a spoken comment is over, what a note still needs, which press counts,
// which language the words are made in, which episodes are fetched by themselves. No disk, no sound, no screens.

/// How loud a piece of sound is.
public enum Loudness {
    /// The level of a buffer of samples (−1 … 1) in dB below full: 0 = as loud as it gets, −120 = nothing.
    public static func level(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return -120 }
        var sum = 0.0
        for s in samples { sum += Double(s) * Double(s) }
        let rms = (sum / Double(samples.count)).squareRoot()
        return rms > 0.000_001 ? max(-120, 20 * log10(rms)) : -120
    }
}

/// Listens for the end of his spoken comment. Fed with the microphone's level many times a second, it says when
/// to stop: about 2 s after he stopped speaking, after about 3 s when he says nothing, at most after 30 s.
///  • "Speaking" is measured against the noise around him: the quietest level of the last moments, which follows
///    a drop at once and creeps up slowly. A steady noise (wind, traffic, the car) is never a voice, however loud.
///  • A voice lasts: three loud readings in a row. One loud reading between quiet ones is a gust, not a word.
///  • He may speak at once, before anything quiet was heard — then his own voice is taken for the noise at first.
///    So the loudest level that lasted is remembered from the very start; when it later gets 10 dB quieter than
///    that, a voice it was. In doubt the sound is kept, never thrown away.
///  • The first 0.4 s (the microphone waking up) and dead readings (−90 dB and below) say nothing about the noise.
public struct CommentListener: Equatable, Sendable {
    public enum Verdict: Equatable, Sendable {
        case carryOn
        /// `heard`: a voice was in it (otherwise the recording is thrown away).
        case stop(heard: Bool)
    }
    /// Seconds of quiet after speech that end the comment.
    public var quietToStop = 2.0
    /// Seconds to wait for the first word.
    public var waitForFirstWord = 3.0
    public var longest = 30.0
    /// A voice is at least this many dB above the noise …
    public var margin = 10.0
    /// … and never quieter than this (dB below full).
    public var faintest = -50.0
    /// After a voice: only sound within this many dB of that voice is still him; the murmur of a room or a street is not.
    public var nearVoice = 15.0
    /// How fast the remembered voice fades, in dB a second.
    public var fade = 3.0
    /// The microphone's first moments are not measured.
    public var settle = 0.4
    /// Readings at or below this are no sound at all (a microphone that is not running yet).
    public var dead = -90.0
    /// How fast the noise level may creep up, in dB a second.
    public var rise = 0.5
    /// How many loud readings in a row make a voice.
    public var inARow = 3

    public private(set) var elapsed = 0.0
    public private(set) var heard = false
    private var quietFor = 0.0
    private var floor: Double?
    /// The last live readings, newest last (at most `inARow`).
    private var last: [Double] = []
    /// The loudest level that lasted `inARow` readings, from the very start.
    private var loudest = -160.0

    public init() {}

    /// One reading of the microphone: its level in dB below full, and how many seconds it stands for.
    public mutating func hear(level: Double, for seconds: Double) -> Verdict {
        let level = level.isFinite ? min(0, max(-160, level)) : -160
        let seconds = max(0, seconds)
        elapsed += seconds
        var isVoice = false, isLoud = false
        if level > dead {
            last.append(level)
            if last.count > inARow { last.removeFirst() }
            // What the last readings all reached: a single loud one does not count.
            let lasting = last.count >= inARow ? (last.min() ?? level) : -160
            // The remembered voice fades, so one bump or a loud first word does not set the bar for the whole comment.
            loudest = max(loudest - fade * seconds, lasting)
            if elapsed > settle {
                if let f = floor {
                    let enough = max(faintest, f + margin, heard ? loudest - nearVoice : -160)
                    isVoice = lasting >= enough
                    isLoud = level >= enough
                    floor = min(level, f + rise * seconds)
                } else { floor = level }
                // He spoke before the noise was known, and now it is that much quieter: that was a voice.
                if !heard, !isVoice, let f = floor, loudest >= faintest, f <= loudest - margin { heard = true; quietFor = 0 }
            }
        } else { last = [] }
        // A loud reading that is not (yet) a voice does not count as quiet either: it may be his next word starting.
        if isVoice { heard = true; quietFor = 0 } else if !isLoud { quietFor += seconds }
        if elapsed >= longest { return .stop(heard: heard) }
        if heard { return quietFor >= quietToStop ? .stop(heard: true) : .carryOn }
        return elapsed >= waitForFirstWord ? .stop(heard: false) : .carryOn
    }
}

/// What a press is, seen from the one before it.
public enum Press {
    /// So long after a press the next one belongs to the same note.
    public static let gap = 5.0
    /// Quicker than any second press by hand: a watch or headset that sent the button twice.
    public static let echo = 0.8
    /// How much a second press adds, and how long a note can get that way (seconds).
    public static let further = 30.0, longest = 240.0
    public enum Kind: Equatable, Sendable { case new, echo, further }
    public static func kind(last: Date?, now: Date) -> Kind {
        guard let last else { return .new }
        let since = now.timeIntervalSince(last)
        return since < 0 || since >= gap ? .new : since < echo ? .echo : .further
    }

    /// The two buttons headphones, a watch and a car have besides play and pause.
    public enum Button: Equatable, Sendable {
        /// "Next track": AirPods double press, the watch's skip button.
        case next
        /// "Previous track": AirPods triple press, the watch's back button.
        case previous
    }
    public static func keeps(_ button: Button, doubleKeeps: Bool) -> Bool { (button == .next) == doubleKeeps }
}

public extension Press {
    /// How long after a pause a button outside the app (headphones, watch, Lock Screen, Siri) still keeps a note.
    static let pausedFor = 300.0
    /// A press from outside the app only counts while the podcast plays or was paused a moment ago; an episode
    /// left paused since yesterday is "Nothing is playing". The big button in the app always counts.
    static func mayKeep(fromOutside: Bool, playing: Bool, pausedAt: Date?, now: Date) -> Bool {
        guard fromOutside, !playing else { return true }
        guard let pausedAt else { return false }
        let since = now.timeIntervalSince(pausedAt)
        return since >= 0 && since <= pausedFor
    }
    /// The episode ended a moment ago and the next one has only just begun: the press was meant for the end of
    /// the one before.
    static func isForEnded(endedAt: Date?, now: Date, positionInNext: Double, within seconds: Double = 15) -> Bool {
        guard let endedAt else { return false }
        let since = now.timeIntervalSince(endedAt)
        return since >= 0 && since <= seconds && positionInNext <= seconds
    }
}

public extension Clip {
    /// So much more is cut at both ends, to find where the sentences begin and end.
    static let spare = 15.0
    /// The loaded file is not as long as what was playing from the internet (other adverts were put in): the
    /// kept part may be a little off.
    static func lengthsDiffer(streamed: Double, file: Double, by seconds: Double = 2) -> Bool {
        streamed > 0 && file > 0 && abs(streamed - file) > seconds
    }
}

public extension Note {
    private static let streamedKey = "streamedLength", offKey = "soundMayBeOff"
    /// How long the episode was as it played from the internet when he pressed; nil when it played from its file.
    var streamedLength: Double? {
        get { if case .number(let n)? = extra[Note.streamedKey] { return n }; return nil }
        set { extra[Note.streamedKey] = newValue.map { .number($0) } }
    }
    /// The loaded copy of the episode had another length than the one he heard.
    var soundMayBeOff: Bool {
        get { extra[Note.offKey] == .bool(true) }
        set { extra[Note.offKey] = newValue ? .bool(true) : nil }
    }
}

/// Is what came down an episode's sound at all?
public enum DownloadCheck {
    public static let smallest = 20_000
    /// A page of text (an error page, a sign-in page) or a file of a few bytes is not an episode.
    public static func isSound(kind: String?, bytes: Int) -> Bool {
        let k = (kind ?? "").lowercased()
        if k.hasPrefix("text/") || k.contains("html") || k.contains("json") || k.contains("xml") { return false }
        return bytes >= smallest
    }
}

/// What a note still needs, read from its state and the files that are there. Asked again at every start, so a
/// note is finished whatever happened in between (the app closed, the iPhone off, the episode not loaded).
/// The sound bit could not be made: what now? The rule is never to throw an episode's file away for a trouble
/// that may pass by itself.
public enum CutTrouble: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// The episode's file has no sound in it.
        case noSound
        /// The episode's file could not be read (it may be busy, or the iPhone locked: that passes).
        case reading
        /// The press was too close to the end, or the sound bit could not be written.
        case tooShort, writing
        /// The sound bit is cut, but could not be put into the iCloud folder.
        case moving
    }
    public enum Answer: Equatable, Sendable {
        /// Leave everything as it is and try again in a while.
        case wait
        /// The episode's file is broken: fetch it once more.
        case fetchAgain
        /// The note says that it failed, and waits for "Try again".
        case fail
    }
    /// How often a file that could not be read is tried before it counts as broken.
    public static let readTries = 3

    /// `tries`: how often this note's cut has failed like this, this one included. `inUse`: the episode is in the
    /// player right now — a file that plays is not broken, and is never taken away.
    public static func answer(_ kind: Kind, tries: Int, inUse: Bool) -> Answer {
        switch kind {
        case .moving: return .wait
        case .tooShort, .writing: return .fail
        case .reading: return tries < readTries || inUse ? .wait : .fetchAgain
        case .noSound: return inUse ? .wait : .fetchAgain
        }
    }
    /// "Try again" on a note whose sound could not be cut out: the episode is fetched afresh, also when it was
    /// fetched again once before.
    public static func wantsFreshFile(_ state: Note.State) -> Bool { state == .failed(NoteWords.cutFailed) }
}

public enum NoteWork: Equatable, Sendable {
    /// Finished, or it says why not and waits for "Try again".
    case nothing
    /// The seconds after the press are still playing.
    case waitForTail
    /// The episode's audio file is not on this iPhone yet.
    case waitForEpisode
    /// Cut the sound bit out of the episode.
    case cut
    /// The sound bit is there: make the words.
    case words

    public static func next(state: Note.State, clipOnDisk: Bool, tailPlaying: Bool, episodeHere: Bool) -> NoteWork {
        switch state {
        case .ready, .soundOnly, .failed: return .nothing
        case .waitingForSound:
            if clipOnDisk { return .words }
            if tailPlaying { return .waitForTail }
            return episodeHere ? .cut : .waitForEpisode
        case .makingWords:
            if clipOnDisk { return .words }
            return episodeHere ? .cut : .waitForEpisode
        }
    }
    /// What "Try again" sets a note back to; nil when there is nothing to try again.
    public static func again(state: Note.State, clipOnDisk: Bool) -> Note.State? {
        switch state {
        case .ready: return nil
        case .waitingForSound, .makingWords: return state
        case .soundOnly, .failed: return clipOnDisk ? .makingWords : .waitingForSound
        }
    }
}

/// The language the words are made in.
public enum WordsLanguage {
    /// The languages he listens in, tried when a show names none.
    public static let his = ["en", "sv", "de"]
    private static let regions = ["en": "en-US", "sv": "sv-SE", "de": "de-DE", "fr": "fr-FR", "es": "es-ES", "it": "it-IT", "da": "da-DK", "nb": "nb-NO", "no": "nb-NO", "fi": "fi-FI", "nl": "nl-NL"]

    /// "sv_se" → "sv-SE", "EN" → "en"; empty for something that is no language code ("English").
    public static func tidy(_ language: String) -> String {
        let parts = language.trimmed.split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        guard let first = parts.first, (2...3).contains(first.count), first.allSatisfy(\.isLetter) else { return "" }
        guard parts.count > 1, let last = parts.last, (2...3).contains(last.count) else { return first.lowercased() }
        return first.lowercased() + "-" + last.uppercased()
    }
    /// "sv-SE" → "sv".
    public static func code(_ language: String) -> String { tidy(language).split(separator: "-").first.map(String.init) ?? "" }

    /// In which languages to try, best first. A show that names its language: that one only. Otherwise the
    /// languages the device is set to, then his three.
    public static func candidates(show: String, preferred: [String], fallback: [String] = his) -> [String] {
        let named = tidy(show)
        if !named.isEmpty { return [named] }
        var seen = Set<String>(), out: [String] = []
        for l in preferred.map(tidy) + fallback where !l.isEmpty && seen.insert(code(l)).inserted { out.append(l) }
        return out
    }
    /// A full name for the speech engine: "sv" → "sv-SE"; one that has a region stays.
    public static func locale(_ language: String) -> String {
        let t = tidy(language)
        return t.contains("-") ? t : regions[t] ?? t
    }
    /// "Swedish", in English (the app's language).
    public static func name(_ language: String) -> String {
        let c = code(language)
        guard !c.isEmpty, let n = Locale(identifier: "en").localizedString(forLanguageCode: c), !n.isEmpty else { return "These" }
        return n
    }
    /// One sound heard in several languages: which hearing to believe. Empty hearings are out; then the one the
    /// engine itself was surest of (0 … 1; an engine that does not say counts as half sure); the earlier on a tie.
    /// nil when every hearing is empty.
    public static func best(_ hearings: [(text: String, confidence: Double?)]) -> Int? {
        var pick: Int?, top = -1.0
        for (i, h) in hearings.enumerated() where !h.text.trimmed.isEmpty {
            let sure = min(1, max(0, h.confidence ?? 0.5))
            if sure > top { top = sure; pick = i }
        }
        return pick
    }
    /// The plain sentence on a note whose words cannot be made.
    public static func cannot(_ language: String, device: String = "iPhone") -> String {
        "Sound kept. \(name(language)) words cannot be made on this \(device)."
    }
    /// While the language's pack is fetched from Apple.
    public static func gettingReady(_ language: String) -> String { "Getting the \(name(language)) words ready" }
}

/// Which episodes come onto the iPhone by themselves.
public enum AutoDownloads {
    /// The newest `count` episodes he has not played. Of the episodes that were already out when he added the
    /// show only the very newest counts — adding 28 shows must not fetch 84 old episodes.
    public static func wanted(_ newestFirst: [FeedEpisode], played: Set<String>, addedAt: Date, count: Int) -> [FeedEpisode] {
        guard count > 0 else { return [] }
        var out: [FeedEpisode] = []
        for (i, e) in newestFirst.enumerated() {
            if out.count >= count || i >= count { break }
            let isNew = e.date.map { $0 > addedAt } ?? false
            if (i == 0 || isNew) && !played.contains(e.id) { out.append(e) }
        }
        return out
    }
    /// A played episode's file goes a day after he finished it.
    public static func isDone(played: Bool, lastPlayedAt: Date?, now: Date, keepFor: Double = 86_400) -> Bool {
        guard played else { return false }
        guard let at = lastPlayedAt else { return true }
        return now.timeIntervalSince(at) >= keepFor
    }
}

/// How often the feeds are read by themselves.
public enum Refresh {
    public static let every = 3.0 * 3600
    public static func isDue(last: Date?, now: Date, every seconds: Double = every) -> Bool {
        guard let last else { return true }
        let since = now.timeIntervalSince(last)
        return since < 0 || since >= seconds
    }
}

public extension Summary {
    /// A line the iPhone's own model wrote is only taken when it is one line, shorter than the words, and made of
    /// the words it sums up (it must shorten, never add). nil = use the first sentence instead.
    static func checked(_ line: String, from words: String, limit: Int = 200) -> String? {
        var t = line.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmed ?? ""
        for q in ["\"", "“", "”", "„", "«", "»"] { if t.hasPrefix(q) { t.removeFirst() }; if t.hasSuffix(q) { t.removeLast() } }
        t = t.trimmed
        guard !t.isEmpty, t.count <= limit, t.count < words.trimmed.count else { return nil }
        func bits(_ s: String) -> [String] {
            NoteSearch.plain(s).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count >= 4 }
        }
        let source = Set(bits(words)), mine = bits(t)
        guard !mine.isEmpty else { return t }
        let known = mine.filter { w in source.contains(w) || source.contains { $0.hasPrefix(w.prefix(4)) } }.count
        return Double(known) / Double(mine.count) >= 0.7 ? t : nil
    }
}

/// Words the engine writes on a note, in one place so that the screens can tell them apart.
public enum NoteWords {
    /// His spoken comment could not be turned into words; its sound is kept.
    public static let commentAsSound = "Your comment is kept as sound. Words cannot be made from it on this iPhone."
    /// Written once, on the first note it happens to.
    public static let microphoneOff = "No spoken comment: the microphone is switched off for Podcast Notes in the iPhone's Settings."
    public static let waitingForEpisode = "Words come when the episode has loaded"
    /// A waiting note says why it waits ("No internet", the storage is full).
    public static func waiting(why: String) -> String {
        var w = why.trimmed
        while w.hasSuffix(".") { w.removeLast() }
        return w.isEmpty ? waitingForEpisode : w + ". " + waitingForEpisode + "."
    }
    public static let episodeGone = "This episode is not there any more."
    public static let episodeGoneNote = "The episode is not there any more, so its sound could not be kept."
    public static let noSoundFile = "This episode could not be loaded: its address gave no sound file."
    public static let storageFull = "This episode could not be kept: the iPhone's storage may be full."
    public static let lockedNoRecording = "The iPhone does not record while it is locked. Add your own words here."
    public static let advertsDiffer = "Adverts differ in the loaded copy: this bit may be a little off"
    public static let nothingHeard = "Sound kept. No words were heard in it."
    public static let speechOff = "Sound kept. Speech recognition is switched off for Podcast Notes in the iPhone's Settings."
    public static let cutFailed = "The sound could not be cut out of the episode. Tap Try again."
    public static let wordsFailed = "The words could not be made. Tap Try again."
    /// The name of a note's comment sound in `Clips/`.
    public static func commentName(_ noteID: String) -> String { noteID + "-comment.m4a" }
}
