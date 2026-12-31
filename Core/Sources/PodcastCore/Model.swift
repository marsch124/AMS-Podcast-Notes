import Foundation

// Everything AMS Podcast Notes stores and shares between devices. One file in iCloud (`library.json`, format 1),
// merged record by record. The sound bits lie beside it, one small file per note (`Clips/`), never rewritten.
// 🚨 A new stored field: raise `Library.currentFormat` by one and leave `leastFormat` alone (every version keeps
// what it does not know). Raise `leastFormat` only when the MEANING of something old changes.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented shows and notes.

/// A list of one kind of record as the file holds it. What this version cannot read is kept exactly as it is.
public struct Records<T: Record & Sendable>: Codable, Equatable, Sendable {
    public var items: [T]
    public var unreadable: [JSONValue]
    public init(_ items: [T] = []) { self.items = items; unreadable = [] }
    public init(from d: Decoder) throws {
        var list = try d.unkeyedContainer()
        items = []; unreadable = []
        while !list.isAtEnd {
            let raw = try list.decode(JSONValue.self)
            if raw == .null { continue }
            if let item = raw.decoded(T.self) { items.append(item) } else { unreadable.append(raw) }
        }
    }
    public func encode(to e: Encoder) throws {
        var list = e.unkeyedContainer()
        for x in items { try list.encode(x) }
        for x in unreadable { try list.encode(x) }
    }
    public static func merged(_ a: Records, _ b: Records) -> Records {
        var out = Records(mergeRecords(a.items, b.items))
        var seen = Set<String>()
        out.unreadable = (a.unreadable + b.unreadable).filter { seen.insert($0.line).inserted }
        return out
    }
    /// The record with this id, removed or not.
    public subscript(_ id: String) -> T? { items.first { $0.id == id } }
    /// Insert or replace by id.
    public mutating func put(_ record: T) {
        if let i = items.firstIndex(where: { $0.id == record.id }) { items[i] = record } else { items.append(record) }
    }
    public var live: [T] { items.filter { !$0.isRemoved } }
}

/// Short, stable and the same on every device: for ids made from an address.
func shortHash(_ text: String) -> String {
    var h: UInt64 = 0xcbf29ce484222325
    for b in text.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
    return String(h, radix: 16)
}

// MARK: - A show

public struct Show: Record, Sendable {
    public var id: String
    public var changedAt: Date
    public var removedAt: Date?
    public var putBackAt: Date?
    public var extra: Extra = [:]
    public var title: String
    public var author: String
    /// The address of its feed.
    public var feed: String
    public var artwork: String
    /// The language the feed names ("en", "sv-SE"); empty when it names none.
    public var language: String
    /// New episodes of this show are fetched by themselves.
    public var downloadsBySelf: Bool
    public var addedAt: Date

    /// The same show added on two devices is ONE show: its id comes from its feed address.
    public static func id(forFeed feed: String) -> String { "show_" + shortHash(Feed.normal(feed)) }

    public init(title: String, author: String = "", feed: String, artwork: String = "", language: String = "", downloadsBySelf: Bool = true, now: Date = .stamp) {
        id = Show.id(forFeed: feed); changedAt = now; addedAt = now
        self.title = title; self.author = author; self.feed = feed; self.artwork = artwork; self.language = language; self.downloadsBySelf = downloadsBySelf
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, changedAt, removedAt, putBackAt, title, author, feed, artwork, language, downloadsBySelf, addedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        title = try c.get(.title, ""); author = try c.get(.author, ""); feed = try c.get(.feed, ""); artwork = try c.get(.artwork, "")
        language = try c.get(.language, ""); downloadsBySelf = try c.get(.downloadsBySelf, true); addedAt = try c.get(.addedAt, changedAt)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(title, forKey: .title); try c.encode(author, forKey: .author); try c.encode(feed, forKey: .feed); try c.encode(artwork, forKey: .artwork)
        try c.encode(language, forKey: .language); try c.encode(downloadsBySelf, forKey: .downloadsBySelf); try c.encode(addedAt, forKey: .addedAt)
        try e.write(extra)
    }
    /// The first part of the language, lower case: "sv" for "sv-SE".
    public var languageCode: String { language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "" }
}

