import Foundation

/// One chapter of an episode.
public struct Chapter: Codable, Equatable, Sendable {
    /// In seconds of the episode.
    public var start: Double
    public var title: String
    /// A page the show names for it; only web addresses.
    public var link: String?
    public init(start: Double, title: String, link: String? = nil) { self.start = start; self.title = title; self.link = link }
}

/// Where chapters come from, best first: the sound file itself, the feed, the feed's chapter file, the times in the text.
public enum Chapters {
    private static let longest = 360_000.0        // a hundred hours: anything above is a damaged number
    /// In order, with a name, each start once, inside the episode. Fewer than two are no chapters.
    public static func tidy(_ list: [Chapter], duration: Double = 0) -> [Chapter] {
        var seen = Set<Int>(), out: [Chapter] = []
        for c in list.sorted(by: { $0.start < $1.start }) where c.start.isFinite && c.start >= 0 && c.start < longest && (duration <= 0 || c.start < duration) && seen.insert(Int(c.start * 10)).inserted {
            var c = c
            c.title = c.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if c.title.isEmpty { c.title = "Chapter \(out.count + 1)" }
            c.link = c.link.flatMap(ShowText.webLink)
            out.append(c)
        }
        return out.count >= 2 ? out : []
    }
    /// The chapter that plays at this place; nil before the first one begins.
    public static func index(at position: Double, in list: [Chapter]) -> Int? { list.lastIndex { $0.start <= position + 0.3 } }
    public static func next(from position: Double, in list: [Chapter]) -> Double? { list.first { $0.start > position + 0.3 }?.start }
    /// The start of this chapter; within its first 3 seconds the start of the one before.
    public static func previous(from position: Double, in list: [Chapter]) -> Double {
        guard let i = index(at: position, in: list) else { return 0 }
        return position - list[i].start > 3 ? list[i].start : i > 0 ? list[i - 1].start : 0
    }

    /// The feed's chapter file (JSON chapters of the podcast namespace). Chapters marked "toc: false" are only pictures.
    public static func json(_ data: Data) -> [Chapter] {
        struct File: Decodable {
            struct One: Decodable {
                var startTime: Double?, title: String?, url: String?, toc: Bool?
                enum Keys: String, CodingKey { case startTime, title, url, toc }
                init(from d: Decoder) throws {
                    let c = try d.container(keyedBy: Keys.self)
                    startTime = (try? c.decode(Double.self, forKey: .startTime)) ?? (try? c.decode(String.self, forKey: .startTime)).flatMap { Double($0) }
                    title = try? c.decode(String.self, forKey: .title); url = try? c.decode(String.self, forKey: .url); toc = try? c.decode(Bool.self, forKey: .toc)
                }
            }
            var chapters: [One]
        }
        guard let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.chapters.compactMap { c in c.toc == false ? nil : c.startTime.map { Chapter(start: $0, title: c.title ?? "", link: c.url) } }
    }

    /// The chapters written into an mp3 (ID3 2.3 and 2.4, frame CHAP). `data` begins with the file's first byte.
    public static func id3(_ data: Data) -> [Chapter] {
        let b = [UInt8](data)
        guard b.count > 10, b[0] == 0x49, b[1] == 0x44, b[2] == 0x33, b[3] == 3 || b[3] == 4, b[5] & 0x80 == 0 else { return [] }
        let v4 = b[3] == 4
        func plain(_ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }
        func seven(_ i: Int) -> Int { Int(b[i] & 0x7F) << 21 | Int(b[i + 1] & 0x7F) << 14 | Int(b[i + 2] & 0x7F) << 7 | Int(b[i + 3] & 0x7F) }
        let end = min(b.count, 10 + seven(6))
        /// The frames between two places: name, first byte, the byte after.
        func frames(_ from: Int, _ to: Int) -> [(name: String, from: Int, to: Int)] {
            var i = from, out: [(String, Int, Int)] = []
            while i + 10 <= to, b[i] != 0 {
                var size = v4 ? seven(i + 4) : plain(i + 4)
                // Some programs write 2.4 with 2.3's kind of number.
                if v4, b[(i + 4)..<(i + 8)].contains(where: { $0 & 0x80 != 0 }) { size = plain(i + 4) }
                guard size > 0, i + 10 + size <= to else { break }
                out.append((String(decoding: b[i..<(i + 4)], as: UTF8.self), i + 10, i + 10 + size))
                i += 10 + size
            }
            return out
        }
        func text(_ from: Int, _ to: Int) -> String {
            guard to > from + 1 else { return "" }
            let raw = Data(b[(from + 1)..<to])
            let kind: String.Encoding = switch b[from] { case 0: .isoLatin1; case 1: .utf16; case 2: .utf16BigEndian; default: .utf8 }
            return (String(data: raw, encoding: kind) ?? "").split(separator: "\0").first.map(String.init) ?? ""
        }
        var start = 10
        if b[5] & 0x40 != 0, b.count > 14 { start += v4 ? seven(10) : plain(10) + 4 }
        guard start < end else { return [] }
        return frames(start, end).compactMap { f in
            guard f.name == "CHAP", let name = b[f.from..<f.to].firstIndex(of: 0), name + 17 <= f.to else { return nil }
            var c = Chapter(start: Double(plain(name + 1)) / 1000, title: "")
            for inner in frames(name + 17, f.to) {
                if inner.name == "TIT2" { c.title = text(inner.from, inner.to) }
                if inner.name == "WXXX", c.link == nil, let cut = b[inner.from..<inner.to].lastIndex(of: 0) { c.link = String(decoding: b[(cut + 1)..<inner.to], as: UTF8.self) }
            }
            return c
        }
    }
    /// How many bytes the mp3's opening tag takes, from its first ten; 0 = it has none.
    public static func id3Size(_ head: Data) -> Int {
        let b = [UInt8](head.prefix(10))
        guard b.count == 10, b[0] == 0x49, b[1] == 0x44, b[2] == 0x33 else { return 0 }
        return 10 + (Int(b[6] & 0x7F) << 21 | Int(b[7] & 0x7F) << 14 | Int(b[8] & 0x7F) << 7 | Int(b[9] & 0x7F))
    }

