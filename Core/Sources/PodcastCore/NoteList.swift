import Foundation

// Reading and finding notes (since 0.5): which notes stand in the list, in which order, and the bin. Rules only.

/// Which notes the list shows.
public enum NotesPlace: Equatable, Sendable {
    case all
    /// Everything kept from one show, also what is in the archive.
    case show(String)
    case archive
    case bin
}

/// "Only this week, this month or this year", by the moment of the press.
public enum NotePeriod: String, CaseIterable, Sendable {
    case any, week, month, year
    public var title: String { switch self { case .any: "Any time"; case .week: "This week"; case .month: "This month"; case .year: "This year" } }
    public func holds(_ date: Date, now: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .any: true
        case .week: calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear)
        case .month: calendar.isDate(date, equalTo: now, toGranularity: .month)
        case .year: calendar.isDate(date, equalTo: now, toGranularity: .year)
        }
    }
}

/// What he has narrowed the list to.
public struct NoteFilter: Equatable, Sendable {
    public var period = NotePeriod.any
    public var topic: Topic?
    public var onlyNew = false
    public init(period: NotePeriod = .any, topic: Topic? = nil, onlyNew: Bool = false) { self.period = period; self.topic = topic; self.onlyNew = onlyNew }
    public var isOn: Bool { self != NoteFilter() }
    public func holds(_ n: Note, now: Date, calendar: Calendar = .current, topics: (Note) -> [Topic] = Topics.of) -> Bool {
        (!onlyNew || n.isNew) && period.holds(n.pressedAt, now: now, calendar: calendar) && (topic.map { topics(n).contains($0) } ?? true)
    }
    /// "This week · Training · Not looked at".
    public var line: String {
        [period == .any ? nil : period.title, topic?.title, onlyNew ? "Not looked at" : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The notes of one day.
public struct DayNotes: Equatable, Identifiable, Sendable {
    /// "2026-12-30".
    public var id: String
    public var title: String
    /// The newest first.
    public var notes: [Note]
}

public extension NoteGroups {
    /// By the day of the press, the newest first.
    static func byDay(_ notes: [Note], now: Date = Date(), calendar: Calendar = .current) -> [DayNotes] {
        Dictionary(grouping: notes) { Day.text($0.pressedAt, calendar: calendar) }.map { day, list in
            let sorted = list.sorted { ($0.pressedAt, $0.id) > ($1.pressedAt, $1.id) }
            return DayNotes(id: day, title: dayTitle(sorted[0].pressedAt, now: now, calendar: calendar), notes: sorted)
        }.sorted { $0.id > $1.id }
    }
    static func dayTitle(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return days == 0 ? "Today" : days == 1 ? "Yesterday" : DayText.brief(date, now: now, calendar: calendar)
    }
}

/// How many notes each show gave.
public struct ShowNotes: Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var count: Int
    public var new: Int
    public var last: Date
}

/// The bin: removed notes, for 30 days.
public enum Bin {
    public static let days = 30
    /// The sound goes a week after the note has left the bin, in case a device that was offline has put it back.
    public static let soundDays = 37
    private static func age(_ n: Note, _ now: Date) -> Double { now.timeIntervalSince(n.removedAt ?? now) / 86_400 }
    public static func holds(_ n: Note, now: Date) -> Bool { n.isRemoved && age(n, now) < Double(days) }
    public static func daysLeft(_ n: Note, now: Date) -> Int { max(1, min(days, Int((Double(days) - age(n, now)).rounded(.up)))) }
    public static func line(_ n: Note, now: Date) -> String { let d = daysLeft(n, now: now); return "Gone in \(d) \(d == 1 ? "day" : "days")" }
}

public extension Library {
    /// The notes of a place, before search and filter. The bin: the one removed last first.
    func notes(in place: NotesPlace, now: Date) -> [Note] {
        switch place {
        case .all: liveNotes.filter { !$0.archived }
        case .show(let id): liveNotes.filter { $0.showID == id }
        case .archive: liveNotes.filter(\.archived)
        case .bin: notes.items.filter { Bin.holds($0, now: now) }.sorted { ($0.removedAt ?? .distantPast, $0.id) > ($1.removedAt ?? .distantPast, $1.id) }
        }
    }
    /// Every show he kept notes from, also one he removed: the one with the most notes first.
    var notesByShow: [ShowNotes] {
        Dictionary(grouping: liveNotes, by: \.showID).map { id, list in
            ShowNotes(id: id, title: show(id)?.title ?? list.max { $0.pressedAt < $1.pressedAt }?.showTitle ?? "", count: list.count,
                      new: list.filter(\.isNew).count, last: list.map(\.pressedAt).max() ?? .distantPast)
        }.sorted { ($0.count, $1.title) > ($1.count, $0.title) }
    }
    /// The sound files of notes that left the bin a week ago and of no note that is still there.
    func soundsToClear(now: Date) -> [String] {
        let used = Set(notes.items.filter { !$0.isRemoved || now.timeIntervalSince($0.removedAt ?? now) < Double(Bin.soundDays) * 86_400 }.map(\.id))
        return notes.items.filter { !used.contains($0.id) || $0.soundGoneAt != nil }.map(\.id)
    }
}
