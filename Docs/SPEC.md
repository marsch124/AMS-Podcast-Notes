# AMS Podcast Notes — specification

Version 0.8. The marks and colours: "Signs in this app" in How it works (`Guide.swift`). The code's inner contract: `INTERFACES.md`.

## Data
- One shared file, `library.json` (format 7; versions back to 0.1 still read it), in the app's iCloud Drive folder "AMS Podcast Notes". Beside it: `Clips/` (one sound bit per note, `<note id>.m4a`, written once), `Safety copies/` (one a day, 60 kept, each read back before it counts), `Log/` (only when a start was slow).
- The file holds: shows, the episodes he touched (played, queued, kept a note in), notes, the queue, settings, the names he taught. The full episode lists of the feeds and the downloaded audio stay on each device.
- Every record has an id, the moment of its last change and, when removed, a tombstone. Two devices' copies are merged record by record: the newer change wins; a removal wins over any change made elsewhere without knowing; only "put back" (Undo, or a safety copy) lifts it.
- A note's words (made by the iPhone) and his own words (typed later) each carry their own time: when one device fills the words and another edits his own words, both stay. The same holds for his title and his corrected words (each its own time).
- A note also holds: which part of the episode its sound file covers (`clipFrom`, `clipTo`), when each word begins (`wordTimes`: tenths of a second, counted from the word before, one per word), whether the words are the show's transcript. Older versions keep these fields untouched.
- Since 0.5 a note also holds: not looked at yet (`isNew`; looked at on one device = looked at on all), in the archive (with its own time). Notes from before 0.5 count as looked at.
- Removed notes: the record stays as a tombstone with its words, shown in the bin for 30 days. 37 days after the removal its sound files are taken off `Clips/`, once per start, only after the shared file was really read; the words stay in the tombstone.
- The queue keeps a place number per episode, so an episode added on one device and one moved on another both stay.
- A show's id comes from its feed address: the same show added on two devices is one show.
- What a newer version of the app adds to the file is kept and written back untouched; a file that needs a newer version is shown but never written.

## Guards
- A device with nothing on it never writes an empty file over the real one; a file not fetched yet is waited for; a damaged file is parked untouched; conflict copies of iCloud are merged in; a change of Apple account never mixes data.
- A test copy (another bundle id, or `-sample` / `-uiTesting`) never opens the real iCloud folder.

## Rules
- The wanted part: from 30 s before the press to 15 s after (Settings), in the episode's own time, so the listening speed does not matter; never before the start or past the end.
- The sound file holds 15 s more at each end. When the words are there, the note is fitted to them: it begins with the sentence that was running at the start (at most 15 s earlier) and ends with the end of the sentence that was running at the end. No sentence border there: the nearest whole word. A language without full stops: a pause of 0.7 s ends a sentence. Notes from before 0.3 keep their part.
- Paragraphs: a new one after at least two sentences and a pause of 0.8 s, or after four sentences; never one of fewer than eight words at the end.
- Notes are grouped by episode: the episode with the newest note first; inside, in the order of the episode.
- Order of Notes: by episode or by date (one setting for all devices). By date: one heading a day, newest first.
- Filter: a time (this week, month, year, counted from the calendar), one topic, not looked at yet. It is never stored; a new start shows everything. A note opened while "Not looked at" is on stays in the list until it is switched off.
- Topics (`Topics.swift`): nine, at most two per note, found by word beginnings in German, English and Swedish in the title, words, summary, comment and own words. Worked out on each device, never stored.
- Search can look everywhere or in his comments only (spoken comment and own words). Archived notes are found and say "Archive".
- Several notes as one text: the episode once as a heading, each note under it with its time.
- Search looks in the title, the words (corrected ones when there are any), the summary, the spoken comment, his own words, the show and the episode; capitals and accents do not matter; every word typed must be found.
- The one-line summary falls back to the first sentence of the words (at most 120 letters).
- Copy, share and PARAGON get: his title, summary, the words in quotation marks, "Said right after: …", "My words: …", then show — episode (date), at the time. PARAGON also gets the link `amspodcastnotes://note/<id>`.
- `Bring in.json` in the iCloud folder (a list of `{ "title", "feed" }`): each show is added once, then the file is renamed `Brought in.json`.
- Feeds: RSS 2.0 with iTunes tags. An episode without sound is left out. https is asked first; http only for an address given as http.