    /// Lines of the episode's text that begin with a time ("12:30 The restart"). At least three, in rising order.
    public static func fromText(_ text: ShowText, duration: Double) -> [Chapter] {
        var out: [Chapter] = []
        for line in text.lines {
            let whole = line.map(\.text).joined()
            guard let t = ShowText.leadingTime(whole) else { continue }
            let title = String(whole[t.end...]).trimmingCharacters(in: CharacterSet(charactersIn: " \t\u{a0}-–—:|)]•."))
            guard !title.isEmpty, duration <= 0 || t.seconds < duration else { continue }
            if let last = out.last, t.seconds <= last.start { return [] }
            out.append(Chapter(start: t.seconds, title: title))
        }
        return out.count >= 3 ? out : []
    }
}

/// An episode's text as its feed gives it: lines with links and times that can be tapped.
public struct ShowText: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var link: String?
        /// A place in the episode, in seconds.
        public var time: Double?
        public init(_ text: String, link: String? = nil, time: Double? = nil) { self.text = text; self.link = link; self.time = time }
    }
    public var lines: [[Piece]]
    public var isEmpty: Bool { lines.isEmpty }

    /// Only addresses of the web and of mail are links; anything else ("javascript:") is plain text.
    public static func webLink(_ address: String) -> String? {
        let a = address.trimmed
        guard let u = URL(string: a), let s = u.scheme?.lowercased() else { return nil }
        return s == "mailto" || ((s == "http" || s == "https") && u.host?.isEmpty == false) ? a : nil
    }

    private static let blocks: Set<String> = ["p", "br", "div", "li", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "tr", "table", "blockquote", "hr", "section", "article"]
    public init(_ html: String, duration: Double = 0) {
        var out: [[Piece]] = [], line: [Piece] = [], buffer = "", link: String?, silent: String?
        // Text without any block keeps its own line ends.
        let isHTML = html.range(of: #"<(p|br|div|li|ul|h[1-6])\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        func flush() {
            guard !buffer.isEmpty else { return }
            var t = "", gap = false
            for ch in ShowText.entities(buffer) { if ch.isWhitespace { gap = true } else { if gap { t.append(" "); gap = false }; t.append(ch) } }
            if gap { t.append(" ") }
            buffer = ""
            if line.isEmpty { t = String(t.drop { $0 == " " }) }
            if !t.isEmpty { line.append(Piece(t, link: link)) }
        }
        func end() {
            flush()
            while let last = line.last, last.text.allSatisfy(\.isWhitespace) { line.removeLast() }
            if !line.isEmpty { out.append(line) }
            line = []
        }
        var i = html.startIndex
        while i < html.endIndex {
            let ch = html[i], next = html.index(after: i)
            if ch == "<", next < html.endIndex, html[next].isLetter || html[next] == "/" || html[next] == "!", let close = html[next...].firstIndex(of: ">") {
                let tag = html[next..<close], closing = tag.hasPrefix("/")
                let name = tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber }.lowercased()
                i = html.index(after: close)
                if let s = silent { if closing, name == s { silent = nil }; continue }
                if !closing, name == "script" || name == "style" { flush(); silent = name; continue }
                if name == "a" { flush(); link = closing ? nil : ShowText.href(tag).flatMap(ShowText.webLink) }
                else if ShowText.blocks.contains(name) {
                    end()
                    if name == "li", !closing { line.append(Piece("• ")) }
                }
                continue
            }
            if silent == nil { if !isHTML, ch.isNewline { end() } else { buffer.append(ch) } }
            i = next
        }
        end()
        lines = out.filter { $0.map(\.text).joined() != "•" && $0.map(\.text).joined() != "• " }.map { ShowText.marked($0, duration: duration) }
    }

    private static func href(_ tag: Substring) -> String? {
        guard let r = tag.range(of: #"href\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, options: [.regularExpression, .caseInsensitive]), let eq = tag[r].firstIndex(of: "=") else { return nil }
        return entities(tag[tag.index(after: eq)..<r.upperBound].trimmingCharacters(in: CharacterSet(charactersIn: " \"'")))
    }
    private static let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{a0}", "ndash": "–", "mdash": "—", "hellip": "…", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "bull": "•", "middot": "·",
                                "auml": "ä", "ouml": "ö", "uuml": "ü", "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß", "aring": "å", "Aring": "Å", "eacute": "é", "egrave": "è", "euro": "€", "copy": "©"]
    /// "&amp;" and its kind, also as numbers. What is not known stays as it is.
    static func entities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = "", i = s.startIndex
        while i < s.endIndex {
            if s[i] == "&", let semi = s[i...].prefix(12).firstIndex(of: ";") {
                let name = String(s[s.index(after: i)..<semi])
                var put = named[name]
                if put == nil, name.hasPrefix("#") {
                    let n = name.dropFirst()
                    put = (n.lowercased().hasPrefix("x") ? UInt32(n.dropFirst(), radix: 16) : UInt32(n)).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                }
                if let put { out += put; i = s.index(after: semi); continue }
            }
            out.append(s[i]); i = s.index(after: i)
        }
        return out
    }

    // MARK: Times and bare addresses

    private static let time = #"(?:\d{1,2}:)?\d{1,2}:[0-5]\d"#
    /// A line that begins with a time, perhaps in brackets or after a bullet.
    static func leadingTime(_ line: String) -> (seconds: Double, end: String.Index, range: Range<String.Index>)? {
        guard let r = line.range(of: #"^[\s•\-–(\[]*"# + time + #"(?![\d:])"#, options: .regularExpression),
              let t = line.range(of: time + "$", options: .regularExpression, range: r) else { return nil }
        return (Feed.seconds(String(line[t])), t.upperBound, t)
    }
    /// Bare web addresses become links; a time at the start of a line or in brackets becomes a place in the episode.
    private static func marked(_ line: [Piece], duration: Double) -> [Piece] {
        var out: [Piece] = []
        let isFirst = leadingTime(line.map(\.text).joined()) != nil
        for (n, p) in line.enumerated() {
            // A time that is itself a link (to the show's video): here it is a place in the episode.
            if p.link != nil {
                if isFirst, n <= 1, let t = leadingTime(p.text), String(p.text[t.end...]).trimmingCharacters(in: CharacterSet(charactersIn: " )]")).isEmpty, duration <= 0 || t.seconds < duration { out.append(Piece(p.text, time: t.seconds)) } else { out.append(p) }
                continue
            }
            var rest = Substring(p.text), atStart = out.allSatisfy { $0.text.allSatisfy { " •-–([".contains($0) } }
            while !rest.isEmpty {
                let whole = String(rest)
                var cut: (range: Range<String.Index>, piece: Piece)?
                if let u = whole.range(of: #"https?://[^\s<>"“”]+"#, options: [.regularExpression, .caseInsensitive]) {
                    var end = u.upperBound
                    while end > u.lowerBound, ".,;:!?)]'’".contains(whole[whole.index(before: end)]) { end = whole.index(before: end) }
                    let a = String(whole[u.lowerBound..<end])
                    if let l = webLink(a) { cut = (u.lowerBound..<end, Piece(a, link: l)) }
                }
                func take(_ r: Range<String.Index>) {
                    let s = Feed.seconds(String(whole[r]))
                    if duration <= 0 || s < duration, cut == nil || r.lowerBound < cut!.range.lowerBound { cut = (r, Piece(String(whole[r]), time: s)) }
                }
                if atStart, let t = leadingTime(whole) { take(t.range) }
                else if let b = whole.range(of: #"[(\[]"# + time + #"[)\]]"#, options: .regularExpression) { take(whole.index(after: b.lowerBound)..<whole.index(before: b.upperBound)) }
                guard let cut else { out.append(Piece(whole)); break }
                if cut.range.lowerBound > whole.startIndex { out.append(Piece(String(whole[..<cut.range.lowerBound]))) }
                out.append(cut.piece)
                rest = Substring(String(whole[cut.range.upperBound...])); atStart = false
            }
        }
        return out
    }
}
