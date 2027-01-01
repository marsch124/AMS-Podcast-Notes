import Foundation

// The small rules of the app, each with one data test. No disk, no screens.

public extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The part of an episode a press keeps.
public enum Clip {
    /// Pressed at `t` (seconds of the EPISODE, so the listening speed does not matter): from `before` seconds
    /// earlier to `after` seconds later, never before the start, never past the end (`duration` 0 = not known).
    public static func window(pressedAt t: Double, before: Double, after: Double, duration: Double) -> (from: Double, to: Double) {
        let end = duration > 0 ? duration : Double.greatestFiniteMagnitude
        let at = min(max(0, t), end)
        return (max(0, at - max(0, before)), min(end, at + max(0, after)))
    }
}

/// A time in an episode as text: "0:07", "23:41", "1:02:03".
public enum TimeText {
    public static func text(_ seconds: Double) -> String {
        let s = Int(min(1e9, max(0, seconds.isFinite ? seconds : 0)).rounded(.down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
    /// How long something is, in words: "45 sec", "12 min", "1 h 5 min".
    public static func length(_ seconds: Double) -> String {
        let s = Int(min(1e9, max(0, seconds.isFinite ? seconds : 0)).rounded())
        if s < 60 { return "\(s) sec" }
        let m = Int((Double(s) / 60).rounded())
        return m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }
}

/// A day as people write it: "12 Dec 2026". English, the same on every device.
public enum DayText {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static func short(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(c.day ?? 0) \(months[max(1, min(12, c.month ?? 1)) - 1]) \(c.year ?? 0)"
    }
}

/// The notes of one episode.
public struct EpisodeNotes: Equatable, Identifiable, Sendable {
    /// The episode's id (`EpisodeMark.id`).
    public var id: String
    public var showID: String
    public var showTitle: String
    public var episodeTitle: String
    public var episodeDate: Date?
    /// In the order they come in the episode.
    public var notes: [Note]
    public var newestPress: Date { notes.map(\.pressedAt).max() ?? .distantPast }
}

public enum NoteGroups {
    /// Grouped by episode: the episode with the newest note first; inside, by the time in the episode.
    public static func byEpisode(_ notes: [Note]) -> [EpisodeNotes] {
        var groups: [String: EpisodeNotes] = [:]
        for n in notes where !n.isRemoved {
            groups[n.episodeID, default: EpisodeNotes(id: n.episodeID, showID: n.showID, showTitle: n.showTitle, episodeTitle: n.episodeTitle, episodeDate: n.episodeDate, notes: [])].notes.append(n)
        }
        return groups.values.map { g in
            var g = g
            g.notes.sort { ($0.from, $0.pressedAt, $0.id) < ($1.from, $1.pressedAt, $1.id) }
            return g
        }.sorted { ($0.newestPress, $0.id) > ($1.newestPress, $1.id) }
    }
}

/// Where the search looks.
public enum SearchPlace: String, CaseIterable, Sendable {
    case everything
    /// What he said right after the press and what he wrote himself.
    case comments
    /// The episodes of all his shows, not the notes.
    case episodes
    public var title: String { switch self { case .everything: "Everything"; case .comments: "My comments"; case .episodes: "Episodes" } }
}

public enum NoteSearch {
    /// Small letters, no accents: "Smörgås" is found by "smorgas".
    public static func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en")) }
    /// Every word typed must be somewhere in the note: its words, summary, spoken comment, his own words, show or episode.
    public static func matches(_ note: Note, _ query: String, in place: SearchPlace = .everything) -> Bool {
        let wanted = plain(query).split(whereSeparator: \.isWhitespace)
        guard !wanted.isEmpty else { return true }
        let parts = place == .comments ? [note.comment, note.ownWords] : [note.title, note.shownWords, note.shownSummary, note.comment, note.ownWords, note.showTitle, note.episodeTitle]
        let hay = plain(parts.joined(separator: "\n"))
        return wanted.allSatisfy { hay.contains($0) }
    }
    public static func filter(_ notes: [Note], _ query: String, in place: SearchPlace = .everything) -> [Note] { notes.filter { !$0.isRemoved && matches($0, query, in: place) } }
}

public enum Summary {
    /// When no summary can be made on the device: the first sentence of the words, at most `limit` letters.
    public static func firstSentence(_ words: String, limit: Int = 120) -> String {
        let text = words.split(whereSeparator: \.isNewline).joined(separator: " ").trimmed
        guard !text.isEmpty else { return "" }
        var end = text.endIndex
        var i = text.startIndex
        while i < text.endIndex {
            let next = text.index(after: i)
            // The end of a sentence: . ! or ? with a space (or nothing) after it, and not right after a single letter or a number ("e.g.", "3.5").
            if ".!?".contains(text[i]), next == text.endIndex || text[next].isWhitespace {
                let word = text[..<i].split(whereSeparator: \.isWhitespace).last ?? ""
                if text[i] != "." || !(word.count <= 1 || word.contains(".")) { end = next; break }
            }
            i = next
        }
        let sentence = String(text[..<end]).trimmed
        guard sentence.count > limit else { return sentence }
        let cut = sentence.prefix(limit)
        let whole = cut.lastIndex(where: \.isWhitespace).map { cut[..<$0] } ?? cut
        return whole.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + "…"
    }
}

public extension Note {
    /// Where the note stands, in plain words; nil when it is simply ready. Never silent.
    var statusLine: String? {
        switch state {
        case .waitingForSound: "Keeping the sound …"
        case .makingWords: "Making the words …"
        case .ready: nil
        case .soundOnly(let why): why.trimmed.isEmpty ? "Sound kept. Words cannot be made on this iPhone." : why
        case .failed(let why): why.trimmed.isEmpty ? "It did not work. Tap Try again." : why
        }
    }
    /// "23:41 – 24:26".
    var timeText: String { TimeText.text(from) + " – " + TimeText.text(to) }
    /// The one line a list shows: the summary, else the first sentence, else his own words or comment, else what state it is in.
    var headline: String {
        for t in [title, shownSummary, Summary.firstSentence(shownWords), Summary.firstSentence(ownWords), Summary.firstSentence(comment)] where !t.trimmed.isEmpty { return t.trimmed }
        return statusLine ?? "Sound only"
    }
    /// The link that opens this note in the app.
    var link: String { "amspodcastnotes://note/" + id }
}

/// What leaves the app for a note: copied, shared, or sent to PARAGON.
public enum ShareText {
    public static func text(_ n: Note, calendar: Calendar = .current) -> String {
        var lines = body(n)
        let from = source(n, calendar: calendar)
        lines.append((from.isEmpty ? "" : from + ", ") + "at " + TimeText.text(n.from))
        return lines.joined(separator: "\n")
    }
    /// "Show — Episode (12 Dec 2026)".
    static func source(_ n: Note, calendar: Calendar) -> String {
        let source = [n.showTitle.trimmed, n.episodeTitle.trimmed].filter { !$0.isEmpty }.joined(separator: " — ")
        return source + (n.episodeDate.map { " (" + DayText.short($0, calendar: calendar) + ")" } ?? "")
    }
    /// Several notes as one text: each episode once as a heading, its notes under it in the order of the episode.
    public static func many(_ notes: [Note], links: Bool = false, calendar: Calendar = .current) -> String {
        guard notes.count > 1 else { return notes.first.map { links ? paragonText($0, calendar: calendar) : text($0, calendar: calendar) } ?? "" }
        return NoteGroups.byEpisode(notes).map { g in
            ([source(g.notes[0], calendar: calendar)] + g.notes.map { n in
                (["At " + TimeText.text(n.from)] + body(n) + (links ? [n.link] : [])).joined(separator: "\n")
            }).joined(separator: "\n\n")
        }.joined(separator: "\n\n\n")
    }
    private static func body(_ n: Note) -> [String] {
        var lines: [String] = []
        let words = n.shownWords.trimmed, summary = n.shownSummary.trimmed
        if !n.title.trimmed.isEmpty { lines.append(n.title.trimmed) }
        if !summary.isEmpty, summary != words { lines.append(summary) }
        if !words.isEmpty { lines.append("“" + words + "”") }
        if !n.comment.trimmed.isEmpty { lines.append("Said right after: " + n.comment.trimmed) }
        if !n.ownWords.trimmed.isEmpty { lines.append("My words: " + n.ownWords.trimmed) }
        return lines
    }
    /// For PARAGON: the same, with the link back to the note.
    public static func paragonText(_ n: Note, calendar: Calendar = .current) -> String { text(n, calendar: calendar) + "\n" + n.link }
}

public enum Paragon {
    /// PARAGON's capture link with the text percent-encoded (only letters, digits and - . _ ~ stay as they are).
    public static func captureLink(_ text: String) -> String {
        let ok = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return "amspara://capture?text=" + (text.addingPercentEncoding(withAllowedCharacters: ok) ?? "")
    }
    /// The note id in `amspodcastnotes://note/<id>`; nil for any other link.
    public static func noteID(fromLink link: String) -> String? {
        let prefix = "amspodcastnotes://note/"
        guard link.lowercased().hasPrefix(prefix) else { return nil }
        let id = String(link.dropFirst(prefix.count)).split(separator: "?").first.map(String.init) ?? ""
        return id.isEmpty ? nil : id.removingPercentEncoding ?? id
    }
}