// MARK: - An episode he touched (played, queued, kept a note in)

public struct EpisodeMark: Record, Sendable {
    public var changedAt: Date
    public var removedAt: Date?
    public var putBackAt: Date?
    public var extra: Extra = [:]
    public var showID: String
    /// The feed's own name for the episode: its guid, or its audio address when it has none.
    public var key: String
    public var title: String
    public var date: Date?
    /// In seconds; 0 = not known yet.
    public var duration: Double
    public var audio: String
    /// Where he stopped, in seconds of the episode.
    public var position: Double
    public var played: Bool
    public var lastPlayedAt: Date?

    /// One name for an episode in the whole app: the show's id and the feed's key (two feeds may use the same key).
    public static func id(showID: String, key: String) -> String { showID + "/" + key }
    public var id: String { EpisodeMark.id(showID: showID, key: key) }

    public init(showID: String, key: String, title: String, date: Date? = nil, duration: Double = 0, audio: String, position: Double = 0, played: Bool = false, lastPlayedAt: Date? = nil, now: Date = .stamp) {
        changedAt = now; self.showID = showID; self.key = key; self.title = title; self.date = date; self.duration = duration; self.audio = audio
        self.position = position; self.played = played; self.lastPlayedAt = lastPlayedAt
    }
    public init(_ e: FeedEpisode, now: Date = .stamp) {
        self.init(showID: e.showID, key: e.key, title: e.title, date: e.date, duration: e.duration, audio: e.audio, now: now)
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case changedAt, removedAt, putBackAt, showID, key, title, date, duration, audio, position, played, lastPlayedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        showID = try c.decode(String.self, forKey: .showID); key = try c.decode(String.self, forKey: .key)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        title = try c.get(.title, ""); date = try c.opt(.date); duration = try c.get(.duration, 0); audio = try c.get(.audio, "")
        position = try c.get(.position, 0); played = try c.get(.played, false); lastPlayedAt = try c.opt(.lastPlayedAt)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(showID, forKey: .showID); try c.encode(key, forKey: .key); try c.encode(title, forKey: .title); try c.encodeIfPresent(date, forKey: .date)
        try c.encode(duration, forKey: .duration); try c.encode(audio, forKey: .audio); try c.encode(position, forKey: .position)
        try c.encode(played, forKey: .played); try c.encodeIfPresent(lastPlayedAt, forKey: .lastPlayedAt)
        try e.write(extra)
    }
    /// Started and not finished.
    public var isInProgress: Bool { !played && position > 0 }
}

// MARK: - A note

public struct Note: Record, Sendable {
    /// Where a note stands on its way from the press to its words. Every state has plain words (`Note.statusLine`).
    public enum State: Equatable, Sendable {
        /// Pressed; the seconds after the press are still playing, or the sound bit is being cut.
        case waitingForSound
        case makingWords
        case ready
        /// The sound is kept, words cannot be made; why, in plain words.
        case soundOnly(String)
        /// Something went wrong; why, in plain words. It can be tried again.
        case failed(String)
        var name: String {
            switch self { case .waitingForSound: "waitingForSound"; case .makingWords: "makingWords"; case .ready: "ready"; case .soundOnly: "soundOnly"; case .failed: "failed" }
        }
        var why: String { switch self { case .soundOnly(let w), .failed(let w): w; default: "" } }
        init?(name: String, why: String) {
            switch name {
            case "waitingForSound": self = .waitingForSound
            case "makingWords": self = .makingWords
            case "ready": self = .ready
            case "soundOnly": self = .soundOnly(why)
            case "failed": self = .failed(why)
            default: return nil
            }
        }
    }

