# AMS Podcast Notes — specification

Version 0.2. The marks and colours: "Signs in this app" in How it works (`Guide.swift`). The code's inner contract: `INTERFACES.md`.

## Data
- One shared file, `library.json` (format 1), in the app's iCloud Drive folder "AMS Podcast Notes". Beside it: `Clips/` (one sound bit per note, `<note id>.m4a`, written once), `Safety copies/` (one a day, 60 kept, each read back before it counts), `Log/` (only when a start was slow).
- The file holds: shows, the episodes he touched (played, queued, kept a note in), notes, the queue, settings. The full episode lists of the feeds and the downloaded audio stay on each device.
- Every record has an id, the moment of its last change and, when removed, a tombstone. Two devices' copies are merged record by record: the newer change wins; a removal wins over any change made elsewhere without knowing; only "put back" (Undo, or a safety copy) lifts it.
- A note's words (made by the iPhone) and his own words (typed later) each carry their own time: when one device fills the words and another edits his own words, both stay.
- The queue keeps a place number per episode, so an episode added on one device and one moved on another both stay.
- A show's id comes from its feed address: the same show added on two devices is one show.
- What a newer version of the app adds to the file is kept and written back untouched; a file that needs a newer version is shown but never written.

## Guards
- A device with nothing on it never writes an empty file over the real one; a file not fetched yet is waited for; a damaged file is parked untouched; conflict copies of iCloud are merged in; a change of Apple account never mixes data.
- A test copy (another bundle id, or `-sample` / `-uiTesting`) never opens the real iCloud folder.

## Rules
- The kept part: from 30 s before the press to 15 s after (Settings), in the episode's own time, so the listening speed does not matter; never before the start or past the end.
- Notes are grouped by episode: the episode with the newest note first; inside, in the order of the episode.
- Search looks in the words, the summary, the spoken comment, his own words, the show and the episode; capitals and accents do not matter; every word typed must be found.
- The one-line summary falls back to the first sentence of the words (at most 120 letters).
- Copy, share and PARAGON get: summary, the words in quotation marks, "Said right after: …", "My words: …", then show — episode (date), at the time. PARAGON also gets the link `amspodcastnotes://note/<id>`.
- `Bring in.json` in the iCloud folder (a list of `{ "title", "feed" }`): each show is added once, then the file is renamed `Brought in.json`.
- Feeds: RSS 2.0 with iTunes tags. An episode without sound is left out. https is asked first; http only for an address given as http.

## The press
- What keeps a note: the Keep button (player, small player), the "previous track" command (AirPods triple press, Garmin back, car back), the bookmark command, and one intent used by the Lock Screen / Control Centre control, Siri and the Action button.
- What does not: "next track" (AirPods double press, Garmin skip) jumps 30 seconds ahead. The skip buttons are 15 back and 30 ahead.
- Order: the note is saved first; the podcast gets quieter and a voice says "Kept"; the podcast pauses and listens for a spoken comment (ends after about 2 seconds of silence, after about 3 seconds when nothing is said, at most 30 seconds); it carries on where it paused.
- Two presses within 5 seconds are one note. A press during the comment ends the comment.
- Settings: seconds before (15, 30, 45, 60), seconds after (0, 15, 30), the voice, the comment.

## From sound to words
- Apple's speech permission is asked for only when a language needs the older recogniser.
- When the seconds after the press have played, the part is cut from the loaded episode into a small sound file (mono) in `Clips/` in the app's iCloud folder. An episode that is not loaded yet is fetched first.
- Words are made on the iPhone: Apple's transcriber (English, German and others), else Apple's dictation model (Swedish and others), else the older recogniser on the device. The language pack comes from Apple the first time. No sound is ever sent away.
- The language is the one the feed names; without one, the languages of the iPhone, then English, Swedish, German.
- The one line: Apple's model on the device when there is one, else the first sentence.
- Unfinished work is taken up again at the next start. Only the iPhone that took the press works on a note; "Try again" takes it over.

## Player, downloads, feeds
- Speed 0.8 to 2.5 with the pitch kept; sleep timer 15, 30, 45, 60 minutes or the end of the episode; the queue plays on by itself.
- It pauses when the headphones leave and for a call.
- Downloads by themselves only on Wi-Fi: the newest episode of a new show, then up to the number in Settings of newer ones. A tap on Download also uses the mobile network. Played files go after a day.
- Feeds are read at the start, on pull-down and at most every few hours. Search uses Apple's podcast directory.

## The pages (0.2, after Apple's guidelines)
- iPhone and iPad: Apple's tab bar with Notes, Shows, Queue and Search. The bar gets smaller when he scrolls down (iPhone). Settings opens on top from the gear on Notes and Shows.
- Small player: in Apple's place (iPhone: above the tab bar; iPad: at the foot), on every page. Cover, title, time left; Pause and Keep. For four seconds after a press it says what the press did; while the podcast listens it says "Say your comment, or wait"; when the episode cannot play it says why. Folded, the message stands in place of the title. With nothing loaded: "Nothing is playing".
- Player: a page on top, opened from the small player, by "Episode" on a note, or by `-open listen`. Cover, title, time line with gold bars, 15 back / play / 30 ahead, Keep (gold, the one main button), one line, then Speed, Sleep and Queue on one piece of glass. The largest cover that leaves everything on the screen is used; with very large text the page scrolls. The line under Keep shows, in this order: "Say your comment", what the press did, what the player waits for or could not do, the other way to press.
- Its colour comes from the cover: the strongest colour, darkened until white words can be read on it (at most 0.24 light), never teal (moved to blue); a cover without colour gives a calm grey-blue. It carries no meaning.
- Notes: by episode, with the show's cover. iPad: the list and the open note side by side. Mac: the same, with the search field above the list; Settings is a window of its own (Command and comma).
- One note: the episode, the one line, then Play, Copy, PARAGON and Episode (not on the Mac); the words, his comment, his own words. Share is at the top right, Remove behind the three dots.
- My own words: typed text is also kept on this device until Save or Cancel, and offered again ("From last time, not saved yet") when the app ended in between. If the stored words changed meanwhile, both texts stay, the other device's first. If the note was removed meanwhile, the page stays open with "Copy my words".
- A link to a note waits while he writes; the note opens when the page closes.
- Search: every word typed must be in a note (as under Rules), or in a show's name or author.
- How it works: pictures of the real pages by day and night with invented data, made by `Tools/guide-pictures.py`; a tap opens one bigger.

## Not yet there
- No page of its own on the car screen (needs Apple's permission). No listening on the Mac. No notes from other podcast apps: an iPhone app cannot hear them.

## Start words for pictures and tests (all need `-sample`; on the Mac joined, `-note:first`)
`-open listen|notes|shows|queue|search|settings` · `-note <id>` or `first` · `-search <words>` · `-show <id>` or `first` · `-page copies|guide|news|press|limits` · `-playing` · `-kept` · `-sheet add|showsettings|words|speed` · `-look light|dark` · `-empty`.
