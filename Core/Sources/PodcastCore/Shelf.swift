import Foundation

// The shelf of shows (0.7): order and groups, played by the day, which shows are quiet, when the next episode comes, which
// new one he is told of, and where new shows are looked for. No disk, no screens, no network.

public enum ShowOrder: String, CaseIterable, Sendable {
    case name, group, notes
    public var title: String { switch self { case .name: "By name"; case .group: "By group"; case .notes: "Most notes first" } }
}

/// One heading with its shows; an empty title = no heading.
public struct ShowShelf: Equatable, Identifiable, Sendable {
    public var title: String, shows: [Show]
    public var id: String { title.isEmpty ? "-" : title }
}

public enum ShowGroups {
    /// Offered from the start, beside the ones he made himself.
    public static let ready = ["Training", "News", "Evening"]
    /// Every group there is to choose from, each once, by name.
    public static func names(_ shows: [Show]) -> [String] {
        var seen = Set<String>()
        return (ready + shows.map { $0.group.trimmed }).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    public static func shelves(_ shows: [Show], order: ShowOrder, notes: [String: Int]) -> [ShowShelf] {
        switch order {
        case .name: return shows.isEmpty ? [] : [ShowShelf(title: "", shows: shows)]
        case .notes:
            let with = shows.enumerated().sorted { ((notes[$1.element.id] ?? 0), $0.offset) < ((notes[$0.element.id] ?? 0), $1.offset) }.map(\.element)
            return shows.isEmpty ? [] : [ShowShelf(title: "", shows: with)]
        case .group:
            let all = Dictionary(grouping: shows) { $0.group.trimmed.lowercased() }
            let named = all.filter { !$0.key.isEmpty }.map { ShowShelf(title: $0.value[0].group.trimmed, shows: $0.value) }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            return named + (all[""].map { [ShowShelf(title: named.isEmpty ? "" : "No group", shows: $0)] } ?? [])
        }
    }
}

public extension Library {
    /// Played: its own mark says so, else the day up to which the whole show is played.
    func isPlayed(_ e: FeedEpisode) -> Bool {
        if let m = episode(e.id) { return m.played }
        guard let upTo = show(e.showID)?.playedUpTo, let d = e.date else { return false }
        return d <= upTo
    }
    /// The played ones of one show's list, looked up in one go (a list may hold a thousand).
    func playedIDs(_ list: some Sequence<FeedEpisode>, of show: Show) -> Set<String> {
        let marks = Dictionary(episodes.live.filter { $0.showID == show.id }.map { ($0.key, $0.played) }, uniquingKeysWith: { a, _ in a })
        return Set(list.filter { e in marks[e.key] ?? (e.date.flatMap { d in show.playedUpTo.map { d <= $0 } } ?? false) }.map(\.id))
    }
    /// This episode and every older one of its show count as played. Nothing he kept or queued is touched.
    mutating func markPlayed(upTo e: FeedEpisode, now: Date = .stamp) {
        guard let day = e.date, var s = show(e.showID) else { return }
        s.playedUpTo = max(day, s.playedUpTo ?? day); s.playedSetAt = max(now, (s.playedSetAt ?? .distantPast).addingTimeInterval(0.001)); s.touch(now); shows.put(s)
        for var m in episodes.live where m.showID == e.showID && !m.played && (m.date.map { $0 <= day } ?? false) { m.played = true; m.position = 0; m.touch(now); episodes.put(m) }
    }
    /// When he last played or kept something of each show.
    var lastUse: [String: Date] {
        var out: [String: Date] = [:]
        for m in episodes.live { if let d = m.lastPlayedAt { out[m.showID] = max(d, out[m.showID] ?? d) } }
        for n in liveNotes { out[n.showID] = max(n.pressedAt, out[n.showID] ?? n.pressedAt) }
        return out
    }
}

public enum Quiet {
    public static let months = 3
    /// "Not played for 4 months"; nil when he played it, or added it, less than three months ago.
    public static func line(_ s: Show, lastUse: Date?, now: Date, calendar: Calendar = .current) -> String? {
        let n = calendar.dateComponents([.month], from: max(lastUse ?? s.addedAt, s.addedAt), to: now).month ?? 0
        guard n >= months else { return nil }
        return lastUse == nil ? "Never played, added \(n) months ago" : n >= 24 ? "Not played for \(n / 12) years" : "Not played for \(n) months"
    }
}

/// On which days a show usually comes, from its last episodes.
public enum Rhythm: Equatable, Sendable {
    /// Weekdays as the calendar counts them (1 = Sunday).
    case days(Set<Int>)
    /// So many days between two episodes.
    case every(Int)
    public static func of(_ dates: [Date], calendar: Calendar = .current) -> Rhythm? {
        // Two parts on one day are one day.
        let days = Array(Set(dates.map { calendar.startOfDay(for: $0) })).sorted(by: >).prefix(12)
        guard days.count >= 4 else { return nil }
        let gaps = zip(days, days.dropFirst()).map { calendar.dateComponents([.day], from: $1, to: $0).day ?? 0 }.sorted()
        let middle = gaps[gaps.count / 2]
        if middle > 8 { return .every(middle) }
        // A weekday counts when it came at least every other week of the time looked at.
        let weeks = max(1, Double(calendar.dateComponents([.day], from: days.last!, to: days.first!).day ?? 0) / 7)
        let counts = Dictionary(grouping: days) { calendar.component(.weekday, from: $0) }.mapValues(\.count)
        let usual = Set(counts.filter { Double($0.value) >= max(2, weeks * 0.5) || (weeks < 3 && $0.value >= 1) }.keys)
        return usual.isEmpty ? .every(max(1, middle)) : .days(usual)
    }
    /// The days from today to six days on, on which one is expected. A day that already brought one is left out.
    public func next(after last: Date, now: Date, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now), lastDay = calendar.startOfDay(for: last)
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.filter { $0 > lastDay }
        switch self {
        case .days(let d): return week.filter { d.contains(calendar.component(.weekday, from: $0)) }
        case .every(let n):
            guard let due = calendar.date(byAdding: .day, value: n, to: lastDay) else { return [] }
            return week.filter { $0 == due }
        }
    }
    public func text(calendar: Calendar = .current) -> String {
        switch self {
        case .days(let d):
            if d.count == 7 { return "Every day" }
            if d == [2, 3, 4, 5, 6] { return "Monday to Friday" }
            let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
            let list = d.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.compactMap { (1...7).contains($0) ? names[$0 - 1] : nil }
            return list.count < 2 ? list.first.map { $0 + "s" } ?? "" : list.dropLast().joined(separator: ", ") + " and " + list.last!
        case .every(let n): return n == 1 ? "Every day" : n == 7 ? "Every week" : n % 7 == 0 ? "Every \(n / 7) weeks" : n >= 27 && n <= 32 ? "Every month" : "About every \(n) days"
        }
    }
}

