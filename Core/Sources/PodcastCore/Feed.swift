import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// One episode as a feed lists it. The full lists stay on each device; only what he touches is remembered (`EpisodeMark`).
public struct FeedEpisode: Codable, Equatable, Identifiable, Sendable {
    public var showID: String
    /// The feed's guid, or the audio address when it has none.
    public var key: String
    public var title: String
    public var date: Date?
    /// In seconds; 0 = the feed does not say.
    public var duration: Double
    public var audio: String
    /// "audio/mpeg" …
    public var kind: String
    /// The size of the audio file in bytes; 0 = the feed does not say.
    public var bytes: Int
    /// What the episode is about, as plain text.
    public var about: String
    /// The show's own transcript of this episode, when the feed names one that can be read.
    public var transcript: FeedTranscript?
    /// The chapters the feed itself lists, and the address of its chapter file (since 0.4).
    public var chapters: [Chapter]?
    public var chapterFile: String?
    /// A video: only its sound is played.
    public var isVideo: Bool { kind.hasPrefix("video") }
    public var id: String { EpisodeMark.id(showID: showID, key: key) }
    public init(showID: String, key: String, title: String, date: Date? = nil, duration: Double = 0, audio: String, kind: String = "", bytes: Int = 0, about: String = "") {
        self.showID = showID; self.key = key; self.title = title; self.date = date; self.duration = duration; self.audio = audio; self.kind = kind; self.bytes = bytes; self.about = about
    }
}

/// What a feed says about its show and its episodes.
public struct ParsedFeed: Equatable, Sendable {
    public var title = "", author = "", artwork = "", language = ""
    /// Newest first. `showID` is empty: the one who knows the show fills it in (`episodes(for:)`).
    public var episodes: [FeedEpisode] = []
    /// The episodes' texts as the feed writes them (with links), by the episode's key: of the newest ones only. Kept apart: they are large.
    public var texts: [String: String] = [:]
    public static let mostTexts = 150, longestText = 40_000
    public func episodes(for show: Show) -> [FeedEpisode] { episodes.map { var e = $0; e.showID = show.id; return e } }
}

public enum Feed {
    /// A feed address for comparing: no http/https difference, small letters for the host, no slash at the end.
    public static func normal(_ address: String) -> String {
        var a = address.trimmed
        for p in ["https://", "http://", "feed://", "pcast://"] where a.lowercased().hasPrefix(p) { a = String(a.dropFirst(p.count)); break }
        while a.hasSuffix("/") { a.removeLast() }
        guard let slash = a.firstIndex(of: "/") else { return a.lowercased() }
        return a[..<slash].lowercased() + a[slash...]
    }
    /// The address to fetch: https first. Some feeds only answer on http; the fetcher tries that second.
    public static func addresses(_ address: String) -> [String] {
        let a = address.trimmed
        let rest = Feed.normal(a)
        guard !rest.isEmpty else { return [] }
        let low = a.lowercased()
        // Only what was given as http is ever asked for on http.
        return low.hasPrefix("http://") ? ["https://" + restKeepingCase(a), "http://" + restKeepingCase(a)] : ["https://" + restKeepingCase(a)]
    }
    private static func restKeepingCase(_ a: String) -> String {
        for p in ["https://", "http://", "feed://", "pcast://"] where a.lowercased().hasPrefix(p) { return String(a.dropFirst(p.count)) }
        return a
    }