    public var id: String
    public var changedAt: Date
    public var removedAt: Date?
    public var putBackAt: Date?
    public var extra: Extra = [:]
    public var showID: String
    public var showTitle: String
    public var episodeKey: String
    public var episodeTitle: String
    public var episodeDate: Date?
    /// The kept part, in seconds of the episode.
    public var from: Double
    public var to: Double
    public var pressedAt: Date
    // What the iPhone makes of the sound. One group with one time: `wordsChangedAt`.
    public var state: State
    public var language: String
    public var words: String
    /// One line that sums it up.
    public var summary: String
    /// What he said right after the press.
    public var comment: String
    public var wordsChangedAt: Date
    // What he types later, with its own time: both stay when two devices change one each.
    public var ownWords: String
    public var ownChangedAt: Date
    /// The sound bit's file in `Clips/`; empty until it is cut.
    public var clipFile: String

    public var episodeID: String { EpisodeMark.id(showID: showID, key: episodeKey) }
    /// The name every note's sound bit gets.
    public static func clipName(_ id: String) -> String { id + ".m4a" }

    public init(id: String = newID("note"), showID: String, showTitle: String, episodeKey: String, episodeTitle: String, episodeDate: Date? = nil,
                from: Double, to: Double, pressedAt: Date = .stamp, state: State = .waitingForSound, language: String = "", words: String = "",
                summary: String = "", comment: String = "", ownWords: String = "", clipFile: String = "", now: Date = .stamp) {
        self.id = id; changedAt = now; wordsChangedAt = now; ownChangedAt = now
        self.showID = showID; self.showTitle = showTitle; self.episodeKey = episodeKey; self.episodeTitle = episodeTitle; self.episodeDate = episodeDate
        self.from = from; self.to = to; self.pressedAt = pressedAt; self.state = state; self.language = language; self.words = words
        self.summary = summary; self.comment = comment; self.ownWords = ownWords; self.clipFile = clipFile
    }
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, changedAt, removedAt, putBackAt, showID, showTitle, episodeKey, episodeTitle, episodeDate, from, to, pressedAt
        case state, stateWhy, language, words, summary, comment, wordsChangedAt, ownWords, ownChangedAt, clipFile
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        showID = try c.get(.showID, ""); showTitle = try c.get(.showTitle, ""); episodeKey = try c.get(.episodeKey, ""); episodeTitle = try c.get(.episodeTitle, "")
        episodeDate = try c.opt(.episodeDate); from = try c.get(.from, 0); to = try c.get(.to, 0); pressedAt = try c.get(.pressedAt, changedAt)
        // A state a newer version added makes the note unreadable HERE: it is kept as it is, never turned into something else.
        guard let s = State(name: try c.get(.state, "ready"), why: try c.get(.stateWhy, "")) else {
            throw DecodingError.dataCorruptedError(forKey: .state, in: c, debugDescription: "a state this version does not know")
        }
        state = s
        language = try c.get(.language, ""); words = try c.get(.words, ""); summary = try c.get(.summary, ""); comment = try c.get(.comment, "")
        wordsChangedAt = try c.get(.wordsChangedAt, changedAt); ownWords = try c.get(.ownWords, ""); ownChangedAt = try c.get(.ownChangedAt, changedAt)
        clipFile = try c.get(.clipFile, "")
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(showID, forKey: .showID); try c.encode(showTitle, forKey: .showTitle); try c.encode(episodeKey, forKey: .episodeKey); try c.encode(episodeTitle, forKey: .episodeTitle)
        try c.encodeIfPresent(episodeDate, forKey: .episodeDate); try c.encode(from, forKey: .from); try c.encode(to, forKey: .to); try c.encode(pressedAt, forKey: .pressedAt)
        try c.encode(state.name, forKey: .state); if !state.why.isEmpty { try c.encode(state.why, forKey: .stateWhy) }
        try c.encode(language, forKey: .language); try c.encode(words, forKey: .words); try c.encode(summary, forKey: .summary); try c.encode(comment, forKey: .comment)
        try c.encode(wordsChangedAt, forKey: .wordsChangedAt); try c.encode(ownWords, forKey: .ownWords); try c.encode(ownChangedAt, forKey: .ownChangedAt)
        try c.encode(clipFile, forKey: .clipFile)
        try e.write(extra)
    }

    /// The iPhone has made (or failed to make) the words: one change of the words group.
    public mutating func setWords(state: State, words: String? = nil, summary: String? = nil, comment: String? = nil, language: String? = nil, clipFile: String? = nil, now: Date = .stamp) {
        self.state = state
        if let words { self.words = words }
        if let summary { self.summary = summary }
        if let comment { self.comment = comment }
        if let language { self.language = language }
        if let clipFile { self.clipFile = clipFile }
        touch(now); wordsChangedAt = changedAt
    }
    /// He typed his own words.
    public mutating func setOwnWords(_ text: String, now: Date = .stamp) {
        guard text != ownWords else { return }
        ownWords = text
        touch(now); ownChangedAt = changedAt
    }
    /// The words group and his own words each go by their own time, whichever copy is newer as a whole.
    public func taking(from older: Note) -> Note {
        var out = self
        if older.wordsChangedAt > wordsChangedAt {
            out.state = older.state; out.language = older.language; out.words = older.words; out.summary = older.summary
            out.comment = older.comment; out.wordsChangedAt = older.wordsChangedAt
            if out.clipFile.isEmpty { out.clipFile = older.clipFile }
        }
        if older.ownChangedAt > ownChangedAt { out.ownWords = older.ownWords; out.ownChangedAt = older.ownChangedAt }
        return out
    }
    public mutating func stampAll(_ now: Date) { changedAt = now; wordsChangedAt = now; ownChangedAt = now }
}

