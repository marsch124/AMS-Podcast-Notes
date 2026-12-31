# The screens of AMS Podcast Notes 0.1 — the exact words on each page (facts for the guide writer)

Invented examples only. Identifiers in `code` are the accessibility identifiers (screen tests, pictures).

## Listen (blue) — `listen-screen`
- Title bar: "Listen".
- Picture of the show (a white microphone on blue when it has none).
- Episode title, one line (`listen-title`); grey under it "The Morning Desk · 29 Dec" (`listen-show`; the year is added when it is not this year).
- Time line (`listen-timeline`): blue up to now, a small gold bar where a note was kept. Drag anywhere on it to move.
- Under it: "23:41" (`listen-time`) · gold bookmark "2 notes kept" (`listen-kept-count`, only when there are some) · "−18:19" (`listen-left`).
- Three round controls: back 15 (`listen-back`), play / pause (`listen-play`), ahead 30 (`listen-ahead`).
- Main button, gold, full width: "Keep the last half minute" (`listen-keep`). With other settings: "Keep the last minute", "Keep the last 45 seconds".
- Grey line under it: "or triple press on the AirPods" (`listen-keep-hint`). For four seconds after a press: gold bookmark + the player's own word, "Kept" (`listen-kept`).
- Chips, indigo, one row: "Speed 1.2" (`listen-speed`), "Sleep off" / "Sleep 30 min" (`listen-sleep`; the minutes count down), "Queue 3" (`listen-queue`, opens Queue).
- Speed window (`speed-picker`): "Slower" · "Speed 1.2" · "Faster" (a tenth each), and the usual speeds 0.8 · 1 · 1.2 · 1.5 · 1.8 · 2 · 2.5 (the chosen one full indigo).
- Sleep menu: "Off", "15 min", "30 min", "45 min", "60 min", "End of episode".
- When the player cannot play: red triangle + its reason (`listen-problem`).
- Nothing loaded (`listen-empty`): "Nothing is playing" / "Choose an episode from your shows." / main button "Choose an episode" (`listen-choose`, opens Shows).

## Mini player — `mini-player` (above the tab bar on Notes, Shows, Queue and their inner pages; iPhone and iPad; only while an episode is loaded)
- Small picture, episode title, grey show name (a tap opens Listen, `mini-open`); play / pause (`mini-play`); small gold button "Keep" (`mini-keep`).
- For four seconds after Keep the show name gives way to gold "Kept" (`mini-kept`).

## Notes (green) — `notes-screen`
- Title bar: "Notes". Search field on top: "Search your notes" (`notes-search`), a cross to empty it (`notes-search-clear`); while searching, beside it "2 of 6 notes" (`notes-count`).
- Groups by episode, the episode with the newest note first. Heading: episode title in green; grey "The Morning Desk · 2 notes".
- Row (`note-<id>`): grey time "23:11", then the note's one line (one or two lines).
- A note without words yet shows its state in grey instead (`note-status-<id>`): "Keeping the sound …", "Making the words …", "Sound kept. Swedish words cannot be made on this iPhone." A failed one: red triangle + its reason, e.g. "The sound bit could not be cut. Tap Try again."
- No notes (`notes-empty`): "No notes yet" / "While you listen, press Keep or triple press on the AirPods." / "The last half minute lands here as a note." On the Mac: "Keep notes on the iPhone while you listen." / "They come here through iCloud."
- Search finds nothing: "No note has these words."
- iPad and Mac: the list on the left (the chosen row light green), the note on the right; nothing chosen and no notes: "No notes yet".
- A link to a note that is gone: the line "This note is not here any more."

