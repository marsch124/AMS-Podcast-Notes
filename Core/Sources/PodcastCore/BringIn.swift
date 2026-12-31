import Foundation

/// `Bring in.json`: the shows to add, put into the app's iCloud folder by hand. A list of `{ "title": …, "feed": … }`
/// (also accepted: the list under "shows"). The app adds each show once and renames the file `Brought in.json`.
public enum BringIn {
    public static let fileName = "Bring in.json", doneName = "Brought in.json"
    public struct Entry: Equatable, Sendable { public var title: String; public var feed: String }

    /// The entries that can be used: with a feed address, each feed once. nil when the file cannot be read at all.
    public static func read(_ data: Data) -> [Entry]? {
        guard let root = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let list: [JSONValue]
        if case .array(let a) = root { list = a } else if case .array(let a)? = root["shows"] { list = a } else { return nil }
        var seen = Set<String>(), out: [Entry] = []
        for v in list {
            guard let feed = (v["feed"]?.text ?? v["url"]?.text)?.trimmed, feed.contains("."), !Feed.normal(feed).isEmpty else { continue }
            guard seen.insert(Feed.normal(feed)).inserted else { continue }
            out.append(Entry(title: v["title"]?.text?.trimmed ?? "", feed: feed))
        }
        return out
    }
}

public extension Library {
    /// Adds each show once (a show that is there, by its feed address, stays as it is). Returns how many were added.
    @discardableResult
    mutating func bringIn(_ entries: [BringIn.Entry], now: Date = .stamp) -> Int {
        var added = 0
        for e in entries {
            let show = Show(title: e.title.isEmpty ? "Show without a name" : e.title, feed: e.feed, now: now)
            if shows[show.id] == nil { shows.put(show); added += 1 }
        }
        return added
    }
}
