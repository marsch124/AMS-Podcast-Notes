import Foundation

// Words that know when they were said. Everything here is a rule without disk or screens (WordsTests).

/// One word (with its comma or full stop) and when it was said, in seconds of the sound file.
public struct TimedWord: Equatable, Sendable {
    public var text: String
    public var start: Double
    public var end: Double
    public init(_ text: String, _ start: Double, _ end: Double) { self.text = text; self.start = start; self.end = max(start, end) }

    /// The engine's pieces ("Hal", "den said", " so.") as whole words. A piece without a time takes its neighbours'.
    /// A word cut into two pieces (no space between) is one word again.
    public static func words(from pieces: [(text: String, start: Double?, end: Double?)]) -> [TimedWord] {
        var out: [TimedWord] = [], open = false, last = 0.0
        for p in pieces {
            let start = max(last, p.start ?? last), end = max(start, p.end ?? start)
            last = end
            guard !p.text.isEmpty else { continue }
            let parts = p.text.split(whereSeparator: \.isWhitespace).map(String.init)
            let letters = Double(max(1, parts.reduce(0) { $0 + $1.count }))
            var at = start
            for (i, w) in parts.enumerated() {
                let stop = at + (end - start) * Double(w.count) / letters
                if i == 0, open, p.text.first?.isWhitespace == false, var before = out.popLast() {
                    before.text += w; before.end = max(before.end, stop); out.append(before)
                } else { out.append(TimedWord(w, at, stop)) }
                at = stop
            }
            open = p.text.last?.isWhitespace == false
        }
        return out
    }

    /// The times as they are kept in a note: when each word begins, in tenths of a second, each counted from the one
    /// before ("3 4 2 11"). Small, and useless without the words it belongs to.
    public static func pack(_ words: [TimedWord]) -> String {
        var last = 0
        return words.map { w in let t = max(last, Int((w.start * 10).rounded())); defer { last = t }; return String(t - last) }.joined(separator: " ")
    }
    /// The words of `text` with their times; nil when the times do not belong to it.
    public static func unpack(_ times: String, for text: String, end: Double) -> [TimedWord]? {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init), steps = times.split(separator: " ").map { Int($0) }
        guard !words.isEmpty, words.count == steps.count, steps.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        var t = 0
        let starts = steps.map { s -> Double in t += s ?? 0; return Double(t) / 10 }
        return words.indices.map { TimedWord(words[$0], starts[$0], $0 + 1 < starts.count ? starts[$0 + 1] : max(end, starts[$0])) }
    }
    /// Which word is being said at `time`; nil before the first.
    public static func index(at time: Double, in words: [TimedWord]) -> Int? { words.lastIndex { $0.start <= time + 0.05 } }
}

public enum Sentences {
    private static let short: Set<String> = ["dr", "mr", "mrs", "ms", "prof", "st", "vs", "etc", "ca", "bzw", "usw", "nr", "resp", "kl", "bl", "jr", "sr"]
    /// Does this word end a sentence? Not after "Dr.", "e.g.", a single letter or "3.".
    public static func ends(_ word: String) -> Bool {
        var w = Substring(word)
        while let l = w.last, "\"”“’')]»«".contains(l) { w.removeLast() }
        guard let mark = w.last, ".!?…".contains(mark) else { return false }
        guard mark == "." else { return true }
        let body = w.dropLast().drop { !$0.isLetter && !$0.isNumber }
        if body.count <= 1 || body.contains(".") || short.contains(body.lowercased()) { return false }
        return !(body.count <= 2 && body.allSatisfy(\.isNumber))
    }
    /// The places where one sentence ends and the next begins: index of each word that ends one. An engine that
    /// writes no full stops at all: a pause of 0.7 seconds is the end of a sentence.
    public static func ending(_ words: [TimedWord]) -> [Int] {
        let marked = words.indices.filter { ends(words[$0].text) }
        if !marked.isEmpty { return marked }
        return words.indices.dropLast().filter { pause(before: $0 + 1, in: words) >= 0.7 }
    }
    /// The silence before a word. Apple's engine gives the silence to the word after it, which then seems very slow:
    /// what is more than the word itself can take counts as silence, too.
    public static func pause(before i: Int, in words: [TimedWord]) -> Double {
        guard i > 0, i < words.count else { return 0 }
        let w = words[i], own = 0.15 + 0.08 * Double(w.text.count)
        return max(0, w.start - words[i - 1].end) + max(0, w.end - w.start - own)
    }