## Sending (since 0.6)
- Task in PARAGON: the words (the note's line at first), then a link to the note and, with a date, ">2027-02-03" as PARAGON writes it; PARAGON's capture link, target Inbox. PARAGON opens.
- All notes of an episode: one entry (not a task) in PARAGON's Inbox, on one line: the episode, then each note's time as a link, its line and his own words. PARAGON makes no page of its own for something handed in from outside.
- Every note by itself (off at first): only notes kept after the switch, once the words are there or only the sound can be kept. The iPhone that took the note adds one line to PARAGON's waiting list (`capture-outbox.jsonl` in PARAGON's shared folder); PARAGON files it when it opens. It waits for his spoken comment to become words first. Sent once: a mark in the note (`sentAt`) and a list on the device. Changes made later are not sent again. Without PARAGON the notes wait, and Settings says so.
- Anna: her number or address is asked once and lies in the shared file (his own iCloud only). Apple's message page opens with the note's text; he presses Send.
- Book tip (iPhone, iPad): the title found in the words, to be changed; it is added to the list from which Reading Companion takes wishes (`pending-wishes.json` in its shared folder). A list that cannot be read is left alone.
- Apple Notes: the Mac opens Apple's own "new note" page. The iPhone has no such door: a share page with the apps opens, he chooses Notes.
- Picture: 380 points wide at three times the size, PNG, drawn on the device; the words (up to 420 letters) can be left out. Old pictures go after a day.
- Obsidian: a folder chosen on ONE device (kept on that device only). One Markdown file a show, rewritten a few seconds after a change, only when it says something else. Written only when the file is absent or carries the app's own mark and this show's id; another file with the same name is left alone and the next name ("… 2") is taken. Everything under "## My own lines" stays as he wrote it (any heading level, any capitals), and so does what he adds to the block at the top. A file without that heading is left alone, and Settings says so. A file still in iCloud is waited for. A show renamed by its feed starts a new file; the old one stays.
- Hand over everything: a new folder "Podcast Notes 1 Jan 2027" in the place he chooses: a folder for each show with one Markdown text per episode, `Sounds/`, and `My shows.md` with the feed addresses. Nothing that is there is overwritten. Sounds still in iCloud get two minutes in all; what is missing is counted and said.

## The press
- What keeps a note: the Keep button (player, small player), the "previous track" command (AirPods triple press, Garmin back, car back; or, when Settings › How to press says Double press, the "next track" command), the bookmark command, and one intent used by the Lock Screen / Control Centre control, Siri and the Action button.
- What does not: the other of the two (as delivered "next track": AirPods double press, Garmin skip) jumps ahead as far as Settings says (30 seconds at first). The skip buttons of the headphones, the Lock Screen and the player go back and ahead as chosen (15 and 30 at first).
- Order: the note is saved first; the podcast gets quieter and a voice says "Kept"; the podcast pauses and listens for a spoken comment (ends after about 2 seconds of silence, after about 3 seconds when nothing is said, at most 30 seconds); it carries on where it paused.
- A second press within 5 seconds: the same note begins 30 seconds earlier, each further press within 5 seconds of the last another 30, up to about four minutes or the start of the episode. The voice says how much ("Kept the last minute"), not while the microphone listens. The sound is cut only when these seconds are over. Two signals less than 0.8 s apart are one press. A press while he is speaking his comment ends the comment.
- A short buzz with every kept note (Settings): the soft one with the app in front, the iPhone's older buzz otherwise.
- Practise: plays a soft tick (iOS sends headphone and watch buttons only to the app that plays), shows which press arrived and how often; keeps nothing; the podcast is paused. It ends after two minutes without a press, and real presses keep notes again.
- Settings: seconds before (15, 30, 45, 60), seconds after (0, 15, 30), the voice, the buzz, the comment, which press keeps.