// MARK: - The queue

/// One episode in the queue. Its place is a number, so that an episode added on one device and one moved on
/// another both keep their change.
public struct QueueEntry: Record, Sendable {
    /// The episode's id (`EpisodeMark.id`).
    public var id: String
    public var changedAt: Date
    public var removedAt: Date?
    public var putBackAt: Date?
    public var extra: Extra = [:]
    /// Lower plays earlier.
    public var rank: Double
    public init(id: String, rank: Double, now: Date = .stamp) { self.id = id; self.rank = rank; changedAt = now }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, changedAt, removedAt, putBackAt, rank }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        rank = try c.get(.rank, 0)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(rank, forKey: .rank)
        try e.write(extra)
    }
}

/// The queue as the screens and the player see it: episode ids in the order they play.
public struct Queue: Equatable, Sendable {
    public var entries: Records<QueueEntry>
    public init(_ entries: Records<QueueEntry> = Records()) { self.entries = entries }
    private var ordered: [QueueEntry] { entries.live.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) } }
    public var ids: [String] { ordered.map(\.id) }
    public func contains(_ id: String) -> Bool { entries[id].map { !$0.isRemoved } ?? false }

    /// At the end, or right at the front ("play next"). Already in the queue: it only moves.
    public mutating func add(_ id: String, next: Bool = false, now: Date = .stamp) {
        let others = ordered.filter { $0.id != id }
        let rank = next ? (others.first?.rank ?? 1) - 1 : (others.last?.rank ?? 0) + 1
        set(id, rank: rank, now: now)
    }
    public mutating func remove(_ id: String, now: Date = .stamp) {
        guard var e = entries[id], !e.isRemoved else { return }
        e.remove(now); entries.put(e)
    }
    /// He dragged it: `id` now stands at `index` of the list without it.
    public mutating func move(_ id: String, to index: Int, now: Date = .stamp) {
        let others = ordered.filter { $0.id != id }
        let i = max(0, min(index, others.count))
        let before = i > 0 ? others[i - 1].rank : nil, after = i < others.count ? others[i].rank : nil
        let rank: Double
        switch (before, after) {
        case (let b?, let a?): rank = (a + b) / 2
        case (let b?, nil): rank = b + 1
        case (nil, let a?): rank = a - 1
        default: rank = 0
        }
        set(id, rank: rank, now: now)
    }
    private mutating func set(_ id: String, rank: Double, now: Date) {
        var e = entries[id] ?? QueueEntry(id: id, rank: rank, now: now)
        if e.isRemoved { e.putBack(now) } else if entries[id] != nil { e.touch(now) }
        e.rank = rank
        entries.put(e)
    }
}

// MARK: - Settings

