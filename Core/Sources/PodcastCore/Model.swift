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
    // Since 0.4.
    /// Its own speed; nil = the speed of all shows.
    public var speed: Double?
    /// So many seconds of its opening and of its end are jumped over.
    public var skipStart: Double
    public var skipEnd: Double
    // Since 0.7.
    /// The group he put it in ("Training"); empty = none.
    public var group: String
    /// The iPhone says when this show has a new episode.
    public var tells: Bool
    /// Every episode up to this day counts as played, unless it has a mark of its own.
    public var playedUpTo: Date?
    /// When he said so. The last word counts, so a safety copy brought back can take it back.
    public var playedSetAt: Date?
    /// When he last chose the group or the message: another device's newer feed data never undoes them.
    public var chosenAt: Date?

    /// The same show added on two devices is ONE show: its id comes from its feed address.
    public static func id(forFeed feed: String) -> String { "show_" + shortHash(Feed.normal(feed)) }

    public init(title: String, author: String = "", feed: String, artwork: String = "", language: String = "", downloadsBySelf: Bool = true, now: Date = .stamp) {
        id = Show.id(forFeed: feed); changedAt = now; addedAt = now
        self.title = title; self.author = author; self.feed = feed; self.artwork = artwork; self.language = language; self.downloadsBySelf = downloadsBySelf; skipStart = 0; skipEnd = 0; group = ""; tells = false
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, changedAt, removedAt, putBackAt, title, author, feed, artwork, language, downloadsBySelf, addedAt, speed, skipStart, skipEnd, group, tells, playedUpTo, playedSetAt, chosenAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        title = try c.get(.title, ""); author = try c.get(.author, ""); feed = try c.get(.feed, ""); artwork = try c.get(.artwork, "")
        language = try c.get(.language, ""); downloadsBySelf = try c.get(.downloadsBySelf, true); addedAt = try c.get(.addedAt, changedAt)
        speed = try c.opt(.speed); skipStart = try c.get(.skipStart, 0); skipEnd = try c.get(.skipEnd, 0)
        group = try c.get(.group, ""); tells = try c.get(.tells, false); playedUpTo = try c.opt(.playedUpTo); playedSetAt = try c.opt(.playedSetAt); chosenAt = try c.opt(.chosenAt)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(title, forKey: .title); try c.encode(author, forKey: .author); try c.encode(feed, forKey: .feed); try c.encode(artwork, forKey: .artwork)
        try c.encode(language, forKey: .language); try c.encode(downloadsBySelf, forKey: .downloadsBySelf); try c.encode(addedAt, forKey: .addedAt)
        try c.encodeIfPresent(speed, forKey: .speed); if skipStart > 0 { try c.encode(skipStart, forKey: .skipStart) }; if skipEnd > 0 { try c.encode(skipEnd, forKey: .skipEnd) }
        if !group.isEmpty { try c.encode(group, forKey: .group) }; if tells { try c.encode(tells, forKey: .tells) }; try c.encodeIfPresent(playedUpTo, forKey: .playedUpTo); try c.encodeIfPresent(playedSetAt, forKey: .playedSetAt); try c.encodeIfPresent(chosenAt, forKey: .chosenAt)
        try e.write(extra)
    }
    public func taking(from older: Show) -> Show {
        var out = self
        if (older.chosenAt ?? .distantPast) > (chosenAt ?? .distantPast) { out.group = older.group; out.tells = older.tells; out.chosenAt = older.chosenAt }
        if (older.playedSetAt ?? .distantPast) > (playedSetAt ?? .distantPast) { out.playedUpTo = older.playedUpTo; out.playedSetAt = older.playedSetAt }
        return out
    }
    public mutating func stampAll(_ now: Date) { changedAt = now; chosenAt = now; playedSetAt = now }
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
    /// Its sound was removed after a year (since 0.8); the words stay.
    public var soundGoneAt: Date?
    public var hasSound: Bool { !clipFile.isEmpty && soundGoneAt == nil }
    // Since 0.3. The first four belong to the words group.
    /// Which part of the episode the sound file holds: a little more than the note keeps, so that it can start and end
    /// with a sentence. nil in a note from before 0.3: the file holds exactly `from` … `to`.
    public var clipFrom: Double?
    public var clipTo: Double?
    /// When each word begins (`TimedWord.pack`), in the sound file's own time.
    public var wordTimes: String
    /// The words are the show's own transcript.
    public var fromShow: Bool
    /// A title he gave the note, with its own time.
    public var title: String
    public var titleAt: Date
    /// The words as he corrected them, with their own time. The heard words stay beside them.
    public var fixedWords: String
    public var fixedAt: Date
    // Since 0.5.
    /// Kept and not looked at yet. A note from before 0.5 counts as looked at. Once looked at anywhere, it stays so.
    public var isNew: Bool
    /// He is done with it: it left the list for the archive. With its own time.
    public var archived: Bool
    public var archivedAt: Date
    /// When the app handed it to PARAGON by itself (since 0.6): that happens once, whichever device does it.
    public var sentAt: Date?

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
        wordTimes = ""; fromShow = false; title = ""; titleAt = Note.never; fixedWords = ""; fixedAt = Note.never
        isNew = true; archived = false; archivedAt = Note.never
    }
    private static let never = Date(timeIntervalSince1970: 0)
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, changedAt, removedAt, putBackAt, showID, showTitle, episodeKey, episodeTitle, episodeDate, from, to, pressedAt
        case state, stateWhy, language, words, summary, comment, wordsChangedAt, ownWords, ownChangedAt, clipFile, soundGoneAt
        case clipFrom, clipTo, wordTimes, fromShow, title, titleAt, fixedWords, fixedAt, isNew, archived, archivedAt, sentAt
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
        clipFile = try c.get(.clipFile, ""); soundGoneAt = try c.opt(.soundGoneAt)
        clipFrom = try c.opt(.clipFrom); clipTo = try c.opt(.clipTo); wordTimes = try c.get(.wordTimes, ""); fromShow = try c.get(.fromShow, false)
        title = try c.get(.title, ""); titleAt = try c.get(.titleAt, Note.never); fixedWords = try c.get(.fixedWords, ""); fixedAt = try c.get(.fixedAt, Note.never)
        isNew = try c.get(.isNew, false); archived = try c.get(.archived, false); archivedAt = try c.get(.archivedAt, Note.never); sentAt = try c.opt(.sentAt)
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
        try c.encode(clipFile, forKey: .clipFile); try c.encodeIfPresent(soundGoneAt, forKey: .soundGoneAt)
        try c.encodeIfPresent(clipFrom, forKey: .clipFrom); try c.encodeIfPresent(clipTo, forKey: .clipTo)
        if !wordTimes.isEmpty { try c.encode(wordTimes, forKey: .wordTimes) }
        if fromShow { try c.encode(fromShow, forKey: .fromShow) }
        if titleAt > Note.never { try c.encode(title, forKey: .title); try c.encode(titleAt, forKey: .titleAt) }
        if fixedAt > Note.never { try c.encode(fixedWords, forKey: .fixedWords); try c.encode(fixedAt, forKey: .fixedAt) }
        if isNew { try c.encode(isNew, forKey: .isNew) }
        if archivedAt > Note.never { try c.encode(archived, forKey: .archived); try c.encode(archivedAt, forKey: .archivedAt) }
        try c.encodeIfPresent(sentAt, forKey: .sentAt)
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
    /// The iPhone has heard the sound: the words from the sentence he was in to the end of the last one, in paragraphs,
    /// with their times. A correction he had made of older words is gone with them (he was asked).
    /// Returns false, and changes nothing, when nothing was heard.
    @discardableResult
    public mutating func setHeard(_ heard: [TimedWord], language: String, fromShow: Bool = false, now: Date = .stamp) -> Bool {
        let begin = clipFrom ?? from, end = max(begin, clipTo ?? to)
        // Only a file that holds more than the note can be fitted to the sentences.
        let fits = clipFrom != nil && clipTo != nil
        guard !heard.isEmpty, let r = fits ? Sentences.range(heard, from: from - begin, to: to - begin, atStart: begin < 0.5) : 0...(heard.count - 1) else { return false }
        // An engine that gave no times: the words cannot be fitted, so the note is all of the file, and no word can be tapped.
        guard heard.count < 2 || heard[heard.count - 1].start - heard[0].start > Double(heard.count) * 0.05 else {
            if fits { from = begin; to = end }
            setWords(state: .makingWords, words: heard.map(\.text).joined(separator: " "), language: language, now: now)
            wordTimes = ""; self.fromShow = fromShow
            if !fixedWords.isEmpty { fixedWords = ""; fixedAt = changedAt }
            return true
        }
        let kept = Array(heard[r])
        if fits {
            let before = r.lowerBound > 0 ? heard[r.lowerBound - 1].end : 0, after = r.upperBound + 1 < heard.count ? heard[r.upperBound + 1].start : end - begin
            let a = begin + max(min(before, kept[0].start), kept[0].start - 0.2), z = begin + min(max(after, kept[kept.count - 1].end), kept[kept.count - 1].end + 0.3)
            from = max(begin, a); to = min(end, max(z, from + 0.5))
        }
        let text = Sentences.paragraphs(kept)
        setWords(state: .makingWords, words: text, language: language, now: now)
        wordTimes = TimedWord.pack(kept); self.fromShow = fromShow
        if !fixedWords.isEmpty { fixedWords = ""; fixedAt = changedAt }
        return true
    }
    /// A second press right after the first: the note begins half a minute earlier. Only while its sound is not cut yet.
    public mutating func goFurtherBack(_ seconds: Double, now: Date = .stamp) -> Bool {
        guard state == .waitingForSound, clipFile.isEmpty, from > 0, to - from < Press.longest else { return false }
        from = max(0, from - seconds)
        touch(now); wordsChangedAt = changedAt
        return true
    }
    /// A title of his own; empty = the app's line again.
    public mutating func setTitle(_ text: String, now: Date = .stamp) {
        guard text.trimmed != title else { return }
        title = text.trimmed
        touch(now); titleAt = changedAt
    }
    /// The words as he corrected them; the same as the heard ones (or empty) = no correction.
    public mutating func setFixedWords(_ text: String, now: Date = .stamp) {
        let t = text.trimmed == words.trimmed ? "" : text.trimmed
        guard t != fixedWords else { return }
        fixedWords = t
        touch(now); fixedAt = changedAt
    }
    /// He opened it.
    public mutating func look(now: Date = .stamp) {
        guard isNew else { return }
        isNew = false
        touch(now)
    }
    /// It was handed to PARAGON by itself.
    public mutating func setSent(now: Date = .stamp) {
        guard sentAt == nil else { return }
        touch(now); sentAt = changedAt
    }
    /// Into the archive, or back into the list.
    public mutating func setArchived(_ on: Bool, now: Date = .stamp) {
        guard on != archived else { return }
        archived = on
        touch(now); archivedAt = changedAt
    }
    /// The words to show, search and send: corrected ones first.
    public var shownWords: String { fixedWords.trimmed.isEmpty ? words : fixedWords }
    /// The one line, with the names put right that he corrected in the words.
    public var shownSummary: String { fixedWords.trimmed.isEmpty ? summary : NameFix.apply(NameFix.learned(from: words, to: fixedWords), to: summary) }
    /// The shown words with their times in the sound file; nil when the note has no times (made before 0.3).
    public var timedWords: [TimedWord]? {
        guard let heard = TimedWord.unpack(wordTimes, for: words, end: to - (clipFrom ?? from)) else { return nil }
        guard !fixedWords.trimmed.isEmpty else { return heard }
        return Align.times(for: fixedWords.split(whereSeparator: \.isWhitespace).map(String.init), from: heard)
    }
    /// The part of the sound file the note plays, in the file's own time; nil = all of it.
    public var clipPart: (from: Double, to: Double)? { clipFrom.map { (max(0, from - $0), max(0, to - $0)) } }

    /// The words group and his own words each go by their own time, whichever copy is newer as a whole.
    public func taking(from older: Note) -> Note {
        var out = self
        if older.wordsChangedAt > wordsChangedAt {
            out.state = older.state; out.language = older.language; out.words = older.words; out.summary = older.summary
            out.comment = older.comment; out.wordsChangedAt = older.wordsChangedAt
            out.from = older.from; out.to = older.to; out.wordTimes = older.wordTimes; out.fromShow = older.fromShow
            if out.clipFile.isEmpty || !older.clipFile.isEmpty { out.clipFile = older.clipFile; out.clipFrom = older.clipFrom; out.clipTo = older.clipTo }
        }
        // An iPhone still on 0.2 took over the words but not what belongs to them since 0.3: it comes back from the other copy.
        if older.wordsChangedAt == wordsChangedAt, clipFrom == nil, older.clipFrom != nil, older.words == words {
            out.from = older.from; out.to = older.to; out.clipFrom = older.clipFrom; out.clipTo = older.clipTo
            out.wordTimes = older.wordTimes; out.fromShow = older.fromShow
        }
        if older.titleAt > titleAt { out.title = older.title; out.titleAt = older.titleAt }
        if older.fixedAt > fixedAt { out.fixedWords = older.fixedWords; out.fixedAt = older.fixedAt }
        if older.ownChangedAt > ownChangedAt { out.ownWords = older.ownWords; out.ownChangedAt = older.ownChangedAt }
        if older.archivedAt > archivedAt { out.archived = older.archived; out.archivedAt = older.archivedAt }
        out.isNew = isNew && older.isNew
        out.soundGoneAt = [soundGoneAt, older.soundGoneAt].compactMap { $0 }.max()
        out.sentAt = [sentAt, older.sentAt].compactMap { $0 }.min()
        return out
    }
    public mutating func stampAll(_ now: Date) { changedAt = now; wordsChangedAt = now; ownChangedAt = now; titleAt = now; fixedAt = now; archivedAt = now }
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
    /// 0.8 … 3: the speed of every show without one of its own.
    public var speed: Double
    /// A voice says "Kept".
    public var sayKept: Bool
    /// After the press the podcast pauses and listens for his comment.
    public var askComment: Bool
    /// The newest episodes kept on the iPhone, per show.
    public var downloadsPerShow: Int
    /// The length the sleep timer starts with.
    public var sleepMinutes: Int

    /// A short buzz on the iPhone when a note is kept.
    public var buzz: Bool
    /// Which press keeps: false = triple press (the watch's back button) keeps and double press (the skip button) jumps; true = the other way round.
    public var doubleKeeps: Bool
    // Since 0.4.
    /// How far the two jump buttons go, in seconds (`Jump.choices`).
    public var jumpBack: Int
    public var jumpAhead: Int
    /// After a pause the podcast starts so many seconds earlier.
    public var stepBack: Int
    public var skipSilence: Bool
    public var clearVoices: Bool
    public var sameLoudness: Bool
    /// `MobileDownloads`; a word a newer version adds counts as "never" here and stays in the file.
    public var mobile: String
    /// Notes stand by date instead of by episode (since 0.5).
    public var notesByDate: Bool
    // Since 0.6.
    /// Every note kept after this moment goes to PARAGON by itself; nil = off.
    public var sendAllSince: Date?
    /// Anna's phone number or Apple account address, for the button with her name.
    public var anna: String
    // Since 0.7.
    /// `ShowOrder`; a word a newer version adds counts as "by name" here and stays in the file.
    public var showOrder: String
    /// Shows stand as a grid of covers.
    public var showGrid: Bool
    // Since 0.8.
    /// Part → colour (`PaintPart`, `PaintName`); empty = the first colours.
    public var colours: [String: String]
    public var evening: Bool
    public var eveningFrom: Int
    /// The sound of a note goes after a year, its words stay.
    public var soundsForAYear: Bool
    public var mobileDownloads: MobileDownloads { MobileDownloads(rawValue: mobile) ?? .never }

    public static let speeds: ClosedRange<Double> = 0.8...3
    public init(now: Date = Date(timeIntervalSince1970: 0)) {
        changedAt = now; secondsBefore = 30; secondsAfter = 15; speed = 1; sayKept = true; askComment = true; downloadsPerShow = 3; sleepMinutes = 30; buzz = true; doubleKeeps = false
        jumpBack = 15; jumpAhead = 30; stepBack = 3; skipSilence = false; clearVoices = false; sameLoudness = true; mobile = MobileDownloads.never.rawValue; notesByDate = false
        sendAllSince = nil; anna = ""; showOrder = ShowOrder.name.rawValue; showGrid = false; colours = [:]; evening = false; eveningFrom = 20; soundsForAYear = false
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case changedAt, secondsBefore, secondsAfter, speed, sayKept, askComment, downloadsPerShow, sleepMinutes, buzz, doubleKeeps, jumpBack, jumpAhead, stepBack, skipSilence, clearVoices, sameLoudness, mobile, notesByDate, sendAllSince, anna, showOrder, showGrid, colours, evening, eveningFrom, soundsForAYear }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), std = AppSettings()
        changedAt = try c.get(.changedAt, std.changedAt)
        secondsBefore = try c.get(.secondsBefore, std.secondsBefore); secondsAfter = try c.get(.secondsAfter, std.secondsAfter)
        speed = try c.get(.speed, std.speed); sayKept = try c.get(.sayKept, std.sayKept); askComment = try c.get(.askComment, std.askComment)
        downloadsPerShow = try c.get(.downloadsPerShow, std.downloadsPerShow); sleepMinutes = try c.get(.sleepMinutes, std.sleepMinutes)
        buzz = try c.get(.buzz, std.buzz); doubleKeeps = try c.get(.doubleKeeps, std.doubleKeeps)
        jumpBack = Jump.tidy(try c.get(.jumpBack, std.jumpBack)); jumpAhead = Jump.tidy(try c.get(.jumpAhead, std.jumpAhead)); stepBack = try c.get(.stepBack, std.stepBack)
        skipSilence = try c.get(.skipSilence, std.skipSilence); clearVoices = try c.get(.clearVoices, std.clearVoices); sameLoudness = try c.get(.sameLoudness, std.sameLoudness)
        mobile = try c.get(.mobile, std.mobile); notesByDate = try c.get(.notesByDate, std.notesByDate)
        sendAllSince = try c.opt(.sendAllSince); anna = try c.get(.anna, ""); showOrder = try c.get(.showOrder, std.showOrder); showGrid = try c.get(.showGrid, false)
        colours = try c.get(.colours, [:]); evening = try c.get(.evening, false); eveningFrom = try c.get(.eveningFrom, std.eveningFrom); soundsForAYear = try c.get(.soundsForAYear, false)
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(changedAt, forKey: .changedAt); try c.encode(secondsBefore, forKey: .secondsBefore); try c.encode(secondsAfter, forKey: .secondsAfter)
        try c.encode(speed, forKey: .speed); try c.encode(sayKept, forKey: .sayKept); try c.encode(askComment, forKey: .askComment)
        try c.encode(downloadsPerShow, forKey: .downloadsPerShow); try c.encode(sleepMinutes, forKey: .sleepMinutes)
        try c.encode(buzz, forKey: .buzz); try c.encode(doubleKeeps, forKey: .doubleKeeps)
        try c.encode(jumpBack, forKey: .jumpBack); try c.encode(jumpAhead, forKey: .jumpAhead); try c.encode(stepBack, forKey: .stepBack)
        try c.encode(skipSilence, forKey: .skipSilence); try c.encode(clearVoices, forKey: .clearVoices); try c.encode(sameLoudness, forKey: .sameLoudness); try c.encode(mobile, forKey: .mobile); try c.encode(notesByDate, forKey: .notesByDate)
        try c.encodeIfPresent(sendAllSince, forKey: .sendAllSince); if !anna.isEmpty { try c.encode(anna, forKey: .anna) }
        if showOrder != ShowOrder.name.rawValue { try c.encode(showOrder, forKey: .showOrder) }; if showGrid { try c.encode(showGrid, forKey: .showGrid) }
        if !colours.isEmpty { try c.encode(colours, forKey: .colours) }; if evening { try c.encode(evening, forKey: .evening) }; if eveningFrom != 20 { try c.encode(eveningFrom, forKey: .eveningFrom) }; if soundsForAYear { try c.encode(soundsForAYear, forKey: .soundsForAYear) }
        try e.write(extra)
    }
    /// A speed he can really have: inside 0.8 … 3, in steps of 0.1.
    public static func speed(_ wanted: Double) -> Double { (min(max(wanted, speeds.lowerBound), speeds.upperBound) * 10).rounded() / 10 }
}