## From sound to words
- Apple's speech permission is asked for only when a language needs the older recogniser.
- When the seconds after the press have played, the part is cut from the loaded episode into a small sound file (mono) in `Clips/` in the app's iCloud folder. An episode that is not loaded yet is fetched first.
- Words are made on the iPhone: Apple's transcriber (English, German and others), else Apple's dictation model (Swedish and others), else the older recogniser on the device. The language pack comes from Apple the first time. No sound is ever sent away.
- The show's own transcript (feed tag `podcast:transcript`: vtt, srt, json, html or plain text; the first of these) is fetched from the show's address and searched for what the iPhone heard. At least 60 % of the words must be the same, else the iPhone's words stay. The times come from the iPhone's hearing, because adverts shift a transcript's own times. Not fetched (no internet): the iPhone's words; "Make the words again" tries again.
- Names he taught: given to Apple's engine to listen for, and put in place of what it hears (whole words, big or small letters alike). A correction that turns up to three words into something with a capital letter (not only because a sentence begins) is offered as a name to learn.
- Make the words again: from the kept sound, on the iPhone or iPad. The old words stay until the new ones are there, and stay for good when none come, when the language is not on the device yet, or when the sound is gone. A sound file that is still in iCloud is waited for, never cut a second time. Corrected words are replaced only after a question.
- Names in the words: people by Apple's name finder on the device (Swedish: two or three words with capital letters in a row), books by quotation marks or by "the book …"; also the taught names.
- The language is the one the feed names; without one, the languages of the iPhone, then English, Swedish, German.
- The one line: Apple's model on the device when there is one, else the first sentence.
- Unfinished work is taken up again at the next start. Only the iPhone that took the press works on a note; "Try again" takes it over.

## Player, downloads, feeds
- Speed 0.8 to 3 in steps of 0.1 with the pitch kept; sleep timer 15, 30, 45, 60 minutes or the end of the episode; the queue plays on by itself.
- Own speed of a show: switched on in the player ("Only for this show", it takes the speed of the moment) or in Show settings. Then the speed buttons change only this show. Off: it goes with all shows again. Settings › Speed is always the speed of all shows.
- Jumps: back and ahead each 10, 15, 30, 45 or 60 seconds (15 and 30 at first).
- Back after a pause: 0, 3, 5 or 10 seconds (3 at first), never before the start nor back into a jumped-over opening. Not after his spoken comment (it carries on where it paused), nor when he moved the line meanwhile.
- Opening and end of a show: 0 to 5 minutes each, in steps of 5 seconds, in Show settings. An episode begun from its start begins after the opening; it counts as played where the end begins. Too short an episode (less than a minute would be left) is played whole. When he moves into the end himself, it plays to its real end.
- Chapters come from the first of these that has any: the sound file (mp3 and m4a chapter marks), the feed (`psc:chapter`), the feed's chapter file (`podcast:chapters`), at least three lines of the text that begin with a time. "One back" goes to the start of the running chapter, in its first seconds to the one before.
- Episode page: title, show, chapters, the text (`content:encoded`, else the description). Only web and mail links open; times jump. The texts of a show's newest 150 episodes are kept on the device, at most 40 000 letters each.
- Same loudness for every show (on at first): speech is brought to −19 dB, at most 12 dB up or down. The loudness is read from the loaded file; from the internet it is listened for while playing. Peaks are held under the limit.
- Clearer voices (off at first): below 110 Hz goes, 5 dB more around 2800 Hz, quiet words come up. Measured after the loudness is evened out.
- Skip silence (off at first): a pause keeps a short rest and the remainder is jumped over. The file is read once and the result kept on the device. Only in the file, never from the internet (its copy may hold other adverts); when the file arrives while he listens and is as long as the internet's copy, playing goes over to it.
- Speaker: Apple's own list (AirPlay). The name of the speaker stands under the sign while it plays there. On such a speaker a note is kept without asking for a spoken comment.
- Video podcasts: when a feed also gives the sound alone, that is taken. Else only the sound is played, also with the screen off. Once loaded, the sound is taken out of the file and the picture goes (never of the episode in the player nor of one a note waits for).
- A bar under an episode (Shows, queue): how far he has listened; none for one not begun or played.
- It pauses when the headphones leave and for a call.
- New episodes that come by themselves: the newest episode of a new show, then up to the number in Settings (1, 3, 5, 10) of newer ones. On Wi-Fi always; over the mobile network never (at first), small ones (up to 60 MB; when the feed gives no size, up to an hour), or always. The iPhone's Low Data Mode is respected. A tap on Download, and an episode he plays, use any network. Played files go after a day.
- A show added by its address has the address as its name until its feed is read.
- Feeds are read at the start, on pull-down and at most every few hours. Search uses Apple's podcast directory.