    /// "3723", "62:03" or "1:02:03" in seconds; 0 when it cannot be read.
    public static func seconds(_ text: String) -> Double {
        let parts = text.trimmed.split(separator: ":", omittingEmptySubsequences: false).map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, parts.count <= 3, parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return 0 }
        let all = parts.reduce(0) { $0 * 60 + ($1 ?? 0) }
        // Above a hundred hours it is a damaged number.
        return all.isFinite && all < 360_000 ? all : 0
    }
    /// A feed's date ("Sat, 12 Dec 2026 06:00:00 +0100", also without the weekday or the seconds, or ISO).
    public static func date(_ text: String) -> Date? {
        let t = text.trimmed
        guard !t.isEmpty else { return nil }
        for f in formats { if let d = f.date(from: t) { return d } }
        return (try? Date(t, strategy: Date.ISO8601FormatStyle())) ?? (try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
    private static let formats: [DateFormatter] = ["EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "EEE, d MMM yyyy HH:mm zzz"].map {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = $0
        return f
    }
    /// Text out of a feed's description: tags and the commonest entities taken out, spaces tidied, cut to `limit`.
    public static func plainText(_ html: String, limit: Int = 600) -> String {
        var out = "", inTag = false
        for ch in html { if ch == "<" { inTag = true; out.append(" ") } else if ch == ">" { inTag = false } else if !inTag { out.append(ch) } }
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'")] { out = out.replacingOccurrences(of: a, with: b) }
        let tidy = out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return tidy.count > limit ? String(tidy.prefix(limit)).trimmed + "…" : tidy
    }

    /// Reads an RSS 2.0 feed with iTunes tags. nil when it is not a feed at all.
    public static func parse(_ data: Data) -> ParsedFeed? {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        _ = parser.parse()
        // A feed cut off in the middle still gives what was read before the break.
        guard reader.sawChannel else { return nil }
        var feed = reader.feed
        var seen = Set<String>()
        feed.episodes = feed.episodes.filter { !$0.audio.isEmpty && seen.insert($0.key).inserted }
        // Newest first; episodes without a date keep the feed's order after the dated ones.
        let order = Dictionary(feed.episodes.enumerated().map { ($1.key, $0) }, uniquingKeysWith: { a, _ in a })
        feed.episodes.sort { a, b in
            switch (a.date, b.date) {
            case (let x?, let y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return (order[a.key] ?? 0) < (order[b.key] ?? 0)
            }
        }
        let kept = Set(feed.episodes.prefix(ParsedFeed.mostTexts).map(\.key))
        feed.texts = feed.texts.filter { kept.contains($0.key) }
        return feed
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var feed = ParsedFeed()
        var sawChannel = false
        private var path: [String] = []
        private var text = ""
        private var item: FeedEpisode?
        private var guid = "", firstSound = "", summary = "", describe = "", encoded = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            let n = name.lowercased()
            path.append(n); text = ""
            switch n {
            case "channel": sawChannel = true
            case "item": item = FeedEpisode(showID: "", key: "", title: "", audio: ""); guid = ""; firstSound = ""; summary = ""; describe = ""; encoded = ""
            case "enclosure":
                // The first enclosure that is sound (or names no kind) is the episode; a video only when there is no sound beside it.
                guard item != nil, let url = attributes["url"]?.trimmed, !url.isEmpty else { break }
                let kind = attributes["type"]?.trimmed.lowercased() ?? ""
                guard kind.isEmpty || kind.hasPrefix("audio") || kind.hasPrefix("video") else { break }
                guard item?.audio.isEmpty == true || (item?.isVideo == true && !kind.hasPrefix("video")) else { break }
                // Without a guid the first address names the episode, as it always did: his place and notes hang on it.
                if firstSound.isEmpty { firstSound = url }
                item?.audio = url; item?.kind = kind; item?.bytes = Int(attributes["length"]?.trimmed ?? "") ?? 0
            case "itunes:image":
                if let href = attributes["href"]?.trimmed, !href.isEmpty, item == nil { feed.artwork = href }
            case "podcast:transcript":
                guard item != nil, let url = attributes["url"]?.trimmed, url.lowercased().hasPrefix("http"), let kind = attributes["type"]?.trimmed.lowercased(), let rank = FeedTranscript.rank(kind) else { break }
                if let have = item?.transcript, (FeedTranscript.rank(have.kind) ?? 99) <= rank { break }
                item?.transcript = FeedTranscript(address: url, kind: kind)
            case "podcast:chapters":
                if item != nil, let url = attributes["url"]?.trimmed, url.lowercased().hasPrefix("http") { item?.chapterFile = url }
            case "psc:chapter":
                if item != nil, let start = attributes["start"]?.trimmed, start.first?.isNumber == true { let had = item?.chapters ?? []; item?.chapters = had + [Chapter(start: Feed.seconds(start), title: attributes["title"] ?? "", link: attributes["href"])] }
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
        func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(data: block, encoding: .utf8) ?? "" }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let n = name.lowercased(), value = text.trimmed
            if !path.isEmpty { path.removeLast() }
            let parent = path.last ?? ""
            text = ""
            if item != nil {
                switch n {
                case "title" where parent == "item": item?.title = value
                case "itunes:title": if item?.title.isEmpty == true { item?.title = value }
                case "guid": guid = value
                case "pubdate": item?.date = Feed.date(value)
                case "itunes:duration": item?.duration = Feed.seconds(value)
                case "itunes:summary": summary = value
                case "description": describe = value
                case "content:encoded": encoded = value
                case "item":
                    if var e = item {
                        e.key = guid.isEmpty ? firstSound : guid
                        e.about = Feed.plainText(describe.isEmpty ? summary : describe)
                        if e.title.isEmpty { e.title = "Episode without a name" }
                        feed.episodes.append(e)
                        // The longest is the whole one.
                        let text = [encoded, describe, summary].max { $0.count < $1.count } ?? ""
                        if !text.isEmpty { feed.texts[e.key] = String(text.prefix(ParsedFeed.longestText)) }
                    }
                    item = nil
                default: break
                }
                return
            }
            switch n {
            case "title" where parent == "channel": feed.title = value
            case "itunes:author" where parent == "channel": feed.author = value
            case "language" where parent == "channel": feed.language = value
            case "url" where parent == "image": if feed.artwork.isEmpty { feed.artwork = value }
            default: break
            }
        }
    }
}