public struct AppSettings: Codable, Equatable, Sendable {
    public var changedAt: Date
    public var extra: Extra = [:]
    public var secondsBefore: Double
    public var secondsAfter: Double
    /// 0.8 … 2.5.
    public var speed: Double
    /// A voice says "Kept".
    public var sayKept: Bool
    /// After the press the podcast pauses and listens for his comment.
    public var askComment: Bool
    /// The newest episodes kept on the iPhone, per show.
    public var downloadsPerShow: Int
    /// The length the sleep timer starts with.
    public var sleepMinutes: Int

    public static let speeds: ClosedRange<Double> = 0.8...2.5
    public init(now: Date = Date(timeIntervalSince1970: 0)) {
        changedAt = now; secondsBefore = 30; secondsAfter = 15; speed = 1; sayKept = true; askComment = true; downloadsPerShow = 3; sleepMinutes = 30
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case changedAt, secondsBefore, secondsAfter, speed, sayKept, askComment, downloadsPerShow, sleepMinutes }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), std = AppSettings()
        changedAt = try c.get(.changedAt, std.changedAt)
        secondsBefore = try c.get(.secondsBefore, std.secondsBefore); secondsAfter = try c.get(.secondsAfter, std.secondsAfter)
        speed = try c.get(.speed, std.speed); sayKept = try c.get(.sayKept, std.sayKept); askComment = try c.get(.askComment, std.askComment)
        downloadsPerShow = try c.get(.downloadsPerShow, std.downloadsPerShow); sleepMinutes = try c.get(.sleepMinutes, std.sleepMinutes)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(changedAt, forKey: .changedAt); try c.encode(secondsBefore, forKey: .secondsBefore); try c.encode(secondsAfter, forKey: .secondsAfter)
        try c.encode(speed, forKey: .speed); try c.encode(sayKept, forKey: .sayKept); try c.encode(askComment, forKey: .askComment)
        try c.encode(downloadsPerShow, forKey: .downloadsPerShow); try c.encode(sleepMinutes, forKey: .sleepMinutes)
        try e.write(extra)
    }
    /// A speed he can really have: inside 0.8 … 2.5, in steps of 0.1.
    public static func speed(_ wanted: Double) -> Double { (min(max(wanted, speeds.lowerBound), speeds.upperBound) * 10).rounded() / 10 }
}

// MARK: - The whole file

public struct Library: Codable, Equatable, Sendable {
    /// Raised by one whenever a stored field is added.
    public static let currentFormat = 1
    /// The oldest format whose meaning this version still writes.
    public static let leastFormat = 1
    public var format: Int
    /// The lowest format a version must know to be allowed to write this file.
    public var least: Int?
    /// Whole parts of the file a newer version added: kept and written back untouched.
    public var extra: Extra = [:]
    public var shows: Records<Show>
    /// Only the episodes he touched; the full lists come from the feeds and stay on each device.
    public var episodes: Records<EpisodeMark>
    public var notes: Records<Note>
    public var queue: Queue
    public var settings: AppSettings

