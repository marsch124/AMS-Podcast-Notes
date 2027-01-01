import Foundation

// "How it works" as data, so a test can check it (one picture and 2 to 5 short sentences a part). A line describes
// only what is on a screen in this version.
public enum Guide {
    public static let appVersion = "0.8"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol: String; public let paint: Paint.Pair; public let name, meaning: String }
    /// A numbered circle on a picture, in points of the picture.
    public struct Mark: Sendable, Equatable { public let n: Int; public let x, y: Double }
    /// One short sentence; `n` when it belongs to a numbered circle.
    public struct Line: Sendable, Equatable, Hashable { public let n: Int?; public let text: String }
    /// `picture`: the set "guide-<picture>" in Guide.xcassets (day and night), made by Tools/guide-pictures.py.
    public struct Part: Sendable, Equatable, Identifiable {
        public let id, title, symbol: String; public let paint: Paint.Pair; public let picture: String?; public let marks: [Mark]; public let lines: [Line]
    }
    private static func l(_ text: String) -> Line { Line(n: nil, text: text) }
    private static func n(_ n: Int, _ text: String) -> Line { Line(n: n, text: text) }

    public static let parts: [Part] = [
        Part(id: "keep", title: "Keep a note", symbol: "bookmark.fill", paint: Paint.keep, picture: nil, marks: [], lines: [
            l("Press Keep, triple press the AirPods, or press back on the Garmin."),
            l("The note holds 30 seconds before the press and 15 after."),
            l("A voice says “Kept”, then you can say a comment of your own."),
            l("Press again within 5 seconds: the note begins half a minute earlier."),
            l("Settings, How to press, shows every way and lets you practise."),
        ]),
        Part(id: "small", title: "The small player", symbol: "play.rectangle.fill", paint: Paint.listen, picture: "small", marks: [Mark(n: 1, x: 36, y: 20), Mark(n: 2, x: 277, y: 20), Mark(n: 3, x: 338, y: 20)], lines: [
            n(1, "Tap the title to open the player."),
            n(2, "Play or pause."),
            n(3, "Keep the last half minute from any page."),
        ]),
        Part(id: "player", title: "The player", symbol: "play.circle.fill", paint: Paint.listen, picture: "player", marks: [Mark(n: 1, x: 14, y: 482), Mark(n: 2, x: 14, y: 512), Mark(n: 3, x: 14, y: 640), Mark(n: 4, x: 14, y: 745)], lines: [
            n(1, "The chapter that plays; tap its name for all chapters."),
            n(2, "Drag the line to move; a gold bar shows where you kept a note."),
            n(3, "Keep is the main button."),
            n(4, "Speed and sound, sleep timer, speaker, the episode’s page, queue."),
            l("Pull the page down to close it; the podcast plays on."),
        ]),
        Part(id: "speed", title: "Speed and sound", symbol: "waveform", paint: Paint.shows, picture: "speed", marks: [Mark(n: 1, x: 340, y: 78), Mark(n: 2, x: 250, y: 149), Mark(n: 3, x: 250, y: 193)], lines: [
            n(1, "Tap a speed, or go a tenth slower or faster."),
            n(2, "Only for this show: the other shows keep their speed."),
            n(3, "Skip silence saves time; it needs the episode on the iPhone."),
            l("Clearer voices helps in traffic and wind."),
        ]),
        Part(id: "episode", title: "Chapters and text", symbol: "text.alignleft", paint: Paint.listen, picture: "episode", marks: [Mark(n: 1, x: 14, y: 231), Mark(n: 2, x: 14, y: 661)], lines: [
            n(1, "Tap a chapter to go there; the one that plays is in colour."),
            n(2, "Tap a time to go there, or a link to open it."),
            l("Not every show gives chapters."),
        ]),
        Part(id: "notes", title: "Notes", symbol: "note.text", paint: Paint.notes, picture: "notes", marks: [Mark(n: 1, x: 14, y: 97), Mark(n: 2, x: 16, y: 163)], lines: [
            n(1, "Notes stand under their episode; the episode with the newest note is on top."),
            n(2, "A tap opens the note."),
            l("A small dot: you have not looked at this note yet."),
            l("Swipe a note to copy, send, archive or remove it."),
        ]),
        Part(id: "find", title: "Order and filter", symbol: "line.3.horizontal.decrease", paint: Paint.notes, picture: "find", marks: [], lines: [
            l("The button with three lines: by episode or by date, a time, a topic, not looked at."),
            l("The app finds the topics itself, from the words of the note."),
            l("The line on top says what is shown; Show all brings everything back."),
        ]),
        Part(id: "several", title: "Several notes at once", symbol: "checkmark.circle.fill", paint: Paint.notes, picture: "several", marks: [], lines: [
            l("Behind the three dots: Choose several, then tap the notes."),
            l("The buttons at the foot do the same to all of them."),
        ]),
        Part(id: "places", title: "Archive and bin", symbol: "archivebox.fill", paint: Paint.notes, picture: "bin", marks: [], lines: [
            l("Both are behind the three dots on Notes, with Notes by show."),
            l("The archive keeps a note out of the list; search still finds it."),
            l("A removed note stays in the bin for 30 days."),
        ]),
        Part(id: "note", title: "One note", symbol: "text.quote", paint: Paint.note, picture: "note", marks: [Mark(n: 1, x: 12, y: 160), Mark(n: 2, x: 12, y: 221), Mark(n: 3, x: 272, y: 28)], lines: [
            n(1, "One line sums the note up."),
            n(2, "Hear the bit again, copy it, send it to PARAGON or Anna, open the episode."),
            n(3, "All ways to send; behind the three dots: title, archive, Remove."),
        ]),
        Part(id: "send", title: "Send a note", symbol: "square.and.arrow.up.fill", paint: Paint.note, picture: "send", marks: [], lines: [
            l("The button with the arrow lists every way: words, picture, Notes, task, book tip."),
            l("A task goes to PARAGON with its date and a link back to the note."),
            l("Anna opens a message with the note in it; you press Send."),
        ]),
        Part(id: "sendself", title: "Send by itself", symbol: "folder.fill", paint: Paint.settings, picture: "sendself", marks: [], lines: [
            l("All this is in Settings, Send and share."),
            l("Every new note can go to PARAGON once its words are there."),
            l("Obsidian gets one file for each show, in a folder you choose."),
            l("Hand over everything writes all notes and sounds as plain files."),
        ]),
        Part(id: "words", title: "The words of a note", symbol: "character.cursor.ibeam", paint: Paint.note, picture: "words", marks: [Mark(n: 1, x: 12, y: 108), Mark(n: 2, x: 12, y: 263)], lines: [
            n(1, "Tap a word to hear it from there; the word being said is lit."),
            n(2, "Correct a word, and the app offers to learn the name."),
            l("Names of people and books are bold and in colour."),
        ]),
        Part(id: "shows", title: "Shows and episodes", symbol: "square.stack.fill", paint: Paint.shows, picture: "shows", marks: [Mark(n: 1, x: 306, y: 63), Mark(n: 2, x: 16, y: 155)], lines: [
            n(1, "Press + to add a show by its name."),
            n(2, "Tap a show, then an episode, and it plays."),
            l("Swipe or hold an episode to put it in the queue."),
            l("Show settings: its own speed, and jumping over its opening and end."),
        ]),
        Part(id: "shelf", title: "Your shows in order", symbol: "square.grid.3x3.fill", paint: Paint.shows, picture: "shelf", marks: [], lines: [
            l("The three dots on Shows: by name, by group or most notes first, and covers."),
            l("You choose a show’s group in its settings."),
            l("Coming days says which shows usually come this week."),
            l("Not played for months lists shows you may want to remove."),
        ]),
        Part(id: "newepisode", title: "New and old episodes", symbol: "bell.fill", paint: Paint.shows, picture: "newepisode", marks: [], lines: [
            l("In a show’s settings: Tell me of a new episode."),
            l("iOS decides how often the app may look, so the message can come late."),
            l("Hold an episode to mark it and all older ones as played."),
        ]),
        Part(id: "queue", title: "Queue", symbol: "list.bullet", paint: Paint.shows, picture: "queue", marks: [Mark(n: 1, x: 384, y: 130)], lines: [
            n(1, "Hold the three lines and drag to change the order."),
            l("Tap an episode to play it now; swipe to take it out."),
        ]),
        Part(id: "search", title: "Search", symbol: "magnifyingglass", paint: Paint.notes, picture: "search", marks: [], lines: [
            l("The magnifying glass finds any word in your notes, also in the archive."),
            l("It also finds your shows by name."),
            l("My comments: only what you said or wrote yourself."),
            l("Episodes: any word in the episodes of your shows."),
        ]),
        Part(id: "look", title: "Colours and evening", symbol: "paintpalette.fill", paint: Paint.settings, picture: "look", marks: [], lines: [
            l("Settings, Colours and icon: tap a colour for each part."),
            l("Calm look after dark makes the pages dark and the colours softer."),
            l("Below are six icons for the Home Screen."),
        ]),
        Part(id: "check", title: "Is all fine?", symbol: "stethoscope", paint: Paint.settings, picture: "check", marks: [], lines: [
            l("In Settings: headphones, microphone, words and iCloud, each with one line."),
            l("Look here marks what needs you; a button beside it helps."),
            l("Sounds of your notes says how much room they take."),
            l("There you can also let sounds go after a year; the words stay."),
        ]),
        Part(id: "mac", title: "On the Mac", symbol: "laptopcomputer", paint: Paint.settings, picture: "mac", marks: [], lines: [
            l("The Mac shows, searches and plays your notes; they come through iCloud."),
            l("Listening is on the iPhone and iPad."),
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "kept", symbol: "bookmark.fill", paint: Paint.keep, name: "Gold bookmark", meaning: "Keep a note, or a note was kept; a number says how many"),
        Sign(id: "bar", symbol: "bookmark.fill", paint: Paint.keep, name: "Small gold bar on the time line", meaning: "A note was kept at this moment"),
        Sign(id: "new", symbol: "circle.fill", paint: Paint.notes, name: "Small dot", meaning: "You have not looked at this note yet"),
        Sign(id: "chosen", symbol: "checkmark.circle.fill", paint: Paint.notes, name: "Circle with a tick", meaning: "Chosen, while you choose several notes; an empty circle is not"),
        Sign(id: "filter", symbol: "line.3.horizontal.decrease.circle.fill", paint: Paint.notes, name: "Three short lines in a filled circle", meaning: "Only some notes are shown"),
        Sign(id: "ring", symbol: "circle.circle", paint: Paint.settings, name: "Line around a colour or an icon", meaning: "The one you chose"),
        Sign(id: "gap", symbol: "ellipsis", paint: Paint.listen, name: "Small gap in the time line", meaning: "A chapter begins here"),
        Sign(id: "heard", symbol: "minus", paint: Paint.shows, name: "Bar under an episode", meaning: "How far you have listened"),
        Sign(id: "speaker", symbol: "airplay.audio", paint: Paint.listen, name: "Triangle with rings", meaning: "Choose the speaker; its name stands there while it plays"),
        Sign(id: "here", symbol: "arrow.down.circle.fill", paint: Paint.shows, name: "Filled circle with an arrow", meaning: "The episode is on this iPhone"),
        Sign(id: "nothere", symbol: "arrow.down.circle", paint: Paint.shows, name: "Pale circle with an arrow", meaning: "Not on this iPhone; it plays over the internet"),
        Sign(id: "loading", symbol: "circle.dotted", paint: Paint.shows, name: "Ring that fills", meaning: "The episode is loading"),
        Sign(id: "played", symbol: "checkmark", paint: Paint.shows, name: "Tick", meaning: "Played"),
        Sign(id: "bell", symbol: "bell.fill", paint: Paint.shows, name: "Small bell", meaning: "This show tells you of a new episode"),
        Sign(id: "drag", symbol: "line.3.horizontal", paint: Paint.shows, name: "Three lines", meaning: "Hold and drag to change the order"),
        Sign(id: "blue", symbol: "play.fill", paint: Paint.listen, name: "Title or button in the player’s colour", meaning: "In the player now, or plays sound"),
        Sign(id: "lit", symbol: "highlighter", paint: Paint.listen, name: "Word on a coloured ground", meaning: "This word is being said now"),
        Sign(id: "name", symbol: "person.fill", paint: Paint.note, name: "Bold word in colour", meaning: "The name of a person or a book"),
        Sign(id: "cover", symbol: "photo.fill", paint: Paint.listen, name: "Colour of the player", meaning: "Comes from the show’s picture; it has no other meaning"),
        Sign(id: "moon", symbol: "moon.fill", paint: Paint.shows, name: "Moon", meaning: "Sleep timer: the podcast stops by itself"),
        Sign(id: "alarm", symbol: "exclamationmark.triangle.fill", paint: Paint.alarm, name: "Red triangle", meaning: "Something did not work; the words beside it say what"),
    ]
}
