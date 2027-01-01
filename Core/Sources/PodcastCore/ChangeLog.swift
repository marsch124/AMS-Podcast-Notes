import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.8", date: "1 Jan 2027", new: [
            "Your own colours: choose from eight colours for the player, Notes, one note, Shows and Settings. Each part always has a colour of its own.",
            "Six app icons on the iPhone and iPad: blue, green, violet, copper, slate and night.",
            "Calm look after dark: dark pages and softer, warmer colours from the hour you choose until 6 in the morning. It is off; switch it on in Settings, Colours and icon.",
            "Settings shows how much room the sounds of your notes take.",
            "Remove sounds after a year: the sound of an old note goes, its words stay. It is off, and it asks before the first time.",
            "Is all fine?: one page that checks your headphones, the microphone, the words and iCloud, and says in plain words what needs you.",
        ], changed: [
            "Settings has three new places: Sounds of your notes, Look, and Is all fine? under Good to know.",
            "A note whose sound was removed says so, and its Play button is pale.",
        ], fixed: []),
        ChangeEntry(version: "0.7", date: "1 Jan 2027", new: [
            "Groups: put a show in Training, News, Evening or a group of your own, in the show’s settings. The Shows page can then stand by group.",
            "Covers: the Shows page as a grid of covers instead of a list.",
            "Most notes first: the shows that gave you most notes stand on top, with their number.",
            "Coming days: which shows usually come today and in the next six days.",
            "Not played for months: shows you have not touched for three months or more. Swipe to remove one.",
            "Tell me of a new episode: a message on the iPhone for the shows you choose, in the show’s settings.",
            "Search has a third choice, Episodes: any word in the title or text of the episodes of your shows.",
            "This and all older played: hold an episode to mark it and everything before it.",
            "Adding a show now offers shows that fit what you keep notes on. Only one plain word for each topic goes to Apple, nothing from your notes.",
        ], changed: [
            "The Shows page has a button with three dots for order, covers, Coming days and Not played for months.",
            "A show that tells you of new episodes has a small bell in the list.",
            "Show settings has two new choices, the message and the group. Before, it had downloads, speed, opening and end.",
        ], fixed: [
            "The picture of a note is now read out by VoiceOver.",
        ]),
        ChangeEntry(version: "0.6", date: "1 Jan 2027", new: [
            "Task in PARAGON: make a task out of a note, with a date. It goes to the Inbox and has a link back to the note.",
            "Every new note can go to PARAGON by itself. It is off; switch it on in Settings, Send and share.",
            "All notes of an episode go to PARAGON as one entry, each with its time and a link.",
            "Anna: a button on the note opens a message to her with the note in it. You press Send. The first time it asks for her number.",
            "Share as a picture: the show’s cover, the line and the words on one picture, in the colour of the cover.",
            "Book tip to Reading Companion, on iPhone and iPad: the book named in the note becomes a wish there.",
            "Apple Notes: on the Mac it opens a new note with the words. On the iPhone it opens a page with your apps, and you choose Notes.",
            "Obsidian: choose a folder, and the app keeps one file there for each show, always up to date. What you write under “My own lines” stays.",
            "Hand over everything: one folder of plain files with all notes, their sounds and your list of shows. Any computer can read it.",
        ], changed: [
            "The share button at the top of a note opens a list with all ways to send. Before, it only shared the words; that is now Share the words.",
            "A note has five buttons under its line. Before, it had four; Anna is the new one.",
            "Settings has a new row, Send and share.",
            "The bin says first how many days a note still has.",
        ], fixed: []),
        ChangeEntry(version: "0.5", date: "1 Jan 2027", new: [
            "The button with three lines on Notes: by episode or by date, and only this week, this month or this year.",
            "Topics are found by themselves: training, health, food, mind, tech, work, money, culture, world. Show one topic alone.",
            "A green dot stands on a note you have not looked at yet. It goes when you open the note. The notes you already had count as looked at.",
            "Choose several notes at once, behind the three dots: copy, share, send to PARAGON, archive or remove them together.",
            "Swipe a note: to the right for Copy and PARAGON, to the left for Archive and Remove. On the Mac, right-click it.",
            "Archive: a note leaves the list and is kept. Search still finds it.",
            "Bin: a removed note stays there for 30 days, and Put back brings it home.",
            "Notes by show: every show with the number of its notes. A tap shows them on a page of their own.",
            "A show’s page has a button with the number of its notes.",
            "Search can look in your own comments only.",
        ], changed: [
            "Removing a note puts it in the bin. Before, it could only be undone for 10 seconds.",
            "The words of a removed note stay in the shared file, as before. Its sound now goes a week after it leaves the bin; before, the sound stayed for good.",
        ], fixed: []),
        ChangeEntry(version: "0.4", date: "31 Dec 2026", new: [
            "Skip silence: the pauses between the words get short, so an hour takes less time. It works once the episode is on the iPhone.",
            "Clearer voices: rumble goes, voices come forward and quiet words get louder. For traffic and wind.",
            "The same loudness for every show. This is on from the start; Settings can switch it off.",
            "A show can have its own speed. Switch on “Only for this show” in the player, or open Show settings.",
            "Jump over the opening and the end of a show, up to 5 minutes each, in Show settings.",
            "Chapters: the player shows which one plays, with one back and one on. The time line has a small gap where a chapter begins.",
            "Episode, in the player: all chapters and the text of the episode. Links open, and a time in the text jumps there.",
            "Speaker, in the player: play on the kitchen speaker or another AirPlay speaker.",
            "After a pause the podcast goes on 3 seconds earlier. Settings: 0, 3, 5 or 10.",
            "Choose the jumps back and ahead: 10, 15, 30, 45 or 60 seconds.",
            "A bar under an episode shows how far you have listened, in Shows and in the queue.",
            "Speed goes up to 3.",
            "A video podcast plays as sound, also with the screen off. Once loaded, only its sound is kept on the iPhone.",
            "New episodes over the mobile network: never, small ones, or always. An episode you tap comes over any network, as before.",
        ], changed: [
            "Speed goes from 0.8 to 3. Before, it stopped at 2.5.",
            "The foot of the player has Speed, Sleep, Speaker, Episode and Queue. Before: Speed, Sleep and Queue.",
            "The other press on the AirPods jumps as far as you chose. Before, it was always 30 seconds.",
            "Settings has a part Sound, and Storage is now called Downloads.",
        ], fixed: [
            "Every box you type in now has a frame, on the Mac, iPhone and iPad, by day and by night. Before, an empty one could not be seen on the Mac.",
            "A show added by its address takes its real name. Before, it kept the address as its name.",
        ]),
        ChangeEntry(version: "0.3", date: "31 Dec 2026", new: [
            "Press again within 5 seconds and the note begins half a minute earlier. Each further press adds another half minute.",
            "A note begins where the sentence begins and ends where the sentence ends.",
            "The words stand in paragraphs.",
            "While you play a note, each word lights up. Tap a word and the sound goes on from there.",
            "Names of people and books stand out in the words.",
            "Correct a word: a page for the words of a note. The words as they were heard can be put back.",
            "Names it hears wrong, in Settings: teach the app a name, and new notes are written with it. When you correct a name in a note, the app offers to learn it.",
            "Change the title of a note, behind the three dots.",
            "Make the words again, behind the three dots: with newer speech recognition from Apple, and with the names you have taught.",
            "When a show offers its own transcript, the note takes the words from there. It says so under the words.",
            "The iPhone gives a short buzz when a note is kept. Settings can switch it off.",
            "Settings, How to press: choose whether the triple press or the double press keeps a note. The other one jumps ahead.",
            "Practise, on the same page: press, and see that it arrives. Nothing is kept there.",
        ], changed: [
            "A second press within 5 seconds makes the note longer. Before, it did nothing.",
            "The sound file of a new note holds 15 seconds more at each end, so that whole sentences fit. Play starts and stops with the note.",
            "Copy, Share and PARAGON begin with your own title, when the note has one, and use the corrected words.",
            "Search also looks in your titles and corrected words.",
        ], fixed: []),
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
