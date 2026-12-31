import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part). A line describes
// only what is on a screen in this version. 🚧 0.1: a placeholder structure; the real texts come with the screens.
public enum Guide {
    public static let appVersion = "0.1"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol: String; public let paint: Paint.Pair; public let name, meaning: String }
    public struct Part: Sendable, Equatable, Identifiable { public let id, title, symbol: String; public let paint: Paint.Pair; public let lines: [String] }

    public static let parts: [Part] = [
        Part(id: "listen", title: "Listen", symbol: "play.circle.fill", paint: Paint.listen, lines: [
            "Play an episode here; it carries on where you stopped.",
            "Keep saves the last half minute as a note.",
        ]),
        Part(id: "notes", title: "Notes", symbol: "note.text", paint: Paint.notes, lines: [
            "Your notes stand under their episode.",
            "Search finds a word in any note.",
        ]),
        Part(id: "shows", title: "Shows and queue", symbol: "square.grid.2x2.fill", paint: Paint.shows, lines: [
            "Shows lists your podcasts and their episodes.",
            "Queue is what plays next; drag to arrange it.",
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "kept", symbol: "bookmark.fill", paint: Paint.keep, name: "Gold bookmark", meaning: "A note was kept here"),
    ]
}
