import Foundation

// What leaves the app for other apps (0.6). No disk, no screens: only the words, the names of the files and who is next.

public extension Paragon {
    /// A note as one line of plain words: PARAGON keeps an entry on one line.
    static func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    /// A task the way PARAGON writes one: the words, and the day after a ">".
    static func taskText(_ words: String, day: Date?, link: String, calendar: Calendar = .current) -> String {
        let w = oneLine(words)
        guard !w.isEmpty else { return "" }
        let date = day.map { d -> String in
            let c = calendar.dateComponents([.year, .month, .day], from: d)
            return String(format: " >%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        } ?? ""
        return w + " [Note](" + link + ")" + date
    }
    static func taskLink(_ text: String) -> String { captureLink(text) + "&target=inbox" }
    /// An entry that is a note, not a task.
    static func noteLink(_ text: String) -> String { captureLink(text) + "&target=inbox&note=1" }

    /// All notes of one episode as ONE entry: the episode, then each note with its time and the way back to it.
    static func digest(_ notes: [Note], calendar: Calendar = .current) -> String {
        guard let first = notes.min(by: { ($0.from, $0.id) < ($1.from, $1.id) }) else { return "" }
        let list = notes.sorted { ($0.from, $0.id) < ($1.from, $1.id) }.map { n in
            let own = [n.comment, n.ownWords].map(oneLine).filter { !$0.isEmpty && $0 != n.headline }.joined(separator: " / ")
            return "[" + TimeText.text(n.from) + "](" + n.link + ") " + oneLine(n.headline) + (own.isEmpty ? "" : " (my words: " + own + ")")
        }
        return ShareText.source(first, calendar: calendar) + ": " + list.joined(separator: " · ")
    }

    /// The notes that go to PARAGON by themselves now: kept after he switched it on, with their words, not sent yet.
    static func due(_ library: Library) -> [Note] {
        guard let since = library.settings.sendAllSince else { return [] }
        return library.liveNotes.filter { $0.pressedAt >= since && $0.sentAt == nil && $0.isFinished }.sorted { $0.pressedAt < $1.pressedAt }
    }
}

public extension Note {
    /// Nothing more comes by itself: the words are there, or only the sound can be kept.
    var isFinished: Bool { switch state { case .ready, .soundOnly: true; default: false } }
}

/// One line of PARAGON's waiting list (`capture-outbox.jsonl` in its shared folder), written the way PARAGON reads it.
/// The app only ever adds a line; PARAGON files it when it next opens.
public struct ParagonLine: Codable, Equatable, Sendable {
    struct Inbox: Codable, Equatable, Sendable { struct Nothing: Codable, Equatable, Sendable {}; var inbox = Nothing() }
    public var id: UUID
    public var text: String
    var target = Inbox()
    public var asTask: Bool
    public var createdAt: Date
    public var key: String
    public static let fileName = "capture-outbox.jsonl"
    public init(_ n: Note, calendar: Calendar = .current) {
        id = UUID(); text = Paragon.oneLine(ShareText.paragonText(n, calendar: calendar)); asTask = false; createdAt = n.pressedAt; key = "podcast-" + n.id
    }
    public func bytes() throws -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return try e.encode(self) + Data([0x0A])
    }
}

/// A book named in a note, for Reading Companion.
public enum BookTip {
    /// The titles the words name, each once.
    public static func titles(_ n: Note) -> [String] {
        var seen = Set<String>()
        return [n.shownWords, n.comment, n.ownWords].flatMap { Names.books($0.split(whereSeparator: \.isWhitespace).map(String.init)) }
            .filter { !$0.trimmed.isEmpty && seen.insert(Align.key($0)).inserted }
    }
    struct Wish: Codable, Equatable { var title: String; var author: String; var added: Double }
    /// Reading Companion's waiting list of wishes (`pending-wishes.json`) with one more; nil when the list there cannot be read:
    /// then it is left alone.
    public static func adding(title: String, author: String, to old: Data?, now: Date = Date()) -> Data? {
        var all: [Wish] = []
        if let old, !old.isEmpty { guard let there = try? JSONDecoder().decode([Wish].self, from: old) else { return nil }; all = there }
        let t = title.trimmed, a = author.trimmed
        guard !t.isEmpty else { return nil }
        if !all.contains(where: { $0.title == t && $0.author == a }) { all.append(Wish(title: t, author: a, added: now.timeIntervalSince1970)) }
        return try? JSONEncoder().encode(all)
    }
    public static let fileName = "pending-wishes.json"
}

/// Names for files and folders that every system and every sync service takes.
public enum FileName {
    public static func safe(_ text: String, limit: Int = 80) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]").union(.controlCharacters).union(.newlines)
        var t = text.components(separatedBy: bad).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while t.hasPrefix(".") { t.removeFirst() }
        t = String(t.prefix(limit)).trimmed
        while t.hasSuffix(".") { t.removeLast() }
        return t.isEmpty ? "No name" : t
    }
    /// Each name once: the second "Talk" is "Talk 2", also when only capitals differ.
    public static func once(_ name: String, _ used: inout Set<String>) -> String {
        var n = name, k = 2
        while !used.insert(n.lowercased()).inserted { n = name + " \(k)"; k += 1 }
        return n
    }
}