## One note (purple) — `note-screen` (iPhone title bar: "Note")
- Heading: the one line that sums it up, up to three lines (`note-heading`); without words yet: "Note at 15:12".
- Grey: "Why small routines stick · The Morning Desk · 23:11 to 23:56" (`note-source`).
- Main button, blue: "Play this bit again" (`note-play`); while it plays: "Stop". Beside it in grey how long the bit is: "45 sec". Without a sound bit yet the button is pale and under it: "The sound bit is not ready yet."
- "The words" (`note-words`): the words, selectable. Or the state in grey; a failed note: red triangle, the reason, and the small button "Try again" (`note-retry`).
- "What I said" (`note-comment`): his spoken comment; not shown when there is none.
- "My own words" (`note-own`): his words, with the small button "Change"; when empty the button says "Write" (`note-own-edit`). A tap anywhere on the card opens the editor too.
- Small purple buttons: "Copy" (`note-copy`; says "Copied"), "Share" (`note-share`), "To PARAGON" (`note-paragon`; when PARAGON is missing: "PARAGON is not on this device"), iPhone and iPad: "Open the episode here" (`note-open-episode`; plays the episode from the note's start and shows Listen; when the episode is gone: "This episode is not in your shows any more."), and grey-blue "Remove" (`note-remove`).
- Remove asks once: "Remove this note?" / "You can undo it for 10 seconds." / "Remove" · "Cancel". Then the bar "Removed “…”" with "Undo".
- Editor (`words-screen`): title "My own words", "Cancel" (Mac: Escape) and "Save" (Mac: Command-Return). Enter is a new line.

## Shows (indigo) — `shows-screen`
- Title bar: "Shows"; "+" = "Add a show" (`shows-add`); on the iPhone the gear = Settings (`shows-settings`).
- Row (`show-<id>`): picture, name, grey "1 new · last 29 Dec" ("new" = came out after you added the show and not played or started; without new ones: "last 29 Dec"; nothing read yet: "No episodes yet"). A feed that could not be read: red triangle "The feed could not be read".
- Under the list: "Pull down to look for new episodes." (while reading: "Looking for new episodes …"). When the last look failed: red triangle + the reason on top (`shows-problem`).
- No shows (`shows-empty`): "No shows yet" / "Add a show by its name, or paste its feed address." / main button "Add a show".

### A show's page — `show-page` (title bar: the show's name)
- Top: picture, the author, grey "3 episodes · downloads by themselves"; small button "Show settings" (`show-settings`).
- "Episodes" in indigo, grey "newest first". Row (`episode-<id>`): title (two lines), grey "29 Dec · 42 min" (started: "· 18 min left"; in the player: blue title and "· in the player"); on the right: gold bookmark + number of notes, the played tick, the download mark.
- Under the list: "Tap plays. Swipe or hold an episode for the queue, the download and “played”."
- Swipe left: "Add to queue", "Play next". Swipe right: "Mark played" / "Not played".
- Hold: "Play", "Play next", "Add to queue" / "Take out of the queue", "Download" / "Remove download", "Mark played" / "Mark not played".
- Lines said at the foot: "Added to the queue", "Plays next".
- No episodes: "No episodes here yet. Pull down to read the feed again." Show gone: "This show is not in your list any more."

### Show settings — `show-settings-screen` ("Cancel" / "Save")
- Switch "Downloads by themselves"; grey "The newest 3 episodes of this show are kept on the iPhone."
- "Remove show"; grey "Your notes from this show stay." It asks once: "Remove “The Morning Desk”?" / "Your notes from this show stay. You can undo it for 10 seconds." / "Remove show" · "Cancel".

### Add a show — `add-show-screen` ("Cancel" / "Done")
- "Search by name": field "Name of the show" (`add-name`) and the small button "Search" (`add-search`). "Searching …"; "Nothing found for “…”."
- A found show: picture, name, author, small button "Add" (`add-result-<id>`). Chosen: grey "Will be added" and the button turns into "Don't add". Already his: grey "In your list", no button.
- "Or paste a feed address": field "https://…" (`add-address`). A wrong one: "This does not look like a feed address."
- Grey at the foot: "Done adds what you chose." / "Done adds 2 shows." Done adds them and says "Added “…”" or "Added 2 shows". Cancel adds nothing.

## Queue (indigo) — `queue-screen`
- Title bar: "Queue". Heading "Up next", grey "3 episodes · 2 h 2 min" (what is left to hear).
- Row (`queue-<id>`): picture, title, grey "Slow Miles Club · 39 min left", the download mark, and on iPhone and iPad the three lines.
- Under the list: "Tap plays now. Hold and drag to arrange. Swipe to take one out." (Mac: "Drag to arrange.")
- Swipe left: "Take out". Hold: "Play now", "Play next", "Take out of the queue".
- Empty (`queue-empty`): "The queue is empty" / "Open a show, then swipe or hold an episode: Add to queue." / main button "Go to Shows".

## Settings (grey-blue) — `settings-screen` (iPhone: opens from the gear on Shows, closes with "Done")
- "Keep" (iPhone, iPad): "Seconds before the press" 15 · 30 · 45 · 60; "Seconds after the press" 0 · 15 · 30; switch "A voice says Kept"; switch "Ask for my spoken comment"; grey "After the press the podcast waits a moment for your comment, then carries on."
- "Player" (iPhone, iPad): "Downloads kept per show" 1 · 3 · 5 · 10; "Speed" with − and + (0.8 to 2.5).
- "Storage" (iPhone, iPad): "Downloads on this iPhone" / "412 MB"; "Remove all downloads" asks once: "Remove all downloads?" / "The episodes stay in your shows and can be loaded again. Your notes and their sound bits stay."
- "Good to know": "How to press" / "Every way to keep a note"; "What this app can and cannot do".
- "iCloud": the iCloud line, "Sync now", "Safety copies" / "One a day".
- "About": "How it works" / "With Signs in this app"; "What's new"; "Version 0.1 (1)".

### How to press — `press-screen`
- "These keep a note" (gold): "AirPods: triple press" / "Press the stem three times." · "Garmin watch: the back button" / "In the watch's music controls, press back (previous track)." · "Lock Screen button" / "1. Hold a finger on the Lock Screen and tap Customise." "2. Take out one of the two round buttons at the bottom, tap the empty place and choose Keep from Podcast Notes." "3. Tap Done." · "Action button" / "In the iPhone's Settings: Action Button, then Shortcut, then choose Keep That from Podcast Notes." · "Siri" / "Say “Keep that in Podcast Notes”." · "The big button" / "Keep, on the Listen page. The small Keep above the tab bar does the same."
- Grey: "Each keeps the last half minute (or what you set) of what is playing in Podcast Notes."
- "These do not": "Double press and the Garmin skip button" / "They jump 30 seconds ahead, as before. They keep nothing."

### What this app can and cannot do — `limits-screen` (title bar "Can and cannot")
- "Only podcasts played in Podcast Notes" / "A press while another app plays keeps nothing."
- "The words are made on this iPhone" / "Nothing is sent anywhere, and it costs nothing."
- "Swedish words may be less exact" / "They come from Apple’s dictation. When no words can be made, the note keeps its sound and its time."
- "The words appear a little after the press" / "The sound is kept at once; the words follow."
- "The Mac reads and searches" / "Listening is on the iPhone. The Mac plays a note's sound bit."

## Mac
- Only Notes and Settings in the side bar, and the line "Listening is on the iPhone". Settings shows no Keep, Player or Storage part.

## Launch arguments for pictures (all need `-sample`; on the Mac write them joined, `-note:first`)
- From the foundation: `-open listen|notes|shows|queue|settings`, `-note <id>`, `-page copies|guide|news`, `-look light|dark`, `-empty`.
- New in the screens: `-note first` (the first note of the list) · `-search <word>` (Notes with a search) · `-show first` or `-show <show id>` (a show's page) · `-page press|limits` (the two new Settings pages) · `-playing` (the pause sign shows) · `-kept` (the gold "Kept" line stays on Listen) · `-sheet add` (Add a show, searched for "morning") · `-sheet showsettings` (with `-show first`) · `-sheet words` (the own-words editor, with `-note first`) · `-sheet speed` (the speed window on Listen).
