import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part). A line describes
// only what is on a screen in this version.
public enum Guide {
    public static let appVersion = "0.1"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol: String; public let paint: Paint.Pair; public let name, meaning: String }
    public struct Part: Sendable, Equatable, Identifiable { public let id, title, symbol: String; public let paint: Paint.Pair; public let lines: [String] }

    public static let parts: [Part] = [
        Part(id: "listen", title: "Listen", symbol: "play.circle.fill", paint: Paint.listen, lines: [
            "Tap an episode under Shows; it plays here and carries on where you stopped.",
            "Speed, Sleep and Queue are the three small buttons at the foot.",
            "Drag the time line to go to another place in the episode.",
        ]),
        Part(id: "keep", title: "Keep a note", symbol: "bookmark.fill", paint: Paint.keep, lines: [
            "Press Keep, triple press the AirPods, or press back on the Garmin.",
            "The note holds 30 seconds before the press and 15 after.",
            "A voice says “Kept”, then you can say a comment of your own.",
            "Say nothing and the podcast carries on by itself.",
            "Settings, How to press, shows every way to do it.",
        ]),
        Part(id: "notes", title: "Notes", symbol: "note.text", paint: Paint.notes, lines: [
            "Your notes stand under their episode, the newest episode first.",
            "Search finds a word in any note, show or episode.",
            "The words come a little after the press.",
        ]),
        Part(id: "note", title: "One note", symbol: "text.quote", paint: Paint.note, lines: [
            "The top line sums the note up; the words stand below it.",
            "Play this bit again plays the kept part.",
            "Write your own words under it, or copy, share or send it to PARAGON.",
        ]),
        Part(id: "shows", title: "Shows and queue", symbol: "square.grid.2x2.fill", paint: Paint.shows, lines: [
            "Press + to add a show by its name.",
            "New episodes download by themselves on Wi-Fi.",
            "Swipe or hold an episode to put it in the queue.",
            "Hold the three lines in the queue and drag to change the order.",
        ]),
        Part(id: "mac", title: "On the Mac", symbol: "laptopcomputer", paint: Paint.settings, lines: [
            "The Mac shows, searches and plays your notes; they come through iCloud.",
            "Listening is on the iPhone.",
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "kept", symbol: "bookmark.fill", paint: Paint.keep, name: "Gold bookmark", meaning: "Keep a note, or a note was kept; a number says how many"),
        Sign(id: "bar", symbol: "bookmark.fill", paint: Paint.keep, name: "Small gold bar on the time line", meaning: "A note was kept at this moment"),
        Sign(id: "here", symbol: "arrow.down.circle.fill", paint: Paint.shows, name: "Filled circle with an arrow", meaning: "The episode is on this iPhone"),
        Sign(id: "nothere", symbol: "arrow.down.circle", paint: Paint.shows, name: "Pale circle with an arrow", meaning: "Not on this iPhone; it plays over the internet"),
        Sign(id: "loading", symbol: "circle.dotted", paint: Paint.shows, name: "Ring that fills", meaning: "The episode is loading"),
        Sign(id: "played", symbol: "checkmark", paint: Paint.shows, name: "Tick", meaning: "Played"),
        Sign(id: "drag", symbol: "line.3.horizontal", paint: Paint.shows, name: "Three lines", meaning: "Hold and drag to change the order"),
        Sign(id: "blue", symbol: "play.fill", paint: Paint.listen, name: "Blue title or button", meaning: "In the player now, or plays sound"),
        Sign(id: "moon", symbol: "moon.fill", paint: Paint.shows, name: "Moon", meaning: "Sleep timer: the podcast stops by itself"),
        Sign(id: "alarm", symbol: "exclamationmark.triangle.fill", paint: Paint.alarm, name: "Red triangle", meaning: "Something did not work; the words beside it say what"),
    ]
}
