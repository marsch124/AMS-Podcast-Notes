import Foundation

/// A name (or any word) he taught the app: what it hears, and what it should write.
public struct NameFix: Record, Sendable {
    public var id: String
    public var changedAt: Date
    public var removedAt: Date?
    public var putBackAt: Date?
    public var extra: Extra = [:]
    /// What the iPhone writes when it hears it wrong; may be empty: then the name is only one to listen for.
    public var heard: String
    public var right: String
    public init(id: String = newID("name"), heard: String, right: String, now: Date = .stamp) { self.id = id; self.heard = heard.trimmed; self.right = right.trimmed; changedAt = now }
    enum CodingKeys: String, CodingKey, CaseIterable { case id, changedAt, removedAt, putBackAt, heard, right }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        changedAt = try c.get(.changedAt, Date(timeIntervalSince1970: 0)); removedAt = try c.opt(.removedAt); putBackAt = try c.opt(.putBackAt)
        heard = try c.get(.heard, ""); right = try c.get(.right, "")
        extra = try d.extra(besides: CodingKeys.self)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(changedAt, forKey: .changedAt); try c.encodeIfPresent(removedAt, forKey: .removedAt); try c.encodeIfPresent(putBackAt, forKey: .putBackAt)
        try c.encode(heard, forKey: .heard); try c.encode(right, forKey: .right)
        try e.write(extra)
    }

    private static func parts(_ s: String) -> [String] { s.split(whereSeparator: \.isWhitespace).map(String.init) }
    /// The heard words with every taught name put right: whole words only, big or small letters alike. The comma or full
    /// stop after a word stays, and so does the time.
    public static func apply(_ fixes: [NameFix], to words: [TimedWord]) -> [TimedWord] {
        let list = fixes.map { (parts($0.heard).map(Align.key), parts($0.right)) }
            .filter { !$0.0.isEmpty && $0.0.allSatisfy { !$0.isEmpty } && !$0.1.isEmpty }.sorted { $0.0.count > $1.0.count }
        guard !list.isEmpty else { return words }
        let keys = words.map { Align.key($0.text) }
        var out: [TimedWord] = [], i = 0
        while i < words.count {
            guard let hit = list.first(where: { i + $0.0.count <= keys.count && Array(keys[i..<(i + $0.0.count)]) == $0.0 }) else { out.append(words[i]); i += 1; continue }
            let last = i + hit.0.count - 1, from = words[i].start, to = words[last].end, n = Double(hit.1.count)
            let front = words[i].text.prefix { !$0.isLetter && !$0.isNumber }
            let back = String(words[last].text.reversed().prefix { !$0.isLetter && !$0.isNumber }.reversed())
            for (k, w) in hit.1.enumerated() {
                out.append(TimedWord((k == 0 ? front : "") + w + (k == hit.1.count - 1 ? back : ""), from + (to - from) * Double(k) / n, from + (to - from) * Double(k + 1) / n))
            }
            i = last + 1
        }
        return out
    }
    /// The same for a text without times; its spaces and new lines stay.
    public static func apply(_ fixes: [NameFix], to text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let words = parts(line).map { TimedWord($0, 0, 0) }, fixed = apply(fixes, to: words)
            return fixed == words ? line : fixed.map(\.text).joined(separator: " ")
        }.joined(separator: "\n")
    }

    private static let common = Set("""
        a an the he she it we you they i im its his her our my your their this that these those there here then than when where what who why how
        and but or so if in on at to of for from with by as is are was were be been do does did has have had not no yes well now just also because
        all some one two every after before while maybe
        han hon den det de vi ni jag du en ett och men eller så om i på till av för från med som är var har hade inte nej ja nu bara också där här när vad vem
        varför hur alla några man sen sedan efter innan
        er sie es wir ihr ich du der die das ein eine und aber oder so wenn in an auf zu von für mit als ist sind war waren hat haben nicht nein ja jetzt nur
        auch da hier dann wann wo was wer warum wie alle einige man nach vor
        """.split(whereSeparator: \.isWhitespace).map { Align.key(String($0)) })
    /// What a correction can teach: a word or two that became a name: a capital letter, and not one of
    /// the everyday words that only have one because a sentence begins. At most three.
    public static func learned(from old: String, to new: String) -> [NameFix] {
        let a = parts(old), b = parts(new), pairs = Align.pairs(a.map(Align.key), b.map(Align.key)) + [(a.count, b.count)]
        var out: [NameFix] = [], i = 0, j = 0
        func bare(_ list: ArraySlice<String>) -> String {
            list.joined(separator: " ").trimmingCharacters(in: CharacterSet.letters.union(.decimalDigits).inverted)
        }
        for p in pairs {
            let x = a[i..<p.a], y = b[j..<p.b], begins = j == 0 || Sentences.ends(b[j - 1])
            i = p.a + 1; j = p.b + 1
            guard (1...3).contains(x.count), (1...3).contains(y.count) else { continue }
            let heard = bare(x), right = bare(y)
            guard heard.count >= 2, right.count >= 2, y.enumerated().contains(where: { k, w in w.first { $0.isLetter }?.isUppercase == true && Align.key(w).count >= 2 && !(k == 0 && begins && common.contains(Align.key(w))) }), Align.key(heard) != Align.key(right) else { continue }
            if !out.contains(where: { Align.key($0.heard) == Align.key(heard) }) { out.append(NameFix(heard: heard, right: right)) }
            if out.count == 3 { break }
        }
        return out
    }
}