// MARK: - The whole file

public struct Library: Codable, Equatable, Sendable {
    /// Raised by one whenever a stored field is added.
    public static let currentFormat = 7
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
    /// Names he taught the app (since 0.3).
    public var names: Records<NameFix>

    public init(shows: [Show] = [], episodes: [EpisodeMark] = [], notes: [Note] = [], queue: [QueueEntry] = [], settings: AppSettings = AppSettings(), names: [NameFix] = []) {
        format = Library.currentFormat; least = Library.leastFormat
        self.shows = Records(shows); self.episodes = Records(episodes); self.notes = Records(notes); self.queue = Queue(Records(queue)); self.settings = settings; self.names = Records(names)
    }
    enum CodingKeys: String, CodingKey, CaseIterable { case format, least, shows, episodes, notes, queue, settings, names }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1); least = try c.opt(.least)
        shows = try c.get(.shows, Records()); episodes = try c.get(.episodes, Records()); notes = try c.get(.notes, Records())
        queue = Queue(try c.get(.queue, Records())); settings = try c.get(.settings, AppSettings())
        names = try c.get(.names, Records())
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format); try c.encodeIfPresent(least, forKey: .least)
        try c.encode(shows, forKey: .shows); try c.encode(episodes, forKey: .episodes); try c.encode(notes, forKey: .notes)
        try c.encode(queue.entries, forKey: .queue); try c.encode(settings, forKey: .settings); try c.encode(names, forKey: .names)
        try e.write(extra)
    }

    /// A file only a newer version understands: this version shows it but never writes over it.
    public var isFromNewerVersion: Bool { (least ?? format) > Library.currentFormat }

    /// Two copies of the library, record by record. The same answer whichever copy is given first.
    public static func merged(_ a: Library, _ b: Library) -> Library {
        var out = a
        out.format = max(a.format, b.format)
        out.least = [a.least, b.least].compactMap { $0 }.max()
        out.shows = .merged(a.shows, b.shows); out.episodes = .merged(a.episodes, b.episodes); out.notes = .merged(a.notes, b.notes); out.names = .merged(a.names, b.names)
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
    /// The speed a show plays at: its own, else the one of all shows.
    public func speed(forShow id: String?) -> Double { AppSettings.speed(id.flatMap { show($0)?.speed } ?? settings.speed) }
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
    /// Several at once, all with the very same moment, so that one Undo brings them all back.
    public mutating func removeNotes(_ ids: [String], now: Date = .stamp) {
        let list = ids.compactMap { note($0) }
        let at = list.map { $0.changedAt.addingTimeInterval(0.001).toMillisecond }.reduce(now, max)
        for var n in list { n.remove(at); notes.put(n) }
    }
    public mutating func putBackNotes(_ ids: [String], now: Date = .stamp) {
        for id in ids { if var n = notes[id], n.isRemoved { n.putBack(now); notes.put(n) } }
    }
    public mutating func archive(_ ids: [String], _ on: Bool, now: Date = .stamp) {
        for id in ids { if var n = note(id) { n.setArchived(on, now: now); notes.put(n) } }
    }
    /// The names he taught, by the alphabet.
    public var liveNames: [NameFix] { names.live.sorted { $0.right.localizedStandardCompare($1.right) == .orderedAscending } }
    /// Teaches a name; one that is heard the same way already takes the new spelling.
    public mutating func teach(_ fix: NameFix, now: Date = .stamp) {
        guard !fix.right.trimmed.isEmpty else { return }
        if var have = names.live.first(where: { $0.id == fix.id || (!fix.heard.isEmpty && Align.key($0.heard) == Align.key(fix.heard)) }) {
            guard have.heard != fix.heard || have.right != fix.right else { return }
            have.heard = fix.heard; have.right = fix.right; have.touch(now); names.put(have)
        } else { names.put(fix) }
    }
    public mutating func removeName(_ id: String, now: Date = .stamp) {
        guard var n = names[id], !n.isRemoved else { return }
        n.remove(now); names.put(n)
    }
    /// Everything removed at exactly this moment comes back (Undo).
    public mutating func putBack(removedAt at: Date, now: Date = .stamp) {
        func go<T: Record>(_ t: inout Records<T>) { for i in t.items.indices where t.items[i].isRemoved && t.items[i].removedAt == at { t.items[i].putBack(now) } }
        go(&shows); go(&episodes); go(&notes); go(&queue.entries); go(&names)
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
