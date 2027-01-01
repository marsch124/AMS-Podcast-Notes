import Foundation

// The short lines the screens show, as rules with one data test each (DisplayTests). No disk, no screens.

public extension DayText {
    /// "12 Dec"; with its year when that is not this year: "12 Dec 2025".
    static func brief(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let full = short(date, calendar: calendar)
        guard calendar.component(.year, from: date) == calendar.component(.year, from: now), let cut = full.lastIndex(of: " ") else { return full }
        return String(full[..<cut])
    }
}

/// The player's small lines.
public enum ListenText {
    /// What is left of the episode: "−34:05". Empty while the length is not known.
    public static func remaining(position: Double, duration: Double) -> String {
        duration > 0 ? "−" + TimeText.text(max(0, duration - position)) : ""
    }
    /// "2 notes kept"; nothing while none is kept.
    public static func kept(_ n: Int) -> String { n <= 0 ? "" : n == 1 ? "1 note kept" : "\(n) notes kept" }
    /// The main button says what a press keeps: "Keep the last half minute".
    public static func keepButton(secondsBefore: Double) -> String {
        "Keep " + last(secondsBefore)
    }
    /// After a second press: "Kept the last minute".
    public static func kept(last seconds: Double) -> String { "Kept " + last(seconds) }
    private static func last(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s == 30 ? "the last half minute" : s == 60 ? "the last minute" : s % 60 == 0 && s > 0 ? "the last \(s / 60) minutes" : "the last \(s) seconds"
    }
    /// A speed as he reads it: "1", "1.2", "2.5".
    public static func speed(_ s: Double) -> String {
        let v = (s * 10).rounded() / 10
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
    /// The sleep timer: "Sleep off", or the minutes left, rounded up: "Sleep 30 min".
    public static func sleep(endsAt: Date?, now: Date) -> String {
        guard let endsAt, endsAt > now else { return "Sleep off" }
        return "Sleep \(max(1, Int((endsAt.timeIntervalSince(now) / 60).rounded(.up)))) min"
    }
}

public extension Note {
    /// The line a list shows for the note itself: the summary, else the first sentence of the words, of his own
    /// words, of his spoken comment. nil when there is none of these yet (the list then shows only the state).
    var firstLine: String? {
        for t in [title, shownSummary, Summary.firstSentence(shownWords), Summary.firstSentence(ownWords), Summary.firstSentence(comment)] where !t.trimmed.isEmpty { return t.trimmed }
        return nil
    }
    /// "22:41 to 23:26".
    var span: String { TimeText.text(from) + " to " + TimeText.text(to) }
}

/// The grey line under a show: "3 new · last 12 Dec".
public enum ShowLine {
    /// New = came out after the show was added, and not played or started yet.
    public static func newCount(_ episodes: [FeedEpisode], addedAt: Date, playedUpTo: Date? = nil, mark: (String) -> EpisodeMark?) -> Int {
        episodes.filter { e in
            guard let d = e.date, d > addedAt else { return false }
            guard let m = mark(e.id) else { return playedUpTo.map { d > $0 } ?? true }
            return !m.played && m.position <= 0
        }.count
    }
    public static func text(new: Int, last: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let last else { return new > 0 ? "\(new) new" : "No episodes yet" }
        let day = "last " + DayText.brief(last, now: now, calendar: calendar)
        return new > 0 ? "\(new) new · " + day : day
    }
}

/// The grey line under an episode: "12 Dec · 58 min", and what is left of one he started: "12 Dec · 58 min · 23 min left".
public enum EpisodeLine {
    public static func text(date: Date?, duration: Double, position: Double = 0, played: Bool = false, now: Date = Date(), calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if let date { parts.append(DayText.brief(date, now: now, calendar: calendar)) }
        if duration > 0 { parts.append(TimeText.length(duration)) }
        if !played, position > 0, duration > position { parts.append(TimeText.length(duration - position) + " left") }
        return parts.joined(separator: " · ")
    }
}

/// What files take: "412 MB", "1.4 GB" (in thousands, as the iPhone's own Settings count).
public enum SizeText {
    public static func text(_ bytes: Int64) -> String {
        if bytes <= 0 { return "Nothing" }
        if bytes < 1_000_000 { return "Under 1 MB" }
        if bytes < 1_000_000_000 { return "\(Int((Double(bytes) / 1_000_000).rounded())) MB" }
        return String(format: "%.1f GB", Double(bytes) / 1_000_000_000)
    }
}

/// Beside the search field: "3 of 41 notes".
public enum SearchCount {
    public static func text(found: Int, total: Int) -> String { "\(found) of \(total) \(total == 1 ? "note" : "notes")" }
}