/// A show is silent for so long that its days say nothing any more.
public struct UpcomingDay: Equatable, Identifiable, Sendable { public var day: Date; public var shows: [Show]; public var id: Date { day } }
public enum Upcoming {
    public static func days(_ shows: [Show], dates: (Show) -> [Date], now: Date, calendar: Calendar = .current) -> [UpcomingDay] {
        var out: [Date: [Show]] = [:]
        for s in shows {
            let all = dates(s).filter { $0 <= now }
            guard let last = all.max(), let r = Rhythm.of(all, calendar: calendar) else { continue }
            let pause = calendar.dateComponents([.day], from: last, to: now).day ?? 0
            if case .days = r, pause > 28 { continue }
            for d in r.next(after: last, now: now, calendar: calendar) { out[d, default: []].append(s) }
        }
        return out.map { UpcomingDay(day: $0.key, shows: $0.value) }.sorted { $0.day < $1.day }
    }
    public static func title(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        let n = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: day).day ?? 0
        if n == 0 { return "Today" }; if n == 1 { return "Tomorrow" }
        return ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][calendar.component(.weekday, from: day) - 1]
    }
}

/// Which episodes he is told of: those not seen in the feed before. A feed may bring one late with an older date.
public struct Told: Codable, Equatable, Sendable {
    /// When he switched it on (on this iPhone).
    public var began: Date
    /// The feed's keys of the last days already known.
    public var seen: Set<String>
    private static let week = 7 * 86_400.0
    private static func recent(_ list: [FeedEpisode], _ now: Date) -> [FeedEpisode] { list.filter { e in e.date.map { now.timeIntervalSince($0) < week && $0 <= now.addingTimeInterval(3600) } ?? false } }
    /// All that is there now is known already.
    public init(began: Date, list: [FeedEpisode]) { self.began = began; seen = Set(Told.recent(list, began).map(\.key)) }
    /// The new ones, newest first, at most three; all of them count as known from now on.
    public mutating func take(_ list: [FeedEpisode], now: Date) -> [FeedEpisode] {
        let recent = Told.recent(list, now)
        // A day's leeway: many feeds date an episode at midnight.
        let new = recent.filter { !seen.contains($0.key) && $0.date! > began.addingTimeInterval(-86_400) }.sorted { $0.date! > $1.date! }
        // What has just left the feed for a moment stays known.
        if seen.count > 500 { seen = [] }
        seen.formUnion(recent.map(\.key))
        return Array(new.prefix(3))
    }
}

