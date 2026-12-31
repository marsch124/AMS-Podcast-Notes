# AMS Podcast Notes — specification

🚧 0.1 is being built. This file holds every detail; so far the parts the foundation fixed. The lanes add theirs.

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