    public init(shows: [Show] = [], episodes: [EpisodeMark] = [], notes: [Note] = [], queue: [QueueEntry] = [], settings: AppSettings = AppSettings()) {
        format = Library.currentFormat; least = Library.leastFormat
        self.shows = Records(shows); self.episodes = Records(episodes); self.notes = Records(notes); self.queue = Queue(Records(queue)); self.settings = settings
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case format, least, shows, episodes, notes, queue, settings }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1); least = try c.opt(.least)
        shows = try c.get(.shows, Records()); episodes = try c.get(.episodes, Records()); notes = try c.get(.notes, Records())
        queue = Queue(try c.get(.queue, Records())); settings = try c.get(.settings, AppSettings())
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format); try c.encodeIfPresent(least, forKey: .least)
        try c.encode(shows, forKey: .shows); try c.encode(episodes, forKey: .episodes); try c.encode(notes, forKey: .notes)
        try c.encode(queue.entries, forKey: .queue); try c.encode(settings, forKey: .settings)
        try e.write(extra)
    }

    /// A file only a newer version understands: this version shows it but never writes over it.
    public var isFromNewerVersion: Bool { (least ?? format) > Library.currentFormat }

    /// Two copies of the library, record by record. The same answer whichever copy is given first.
    public static func merged(_ a: Library, _ b: Library) -> Library {
        var out = a
        out.format = max(a.format, b.format)
        out.least = [a.least, b.least].compactMap { $0 }.max()
        out.shows = .merged(a.shows, b.shows); out.episodes = .merged(a.episodes, b.episodes); out.notes = .merged(a.notes, b.notes)
        out.queue = Queue(.merged(a.queue.entries, b.queue.entries))
        if b.settings.changedAt > a.settings.changedAt || (b.settings.changedAt == a.settings.changedAt && b.settings != a.settings && line(b.settings) > line(a.settings)) { out.settings = b.settings }
        for (k, v) in b.extra { out.extra[k] = a.extra[k].map { JSONValue.merged($0, v) } ?? v }
        return out
    }
    private static func line(_ s: AppSettings) -> String { (try? JSONEncoder.line.encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    // MARK: Reading

    /// By name, the way a person reads a list.
    public var liveShows: [Show] { shows.live.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
    public func show(_ id: String) -> Show? { shows[id].flatMap { $0.isRemoved ? nil : $0 } }
    public func episode(_ id: String) -> EpisodeMark? { episodes[id].flatMap { $0.isRemoved ? nil : $0 } }
    public func note(_ id: String) -> Note? { notes[id].flatMap { $0.isRemoved ? nil : $0 } }
    public var liveNotes: [Note] { notes.live }
    /// The queue's episodes that are known, in order.
    public var queued: [EpisodeMark] { queue.ids.compactMap { episode($0) } }
    /// Started and not finished, the one played last first: "carry on".
    public var inProgress: [EpisodeMark] {
        episodes.live.filter(\.isInProgress).sorted { ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast) }
    }
    /// The moments of the notes kept in one episode, in seconds of the episode (for marks on the time line).
    public func noteTimes(inEpisode id: String) -> [Double] { liveNotes.filter { $0.episodeID == id }.map(\.from).sorted() }

    // MARK: Changing (the Store calls these; they are tested)

    /// Adds a show once: one that is there stays as it is, one that was removed comes back.
    @discardableResult
    public mutating func add(_ show: Show, now: Date = .stamp) -> Bool {
        if var have = shows[show.id] {
            guard have.isRemoved else { return false }
            have.putBack(now); shows.put(have)
            return true
        }
        shows.put(show)
        return true
    }
    /// The show goes, with its place in the queue and what was remembered of its episodes. Its notes stay.
    public mutating func removeShow(_ id: String, now: Date = .stamp) {
        guard var s = shows[id], !s.isRemoved else { return }
        s.remove(now); let at = s.removedAt ?? now; shows.put(s)
        for var e in episodes.live where e.showID == id {
            if var q = queue.entries[e.id], !q.isRemoved { q.changedAt = max(q.changedAt, at); q.removedAt = at; queue.entries.put(q) }
            e.changedAt = max(e.changedAt, at); e.removedAt = at; episodes.put(e)
        }
    }
    public mutating func removeNote(_ id: String, now: Date = .stamp) {
        guard var n = notes[id], !n.isRemoved else { return }
        n.remove(now); notes.put(n)
    }
    /// Everything removed at exactly this moment comes back (Undo).
    public mutating func putBack(removedAt at: Date, now: Date = .stamp) {
        func go<T: Record>(_ t: inout Records<T>) { for i in t.items.indices where t.items[i].isRemoved && t.items[i].removedAt == at { t.items[i].putBack(now) } }
        go(&shows); go(&episodes); go(&notes); go(&queue.entries)
    }
    /// The episode is remembered (once) so that it can be queued, played and carry notes on every device.
    @discardableResult
    public mutating func remember(_ e: FeedEpisode, now: Date = .stamp) -> EpisodeMark {
        if var have = episodes[e.id] {
            if have.isRemoved { have.putBack(now); episodes.put(have) }
            return have
        }
        let m = EpisodeMark(e, now: now)
        episodes.put(m)
        return m
    }
}