/// Episodes of all his shows by word.
public enum EpisodeSearch {
    /// How well it fits: 2 = every word in the title (or the show's name), 1 = with the text, 0 = not.
    public static func rank(_ e: FeedEpisode, show: String, text: String, words: [String]) -> Int {
        guard !words.isEmpty else { return 0 }
        let title = NoteSearch.plain(e.title + "\n" + show)
        if words.allSatisfy({ title.contains($0) }) { return 2 }
        let all = title + "\n" + NoteSearch.plain(e.about + "\n" + text)
        return words.allSatisfy { all.contains($0) } ? 1 : 0
    }
    public static func words(_ query: String) -> [String] { NoteSearch.plain(query).split(whereSeparator: \.isWhitespace).map(String.init) }
}

/// Where new shows are looked for: one plain word for a topic, in the language of his notes. Only this word goes to Apple's
/// podcast directory, never anything from a note.
public enum Suggest {
    public struct Ask: Equatable, Sendable, Identifiable { public var topic: Topic, word: String; public var id: String { topic.rawValue + word } }
    private static let words: [Topic: [String: String]] = [
        .training: ["en": "endurance training", "de": "Ausdauertraining", "sv": "träning"], .health: ["en": "health", "de": "Gesundheit", "sv": "hälsa"],
        .food: ["en": "cooking", "de": "Kochen", "sv": "matlagning"], .mind: ["en": "habits", "de": "Psychologie", "sv": "psykologi"],
        .tech: ["en": "technology", "de": "Technik", "sv": "teknik"], .work: ["en": "craft", "de": "Handwerk", "sv": "hantverk"],
        .money: ["en": "economics", "de": "Wirtschaft", "sv": "ekonomi"], .culture: ["en": "books", "de": "Literatur", "sv": "böcker"],
        .world: ["en": "science", "de": "Wissenschaft", "sv": "vetenskap"],
    ]
    /// The three topics most of his notes are about, each in the language most of those notes are in.
    public static func asks(_ notes: [(topics: [Topic], language: String)]) -> [Ask] {
        var n: [Topic: [String: Int]] = [:]
        for x in notes { for t in x.topics { n[t, default: [:]][String(x.language.lowercased().prefix(2)), default: 0] += 1 } }
        let order = Topic.allCases
        return n.map { (topic: $0.key, all: $0.value.values.reduce(0, +), langs: $0.value) }
            .sorted { ($1.all, order.firstIndex(of: $0.topic)!) < ($0.all, order.firstIndex(of: $1.topic)!) }.prefix(3).compactMap { x in
                let lang = x.langs.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.first { words[x.topic]?[$0.key] != nil }?.key ?? "en"
                return words[x.topic]?[lang].map { Ask(topic: x.topic, word: $0) }
            }
    }
}