## Shows and episodes (since 0.7)
- Order of the Shows page: by name, by group, most notes first. Order and covers are settings that travel between the devices.
- Group: one for each show, in Show settings; Training, News and Evening are offered, others are typed. Capitals make no difference. Shows without one stand last, under "No group".
- Covers: as many in a row as fit; under each its name and how many new ones, or how many notes when that is the order.
- Played by the day: "This and all older played" stores one day in the show (`playedUpTo`). Every episode up to it counts as played, unless it has a mark of its own; those with a mark that are older are marked played too. Files of them that came by themselves go; what he fetched himself or queued stays. Between two devices the day, the group and the message go by the time he chose them, so a safety copy brought back also takes them back. It asks first and says how many.
- Coming days: worked out on the device from the last twelve days on which a show had an episode; at least four are needed. A weekday counts when it came at least every other week. Slower shows: the middle distance between two episodes. A day that already brought an episode is not expected again. A weekly show silent for more than four weeks is left out.
- Not played for months: nothing played and no note for three months, counted from the day it was added at the earliest. Longest first.
- Message: only on the iPhone, off at first, one switch for each show. From the moment it is switched on; at most three a show at a time; none for an episode older than a week, played, or while the app is open. New = not seen in the feed before on this iPhone, so a late episode with an older date is told too and none twice. Each iPhone asks for the permission itself, the next time it is open. iOS decides when the app may look (asked for: not before one hour); only the chosen shows are read then. A tap opens the show. When messages are not allowed, Show settings says so.
- Search › Episodes: the episode lists and texts that are on the device; every word must be there; title and show's name before text, then the newest; at most 100.
- Shows that fit: the three topics most notes are about, each searched in Apple's list with ONE fixed word in the language of most of those notes (English, German, Swedish). No words of a note, no names and no titles are sent. Shows he has are left out; at most four a topic.

## Look, sounds, check (since 0.8)
- Colours: eight (blue, indigo, violet, plum, green, olive, copper, slate) for five parts (player, Notes, one note, Shows and queue, Settings); no teal, no red, no gold. Keep stays gold, a failure red. No two parts share a colour: choosing one that another part has makes the two change places. White words stand out at least 4.5 to 1 on every day colour. The choice travels between the devices.
- Calm look: off at first. From 18, 19, 20 (first choice), 21 or 22 o'clock until 6: the dark look on every page and colours a third of the way to a warm grey. Looked at every half minute while it is on.
- App icon: iPhone and iPad, each device for itself; the same hand-drawn symbol on six calm grounds (`Tools/make-icon.swift` draws them all). iOS shows its own message after the change.
- Sounds of your notes: the size of all files in `Clips/`, counted when Settings opens.
- Remove sounds after a year: off at first. It asks when there are such notes now and says how many; it cannot be undone. Only for notes with words, and only when his spoken comment is there as words too. The note gets a mark (`soundGoneAt`) first, then the files go; the mark wins over any other device's copy. Looked at once per start and when it is switched on.
- Is all fine?: headphones (what is connected), microphone (allowed, switched off, not asked), words (which of English, Swedish and German are ready, which come with their first note), messages when a show has them on, iCloud. Each says Fine, Not now or Look here; "Allow" or "Open Settings" where that helps. Looked at again when he comes back to the app. The Mac checks iCloud only.