/// One Markdown file for each show, for Obsidian.
public enum ShowFile {
    /// Stands in every file the app made. A file without it is somebody else's and is never written.
    public static let mark = "made-by: AMS Podcast Notes"
    /// Everything from this heading on is his own and stays.
    public static let own = "## My own lines"
    public static func name(_ showTitle: String) -> String { FileName.safe(showTitle) + ".md" }
    /// What the file says now. `old` = the file as it stands; nil = there is none. The answer is nil when nothing is to be written:
    /// the file is not the app's, or it says the same already.
    public static func text(showID: String, title: String, notes: [Note], old: String?, calendar: Calendar = .current) -> String? {
        if let old, !belongs(old, to: showID) { return nil }
        if let old, lostHeading(old) { return nil }
        let kept = old.flatMap(ownPart) ?? own + "\n"
        // The top block with what he added to it (tags, properties) stays as it is.
        var t = (old.flatMap(top) ?? "---\n" + mark + "\nshow-id: " + showID + "\n---\n") + "\n# " + Paragon.oneLine(title) + "\n\nWritten by Podcast Notes. Your own lines go under the last heading; they stay.\n"
        for g in NoteGroups.byEpisode(notes) {
            t += "\n## " + Paragon.oneLine(g.episodeTitle) + (g.episodeDate.map { " (" + DayText.short($0, calendar: calendar) + ")" } ?? "") + "\n"
            for n in g.notes { t += "\n" + Markdown.note(n) }
        }
        t += "\n" + kept
        return t == old ? nil : t
    }
    public static func belongs(_ text: String, to showID: String) -> Bool {
        let head = (top(text) ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        return head.contains(mark) && head.contains("show-id: " + showID)
    }
    /// From "---" to the next "---", both with their line ends.
    private static func top(_ text: String) -> String? {
        guard text.hasPrefix("---\n"), let end = text.range(of: "\n---\n", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex) else { return nil }
        return String(text[..<end.upperBound])
    }
    /// From his heading on; also when he gave it another level or other capitals.
    private static func ownPart(_ text: String) -> String? {
        text.range(of: "(?im)^#{1,6}[ \\t]*my own lines[ \\t]*$", options: .regularExpression).map { String(text[$0.lowerBound...]) }
    }
    /// His heading is gone: nobody can tell which lines are his, so the file is left alone.
    public static func lostHeading(_ text: String) -> Bool { ownPart(text) == nil }
}

public enum Markdown {
    /// One note: its line with the time, the words as a quotation, his comment and his own words.
    public static func note(_ n: Note, sound: String? = nil) -> String {
        var t = "### " + TimeText.text(n.from) + " " + Paragon.oneLine(n.headline) + "\n"
        let words = n.shownWords.trimmed
        if !words.isEmpty { t += "\n" + words.components(separatedBy: "\n").map { $0.trimmed.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n") + "\n" }
        if !n.comment.trimmed.isEmpty { t += "\n**Said right after:** " + Paragon.oneLine(n.comment) + "\n" }
        // A "## My own lines" typed inside a note must not be taken for the heading of that name.
        if !n.ownWords.trimmed.isEmpty { t += "\n**My words:** " + n.ownWords.trimmed.components(separatedBy: "\n").map { $0.hasPrefix("#") ? "\\" + $0 : $0 }.joined(separator: "\n") + "\n" }
        t += "\n[Open the note](" + n.link + ")" + (sound.map { " · [Hear it](" + ($0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0) + ")" } ?? "") + "\n"
        return t
    }
}

/// Everything as one folder of plain files that any computer can open, without this app.
public enum PlainFolder {
    public struct File: Equatable, Sendable { public var path: String; public var text: String }
    /// A note's sound: the name in `Clips/` and where it goes in the folder.
    public struct Sound: Equatable, Sendable { public var clip: String; public var path: String }
    public static func name(now: Date, calendar: Calendar = .current) -> String { "Podcast Notes " + DayText.short(now, calendar: calendar) }
    /// One folder a show, in it one text a episode and a folder with the sounds; beside them the list of the shows.
    public static func content(_ library: Library, calendar: Calendar = .current) -> (files: [File], sounds: [Sound]) {
        var files: [File] = [], sounds: [Sound] = [], folders = Set<String>()
        for (_, notes) in Dictionary(grouping: library.liveNotes, by: \.showID).sorted(by: { $0.key < $1.key }) {
            let title = library.show(notes[0].showID)?.title ?? notes[0].showTitle
            let folder = FileName.once(FileName.safe(title), &folders)
            var names = Set<String>()
            for g in NoteGroups.byEpisode(notes) {
                let day = g.episodeDate.map { d -> String in let c = calendar.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d ", c.year ?? 0, c.month ?? 0, c.day ?? 0) } ?? ""
                var t = "# " + Paragon.oneLine(g.episodeTitle) + "\n\n" + Paragon.oneLine(title) + (g.episodeDate.map { ", " + DayText.short($0, calendar: calendar) } ?? "") + "\n"
                for n in g.notes {
                    let sound = !n.hasSound ? nil : "Sounds/" + n.id + ".m4a"
                    if let sound { sounds.append(Sound(clip: n.clipFile, path: folder + "/" + sound)) }
                    t += "\n" + Markdown.note(n, sound: sound)
                    if n.comment == NoteWords.commentAsSound {
                        sounds.append(Sound(clip: NoteWords.commentName(n.id), path: folder + "/Sounds/" + n.id + " comment.m4a"))
                        t += "\n[Hear what I said](Sounds/" + n.id + "%20comment.m4a)\n"
                    }
                }
                files.append(File(path: folder + "/" + FileName.once(day + FileName.safe(g.episodeTitle), &names) + ".md", text: t))
            }
        }
        let shows = library.liveShows.map { "- " + Paragon.oneLine($0.title) + "\n  " + $0.feed }.joined(separator: "\n")
        files.append(File(path: "My shows.md", text: "# My shows\n\n" + (shows.isEmpty ? "None." : shows) + "\n"))
        return (files, sounds)
    }
}

/// The words on a picture of a note.
public enum PictureWords {
    /// The words, cut at a whole word when they are too long for the picture.
    public static func quote(_ n: Note, limit: Int = 420) -> String {
        let t = Paragon.oneLine(n.shownWords)
        guard t.count > limit else { return t }
        let cut = t.prefix(limit)
        return String(cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut).trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + " …"
    }
}