    /// From the words of a longer piece of sound: which of them the note keeps. It starts where the sentence he was in
    /// starts, and ends where the last one ends. A sentence longer than the piece: at the nearest whole word.
    /// `atStart`, `atEnd`: the piece begins (ends) where the episode does.
    public static func range(_ words: [TimedWord], from: Double, to: Double, atStart: Bool = false, atEnd: Bool = false) -> ClosedRange<Int>? {
        guard !words.isEmpty else { return nil }
        let endings = ending(words), last = words.count - 1
        let starts = (atStart ? [0] : []) + endings.map { $0 + 1 }.filter { $0 <= last }
        // Where he pressed there may be silence: then the first word after it.
        let wordAtFrom = words.lastIndex { $0.start <= from + 0.3 && $0.end > from - 0.3 } ?? words.firstIndex { $0.start >= from } ?? last
        let lo = starts.last { words[$0].start <= from + 0.3 } ?? wordAtFrom
        // A hair more than what `setHeard` adds at the end, so that a note fitted once fits the same way again.
        let wordAtTo = words.firstIndex { $0.end >= to - 0.31 } ?? last
        let hi = (endings + (atEnd ? [last] : [])).first { words[$0].end >= to - 0.31 } ?? wordAtTo
        return lo <= hi ? lo...hi : lo...lo
    }

    /// The words as text in paragraphs: a new one after a longer pause, at the latest after four sentences. No crumbs at the end.
    public static func paragraphs(_ words: [TimedWord]) -> String {
        let endings = Set(ending(words))
        var out = "", sentences = 0
        for (i, w) in words.enumerated() {
            out += w.text
            guard i + 1 < words.count else { break }
            var gap = " "
            if endings.contains(i) {
                sentences += 1
                let pause = pause(before: i + 1, in: words)
                if (sentences >= 2 && pause >= 0.8) || sentences >= 4, words.count - i - 1 >= 8 { gap = "\n\n"; sentences = 0 }
            }
            out += gap
        }
        return out
    }
}

/// Two ways the same words were written down, laid beside each other.
public enum Align {
    /// A word for comparing: small letters, no accents, no marks around it.
    public static func key(_ word: String) -> String { String(NoteSearch.plain(word).filter { $0.isLetter || $0.isNumber }) }

    /// Which word of `a` is which word of `b`, in order (the longest common run through both).
    public static func pairs(_ a: [String], _ b: [String]) -> [(a: Int, b: Int)] {
        guard !a.isEmpty, !b.isEmpty, a.count * b.count <= 6_000_000 else { return [] }
        let n = a.count, m = b.count, w = m + 1
        var best = [Int32](repeating: 0, count: (n + 1) * w)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                best[i * w + j] = !a[i].isEmpty && a[i] == b[j] ? best[(i + 1) * w + j + 1] + 1 : max(best[(i + 1) * w + j], best[i * w + j + 1])
            }
        }
        var out: [(a: Int, b: Int)] = [], i = 0, j = 0
        while i < n, j < m {
            if !a[i].isEmpty, a[i] == b[j] { out.append((i, j)); i += 1; j += 1 }
            else if best[(i + 1) * w + j] >= best[i * w + j + 1] { i += 1 } else { j += 1 }
        }
        return out
    }
    /// Corrected (or better) words with the times of the words that were heard: a word both have keeps its time, one
    /// that is new lies evenly between its neighbours.
    public static func times(for texts: [String], from heard: [TimedWord]) -> [TimedWord] {
        guard let first = heard.first, let last = heard.last, !texts.isEmpty else { return texts.map { TimedWord($0, 0, 0) } }
        var start = [Double?](repeating: nil, count: texts.count)
        for p in pairs(texts.map(key), heard.map { key($0.text) }) { start[p.a] = heard[p.b].start }
        var i = 0
        while i < start.count {
            guard start[i] == nil else { i += 1; continue }
            var j = i
            while j < start.count, start[j] == nil { j += 1 }
            let before = i > 0 ? start[i - 1]! : nil, after = j < start.count ? start[j]! : nil
            // At the front and at the end there is no neighbour: the ends of what was heard stand in.
            let lo = before ?? first.start, hi = max(lo, after ?? last.end), n = j - i
            for k in 0..<n { start[i + k] = lo + (hi - lo) * Double(before == nil ? k : k + 1) / Double(before == nil ? n : n + 1) }
            i = j
        }
        return texts.indices.map { TimedWord(texts[$0], start[$0]!, $0 + 1 < texts.count ? start[$0 + 1]! : last.end) }
    }
}

/// The show's own transcript, when its feed offers one.
public struct FeedTranscript: Codable, Equatable, Sendable {
    public var address: String
    /// "text/vtt", "application/srt", "application/json", "text/html", "text/plain".
    public var kind: String
    public init(address: String, kind: String) { self.address = address; self.kind = kind }
    /// Which kinds are read, the best first; nil for one that cannot be read.
    public static func rank(_ kind: String) -> Int? {
        let k = kind.lowercased()
        return ["vtt", "srt", "subrip", "json", "html", "plain"].firstIndex { k.contains($0) }
    }

