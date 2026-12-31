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
/// "Speaking" is measured against the quietest moment heard so far, so that a steady noise (wind, the car) is
/// not taken for a voice.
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
    /// A voice is at least this many dB above the quietest moment …
    public var margin = 10.0
    /// … and never quieter than this (dB below full).
    public var faintest = -50.0
    /// Louder than this counts as a voice even with nothing quiet to compare it with (he spoke at once).
    public var surelyVoice = -22.0

    public private(set) var elapsed = 0.0
    public private(set) var heard = false
    private var quietFor = 0.0
    private var floor = 0.0
    private var loudest = -120.0
    private var hasFloor = false

    public init() {}

    /// One reading of the microphone: its level in dB below full, and how many seconds it stands for.
    public mutating func hear(level: Double, for seconds: Double) -> Verdict {
        let level = level.isFinite ? min(0, max(-120, level)) : -120
        elapsed += max(0, seconds)
        if !hasFloor || level < floor { floor = level; hasFloor = true }
        loudest = max(loudest, level)
        let isVoice = level >= faintest && (level >= floor + margin || level >= surelyVoice)
        if isVoice { heard = true; quietFor = 0 } else { quietFor += max(0, seconds) }
        if elapsed >= longest { return .stop(heard: heard) }
        if heard { return quietFor >= quietToStop ? .stop(heard: true) : .carryOn }
        return elapsed >= waitForFirstWord ? .stop(heard: false) : .carryOn
    }
}

/// Two presses close together are one note (a double press by mistake, a watch that sends the button twice).
public enum Press {
    public static let gap = 5.0
    public static func isNew(last: Date?, now: Date, within seconds: Double = gap) -> Bool {
        guard let last else { return true }
        let since = now.timeIntervalSince(last)
        return since < 0 || since >= seconds
    }
}

/// What a note still needs, read from its state and the files that are there. Asked again at every start, so a
/// note is finished whatever happened in between (the app closed, the iPhone off, the episode not loaded).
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
    public static let nothingHeard = "Sound kept. No words were heard in it."
    public static let speechOff = "Sound kept. Speech recognition is switched off for Podcast Notes in the iPhone's Settings."
    public static let cutFailed = "The sound could not be cut out of the episode. Tap Try again."
    public static let wordsFailed = "The words could not be made. Tap Try again."
    /// The name of a note's comment sound in `Clips/`.
    public static func commentName(_ noteID: String) -> String { noteID + "-comment.m4a" }
}
