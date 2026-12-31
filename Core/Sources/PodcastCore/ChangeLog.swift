import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.1", date: "31 Dec 2026", new: [
            "The first version. AMS Podcast Notes plays your podcasts and keeps notes while you listen.",
            "One press keeps 30 seconds before it and 15 after. Settings changes both.",
            "Press Keep on the screen, triple press the AirPods, press back on the Garmin, use the Lock Screen button or the Action button, or ask Siri.",
            "A voice says “Kept”. Then the podcast waits for your own spoken comment.",
            "The iPhone turns the kept part into words, and one line sums it up. Nothing is sent away for this.",
            "English, German and Swedish words. When no words can be made, the note keeps its sound and its time.",
            "Notes stand under their episode, with search. Play the bit again, add your own words, copy, share, or send it to PARAGON.",
            "Your shows, new episodes by themselves, a queue you drag, speed, and a sleep timer.",
            "The Mac shows, searches and plays your notes. They come through iCloud.",
        ], changed: [], fixed: []),
    ]
    public static var newest: ChangeEntry { entries[0] }
}