## The pages (after Apple's guidelines)
- iPhone and iPad: Apple's tab bar with Notes, Shows, Queue and Search. The bar gets smaller when he scrolls down (iPhone). Settings opens on top from the gear on Notes and Shows.
- Small player: in Apple's place (iPhone: above the tab bar; iPad: at the foot), on every page. Cover, title, time left; Pause and Keep. For four seconds after a press it says what the press did; while the podcast listens it says "Say your comment, or wait"; when the episode cannot play it says why. Folded, the message stands in place of the title. With nothing loaded: "Nothing is playing".
- Player: a page on top, opened from the small player, by "Episode" on a note, or by `-open listen`. Cover, title, the running chapter with one back and one on (only when there are chapters), time line with gold bars and small gaps where chapters begin (none above 40 chapters), jump back / play / jump ahead, Keep (gold, the one main button), one line, then Speed, Sleep, Speaker, Episode and Queue on one piece of glass. The largest cover that leaves everything on the screen is used; with very large text the page scrolls. The line under Keep shows, in this order: "Say your comment", what the press did, what the player waits for or could not do, the other way to press.
- Its colour comes from the cover: the strongest colour, darkened until white words can be read on it (at most 0.24 light), never teal (moved to blue); a cover without colour gives a calm grey-blue. It carries no meaning.
- Notes: by episode, with the show's cover. iPad: the list and the open note side by side. Mac: the same, with the search field above the list; Settings is a window of its own (Command and comma).
- Notes shows one place at a time: all notes (without the archive), one show's (with the archived ones, marked "In the archive"), the archive, or the bin. Another place than all has "All notes" at the top left.
- A note counts as looked at when he opens it; the one iPad and Mac open by themselves after three seconds.
- Swipe to the right: Copy, PARAGON; to the left: Remove, Archive. The same by holding (right click on the Mac). Remove asks nothing: Undo for 10 seconds, then the bin.
- Choose several: Copy, Share, PARAGON, Archive, Remove for all chosen; in the bin: Put back.
- One note: the episode, the one line, then Play, Copy, PARAGON, Anna and Episode (not on the Mac); the words, his comment, his own words. All ways to send are at the top right; behind the three dots: Change the title, Make the words again (iPhone, iPad), Remove.
- The words: a tap on a word plays from there, the word being said is lit (blue), names are bold and violet. Under them: what a tap does, "From the show's own transcript", "Corrected by you". Notes from before 0.3 have no word times until their words are made again.
- Correct a word: one page with the whole text; "Put back the words as they were heard"; the names it can learn, each with a switch (off until he turns it on).
- My own words, the title and a correction: typed text is also kept on this device until Save or Cancel, and offered again ("From last time, not saved yet") when the app ended in between. If the stored words changed meanwhile, both texts stay, the other device's first. If the note was removed meanwhile, the page stays open with "Copy my words".
- A link to a note waits while he writes; the note opens when the page closes.
- Every typed field stands in one framed box (`SeenBox`), seen when empty by day and night, with a name above it and an example inside.
- Search: every word typed must be in a note (as under Rules), or in a show's name or author.
- How it works: pictures of the real pages by day and night with invented data, made by `Tools/guide-pictures.py`; a tap opens one bigger.

## Not yet there
- No page of its own on the car screen (needs Apple's permission). No listening on the Mac. No notes from other podcast apps: an iPhone app cannot hear them.

## Start words for pictures and tests (all need `-sample`; on the Mac joined, `-note:first`)
`-open listen|notes|shows|queue|search|settings` · `-note <id>` or `first` · `-search <words>` · `-show <id>` or `first` · `-page copies|guide|news|press|limits|names|practice` · `-arrived` (practice) · `-hear` (the open note plays) · `-teach` (with `-sheet correct`: a corrected name) · `-playing` · `-kept` · `-sheet add|showsettings|words|title|correct|name|speed|episode` · `-place archive|bin|show` · `-choose` · `-period week|month|year` · `-topic <id>` · `-sheet counts|sendtask|sendpicture|sendbook|sendanna` · `-page send` · `-obsidian` · `-shelf upcoming|quiet` · `-order name|group|notes` · `-grid` · `-look-in episodes` · `-sheet add` · `-page look|check` · `-evening` · `-look light|dark` · `-empty`.