/// Names of people and books in the words, so that they can stand out.
public enum Names {
    /// Which words belong to one of these names (a name may be several words).
    public static func marks(_ words: [String], names: [String]) -> Set<Int> {
        let keys = words.map(Align.key)
        var out = Set<Int>()
        for name in names {
            let n = name.split(whereSeparator: \.isWhitespace).map { Align.key(String($0)) }.filter { !$0.isEmpty }
            guard !n.isEmpty, n.count <= keys.count else { continue }
            for i in 0...(keys.count - n.count) where matches(words, keys, i, n) { out.formUnion(i..<(i + n.count)) }
        }
        return out
    }
    /// The same letters, "Lind's" for "Lind" too, and a capital letter: "will" is not the name Will.
    private static func matches(_ words: [String], _ keys: [String], _ i: Int, _ n: [String]) -> Bool {
        for k in n.indices {
            let w = keys[i + k]
            guard w == n[k] || (k == n.count - 1 && w == n[k] + "s") else { return false }
        }
        return words[i].first { $0.isLetter || $0.isNumber }.map { $0.isUppercase || $0.isNumber } ?? false
    }

    private static let bookWords: Set<String> = ["book", "novel", "memoir", "bok", "boken", "romanen", "buch", "roman"]
    private static let small: Set<String> = ["of", "the", "and", "a", "an", "to", "in", "on", "for", "och", "i", "en", "ett", "det", "som", "und", "der", "die", "das", "von", "im"]
    private static let between: Set<String> = ["called", "titled", "named", "som", "heter", "namens", "is"]
    /// Titles of books, by how they are said: in quotation marks, or with capital letters right after "the book" ("boken", "das Buch").
    public static func books(_ words: [String]) -> [String] {
        var out: [String] = []
        func capital(_ w: String) -> Bool { w.first { $0.isLetter }?.isUppercase ?? false }
        func bare(_ w: String) -> String { w.trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }
        for i in words.indices {
            if let f = words[i].first, "“„\"»".contains(f), let end = words[i...].prefix(9).firstIndex(where: { $0.contains { "”“\"«".contains($0) } && ($0 != words[i] || $0.dropFirst().contains { "”“\"«".contains($0) }) }) {
                let t = words[i...end].map(bare)
                if t.filter(capital).count >= 1, t.count >= 2 || capital(t[0]) { out.append(t.joined(separator: " ")) }
            }
            guard bookWords.contains(Align.key(words[i])), !Sentences.ends(words[i]) else { continue }
            var j = i + 1
            if j < words.count, between.contains(Align.key(words[j])) { j += 1 }
            var title: [String] = []
            while j < words.count, title.count < 8 {
                let w = words[j]
                guard capital(w) || (!title.isEmpty && small.contains(Align.key(w))) else { break }
                title.append(bare(w)); j += 1
                if w.last.map({ ".,!?;:".contains($0) }) ?? false { break }
            }
            while let l = title.last, !capital(l) { title.removeLast() }
            if !title.isEmpty { out.append(title.joined(separator: " ")) }
        }
        return out
    }
    /// For a language Apple's name finder does not know (Swedish): two or three words with a capital letter in a row,
    /// the first not at the start of a sentence.
    public static func byCapitals(_ words: [String]) -> [String] {
        var out: [String] = [], run: [String] = []
        func close() { if (2...3).contains(run.count) { out.append(run.joined(separator: " ")) }; run = [] }
        for (i, w) in words.enumerated() {
            let starts = i == 0 || Sentences.ends(words[i - 1])
            if w.first?.isUppercase == true, w.dropFirst().contains(where: \.isLowercase), !(starts && run.isEmpty) {
                run.append(w.trimmingCharacters(in: CharacterSet.alphanumerics.inverted))
                if w.last?.isLetter == false { close() }
            } else { close() }
        }
        close()
        return out
    }
}