    /// Its words in order, without times, names of speakers, numbers of lines or marks. (The times come from what the
    /// iPhone heard: adverts put into the loaded copy shift every time in the show's transcript.)
    public static func words(_ data: Data, kind: String) -> [String] {
        guard let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return [] }
        let k = kind.lowercased()
        var text: String
        if k.contains("json") || raw.first == "{" {
            guard let j = try? JSONDecoder().decode(JSONValue.self, from: data), case .array(let list)? = j["segments"] else { return [] }
            text = list.compactMap { $0["body"]?.text }.joined(separator: " ")
        } else if k.contains("html") {
            text = raw.replacingOccurrences(of: "(?is)<(script|style|cite|time|head)\\b.*?</\\1>", with: " ", options: .regularExpression)
        } else {
            var keep: [Substring] = [], skipping = false
            let lines = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
            for (i, line) in lines.enumerated() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty { skipping = false; continue }
                if t.hasPrefix("NOTE") || t == "STYLE" || t.hasPrefix("WEBVTT") { skipping = true; continue }
                // A number is only the number of a caption when its times follow.
                if skipping || t.contains("-->") || (t.allSatisfy(\.isNumber) && i + 1 < lines.count && lines[i + 1].contains("-->")) { continue }
                keep.append(line)
            }
            text = withoutSpeakers(keep.map(String.init)).joined(separator: " ")
        }
        text = Feed.plainText(text, limit: .max)
        var out: [String] = []
        for w in text.split(whereSeparator: \.isWhitespace) {
            // A mark that stands alone belongs to the word before it.
            if !w.contains(where: { $0.isLetter || $0.isNumber }) { if ".,!?;:…".contains(w.first ?? " "), !out.isEmpty { out[out.count - 1] += w }; continue }
            out.append(String(w))
        }
        return out
    }

    /// "TOVE LIND: …": the name goes. Only one to three words that all begin with a capital letter, and that are all capitals
    /// or stand before several lines: "The question is: …" and a single "Remember: …" were spoken.
    private static func withoutSpeakers(_ lines: [String]) -> [String] {
        func speaker(_ l: String) -> String? {
            l.range(of: "^\\s*\\p{Lu}[\\p{L}.'-]*( \\p{Lu}[\\p{L}.'-]*){0,2}:\\s", options: .regularExpression).map { String(l[$0]) }
        }
        let names = lines.map(speaker)
        let often = Dictionary(names.compactMap { $0?.trimmed }.map { ($0, 1) }, uniquingKeysWith: +)
        return zip(lines, names).map { l, n in
            guard let n, n.trimmed.count > 2, n == n.uppercased() || (often[n.trimmed] ?? 0) >= 2 else { return l }
            return String(l.dropFirst(n.count))
        }
    }

    /// The piece of the show's transcript that says what the iPhone heard, with the iPhone's times. nil unless most of
    /// the words are the same: a wrong piece would be worse than a misheard name.
    public static func matching(_ heard: [TimedWord], in transcript: [String]) -> [TimedWord]? {
        let a = heard.map { Align.key($0.text) }, b = transcript.map(Align.key)
        guard a.count >= 12, b.count >= 12 else { return nil }
        // Three words in a row that are in both vote for how far apart the two lie.
        var places: [String: [Int]] = [:]
        for i in 0..<(b.count - 2) { places[b[i] + " " + b[i + 1] + " " + b[i + 2], default: []].append(i) }
        var votes: [Int: Int] = [:]
        for i in 0..<(a.count - 2) {
            guard let at = places[a[i] + " " + a[i + 1] + " " + a[i + 2]], at.count <= 20 else { continue }
            for p in at { votes[Int((Double(p - i) / 20).rounded(.down)), default: 0] += 1 }
        }
        let sums = votes.keys.map { ($0, (votes[$0] ?? 0) + (votes[$0 + 1] ?? 0)) }
        guard let top = sums.max(by: { ($0.1, -$0.0) < ($1.1, -$1.0) }), top.1 >= 3 else { return nil }
        let lo = max(0, top.0 * 20 - 40), hi = min(b.count, top.0 * 20 + 80 + a.count + a.count / 4)
        guard lo < hi else { return nil }
        let pairs = Align.pairs(a, Array(b[lo..<hi]))
        guard let first = pairs.first, let last = pairs.last, Double(pairs.count) >= Double(a.count) * 0.6 else { return nil }
        let begin = max(lo, lo + first.b - first.a), end = min(b.count - 1, lo + last.b + (a.count - 1 - last.a))
        // Much longer than what was heard: something lies between that he did not hear.
        guard end >= begin, end - begin + 1 <= a.count + a.count / 3 + 4 else { return nil }
        return Align.times(for: Array(transcript[begin...end]), from: heard)
    }
}
