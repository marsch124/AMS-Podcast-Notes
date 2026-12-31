import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.2", date: "31 Dec 2026", new: [
            "A new look, after Apple’s guidelines, on iPhone, iPad and Mac.",
            "The player opens on top, as a page of its own, in the colour of the show’s picture.",
            "The small player stands on glass at the foot of every page, with Pause and Keep.",
            "Search has its own place in the tab bar. It finds words in your notes, and your shows by name.",
            "How it works has pictures of the real pages, with numbers. A tap makes a picture bigger.",
            "My own words: when the app ends while you write, your words are there again at the next opening.",
        ], changed: [
            "The tabs are Notes, Shows, Queue and Search. Before: Listen, Notes, Shows and Queue.",
            "The player opens with a tap on the small player. Before it was the first tab.",
            "One note: Play, Copy, PARAGON and Episode stand at the top. Before they were small buttons under the words. Share is at the top right, Remove behind the three dots.",
            "The gear for Settings is on Notes and on Shows. Before it was only on Shows.",
            "iPad: the same tabs as on the iPhone, with the list and the open note side by side. Before: a side bar.",
            "Mac: your notes on the left, the open note on the right, and Settings in a window of its own (Command and comma). Before: a side bar with two entries.",
            "Larger pictures of the shows, larger page titles.",
        ], fixed: [
            "A note in the list shows its show’s picture.",
            "On the Mac, a long line about a waiting note is no longer cut.",
            "On the iPad and the Mac, the open note stays open when a new one arrives.",
            "When your own words change on another device while you write, both texts stay. Before, yours replaced the other.",
            "A note removed on another device while you write: the page stays open and your words can be copied.",
        ]),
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
