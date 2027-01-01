# AMS Podcast Notes — what the lanes share (foundation, 31 Dec 2026)

Read `AMS-Podcast-Notes-LANE-RULES.md` first. This file is the contract between the ENGINE lane and the SCREENS lane.
Change a shared name only together with this file, and say so in your report.

## Build and test
- `swift test --package-path Core` — the rules (16 tests, seconds).
- `xcodegen generate` (the `.xcodeproj` is not in git; run it again after adding or removing a file).
- `xcodebuild -project AMSPodcastNotes.xcodeproj -scheme AMSPodcastNotes -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build`, and the same with `generic/platform=macOS`. Both must stay green.
- Screen test (compiles with `build-for-testing`; nobody runs it in the lanes): `UITests/PodcastNotesUITests.swift`.
- New source files are picked up by folder: no edit of `project.yml` needed for files under `App/Sources`, `Shared`, `Extensions/Controls`, `Core`.

## Who owns which file
| Files | Owner |
|---|---|
| `Core/**` (PodcastCore: model, rules, sample), `App/Sources/Store.swift`, `StartLog.swift`, `Theme.swift`, `PodcastNotesApp.swift`, `App/Sources/Engine/EngineTypes.swift`, `project.yml`, `App/Config/**`, `Tools/**` | foundation. A lane may ADD (a new rule file in Core with its test, a new helper in Theme) but changes an existing name only with a line in its report. |
| `App/Sources/Engine/Player.swift`, `Feeds.swift`, `Downloads.swift`, `NoteMaker.swift`, `Clips.swift`, new files in `Engine/`, `Shared/KeepIntent.swift`, `Extensions/Controls/**` | ENGINE. Fill the bodies; keep every property and signature listed below. |
| `App/Sources/Screens/**` (`PlayerSheet`, `NotesScreen`, `ShowsScreen`, `QueueScreen`, `SettingsScreen`, `GuideView`, new files), `UITests/**` | SCREENS. The four page structs keep their names (the shell makes them with `()`). |
| `Core/Sources/PodcastCore/Guide.swift`, `ChangeLog.swift`, `Docs/SPEC.md`, `Docs/what-to-test/**` | the texts helper / the lead. |

## Launch arguments
- `-sample` — invented data (`Sample.library()`) in a fresh temporary folder; never iCloud, no network. The engine stubs show sample values. Engine: with `-sample` never start audio, the microphone, speech or a network call.
- `-sample -empty` — the very first start, nothing there.
- `-uiTesting` — empty data in a temporary folder. `-testHome <name>` — the same temporary folder again.
- `-look light` / `-look dark`; `-open listen|notes|shows|queue|settings`; `-note <id>` (sample ids `note_sample1` … `note_sample6`); `-page copies|guide|news` (inside Settings).
- On the Mac write them joined: `-open:settings`.
- Store states for pictures: `-needsUpdate`, `-saveProblem`, `-cloudOff`, `-cloudFull`, `-waitingForCloud`.
- `Store.isSample`, `Store.isUITesting`, `LaunchArg.has("-x")`, `LaunchArg.value("-x")`.
- The test-copy guard: a build whose bundle id is not `com.schabbauer.AMSPodcastNotes` never opens the real iCloud folder (`Store.isTestCopy`).

## The parts, made once (`AppParts` in PodcastNotesApp.swift), read from the environment
All are `@MainActor @Observable` classes. In a view:
```swift
@Environment(Store.self) private var store
@Environment(Desk.self) private var desk
@Environment(Player.self) private var player
@Environment(Feeds.self) private var feeds
@Environment(Downloads.self) private var downloads
@Environment(NoteMaker.self) private var noteMaker
@Environment(Clips.self) private var clips
```
For a binding: `@Bindable var desk = desk` inside `body`. A page that opens on top (sheet) inherits the environment; give it `.notSavedAlert().testLook()`.
The engine classes get the store in their `init` (`Player(store:downloads:noteMaker:)`, the others `(store:)`); if one needs another part, add it to its `init` and to `AppParts.init`.

## Names in the data (PodcastCore)
- **Episode id** = `EpisodeMark.id(showID:key:)` = `"<show id>/<feed key>"`. `FeedEpisode.id`, `EpisodeMark.id`, `Note.episodeID` and the queue all use it. The feed's own `key` (guid, or the audio address) is only unique inside one show. Every `episodeID:` parameter below means this id.
- **Show id** = `Show.id(forFeed:)`: made from the feed address, so the same show added on two devices is one show. Always make a show with `Show(title:author:feed:artwork:language:)`.
- `Library` (the file `library.json`, format 1): `shows`, `episodes`, `notes` (`Records<T>`: `.items`, `.live`, `[id]`, `.put`), `queue: Queue`, `settings: AppSettings` (named so because `Settings` is SwiftUI's on the Mac).
  Reading: `liveShows`, `show(id)`, `episode(id)`, `note(id)`, `liveNotes`, `queued` (episode marks in order), `queue.ids`, `queue.contains(id)`, `inProgress`, `noteTimes(inEpisode:)`.
- `Show`: `title, author, feed, artwork, language, languageCode, downloadsBySelf, addedAt`.
- `EpisodeMark` (only episodes he touched): `showID, key, title, date, duration, audio, position, played, lastPlayedAt, isInProgress`.
- `FeedEpisode` (a feed's list, per device): `showID, key, title, date, duration, audio, kind, bytes, about, id`.
- `Note`: `showID, showTitle, episodeKey, episodeTitle, episodeDate, from, to, pressedAt, state, language, words, summary, comment, ownWords, clipFile`; `episodeID`, `statusLine` (plain words for every state, nil when ready), `headline` (the one line for a list), `timeText` ("23:11 – 23:56"), `link`; `Note.clipName(id)`.
  `Note.State`: `.waitingForSound`, `.makingWords`, `.ready`, `.soundOnly(plain words)`, `.failed(plain words)`.
  `setWords(state:words:summary:comment:language:clipFile:)` (the iPhone's part, one time stamp) and `setOwnWords(_:)` (his part, its own time stamp) merge separately between devices.
- `AppSettings`: `secondsBefore` 30, `secondsAfter` 15, `speed` 1, `sayKept` true, `askComment` true, `downloadsPerShow` 3, `sleepMinutes` 30; `AppSettings.speeds` (0.8…2.5), `AppSettings.speed(_:)` (clamped, steps of 0.1).
- Rules: `Clip.window(pressedAt:before:after:duration:)`, `TimeText.text(_:)` ("23:41", "1:02:03"), `TimeText.length(_:)` ("42 min"), `DayText.short(_:)` ("29 Dec 2026"), `NoteGroups.byEpisode(_:) -> [EpisodeNotes]`, `NoteSearch.filter(_:_:)` / `.matches`, `Summary.firstSentence(_:)`, `ShareText.text(_:)` (copy, share), `ShareText.paragonText(_:)` + `Paragon.captureLink(_:)` (the `amspara://capture?text=…` link), `Paragon.noteID(fromLink:)`, `Feed.parse(Data) -> ParsedFeed?` (`.episodes(for: show)`), `Feed.addresses(_:)` (https first, http only for an address given as http), `Feed.normal(_:)`, `BringIn.read(Data)`.
- `Sample.library()`, `Sample.shows`, `Sample.feedEpisodes(for:)`, `Sample.feedText` — invented, for `-sample`, pictures and tests.
- `Paint.listen / notes / note / shows / keep / settings / alarm` (day + night hex).

## Store (`App/Sources/Store.swift`) — the only thing that touches the shared file
`store.data: Library` (read only from outside). Everything changes through these; each stamps `changedAt` and saves.
- Shows: `addShow(_:)`, `editShow(id) { $0.downloadsBySelf = … }`, `fillShow(id) { … }` (what the feed says; no alert), `removeShow(id)` (Undo offered; its notes stay).
- Episodes: `remember(_ episode: FeedEpisode) -> EpisodeMark?` (once), `editEpisode(id) { $0.position = …; $0.played = …; $0.lastPlayedAt = … }`. 🚨 Every call rewrites the shared file 0.4 s later: say the position at pause, at stop, when the app leaves the screen and at most every 15–30 s while playing — never every second.
- Notes: `addNote(_:)` (at the press, state `.waitingForSound`), `fillNote(id) { $0.setWords(state: …, words: …) }`, `setOwnWords(id, text)` (typing), `removeNote(id)` (Undo offered).
- Queue: `queueAdd(_ episode: FeedEpisode, next:)` / `queueAdd(_ id:, next:)`, `queueRemove(id)`, `queueMove(id, to: index)` (index in the list without it — from `.onMove`: `to > from ? to - 1 : to`), `queueTake(id)` (the player took it).
- Settings: `editSettings { $0.secondsBefore = 20 }`.
- A function that returns `false` could not save (a newer version of the app has saved the data); the "Not saved" alert is already up — a page with Save stays open then. `store.refusesChanges()` asks the same before closing a form.
- Undo: `store.undo`, `takeBack()`, `say("…")` (a line without Undo); the shell shows `UndoBar`.
- Never silent: `StorageBanner()` at the top of every main page shows `localProblem`, `saveProblem`, `storageNotice`.
- iCloud: `fileState`, `cloudLine`, `inCloud`, `isCloudOff`, `syncNow()`, `syncing`, `lastSynced`, `safetyCopies`, `writeCopy`, `restore(from:)`.
- `store.clipsFolder: URL?` — `Clips/` beside the shared file (iCloud). nil for the first moment of a start. One file per note, named `Note.clipName(id)`, written once. On another device a file may still be coming from iCloud: `Copies.isOnDevice(url)`, else `startDownloadingUbiquitousItem`.
- `Bring in.json` is handled by the store alone: each show once, then the file is renamed `Brought in.json` and "Brought in 28 shows" is said. Feeds only has to notice new shows without a picture and read their feeds.

## Engine classes (stubs now; signatures fixed)
**Player** — `current: PlayingEpisode?` (`show`, `episode`, `artwork: URL?`, `id`), `isPlaying`, `position`, `duration`, `speed`, `sleepEndsAt: Date?`, `notesKeptInCurrent: [TimeInterval]`, `lastKeepMessage: String?` ("Kept" / "Nothing is playing"; clears itself), `problem: String?`.
`play(_ episode: FeedEpisode)`, `play(_ episode: EpisodeMark)`, `toggle()`, `seek(to:)`, `jump(by:)` (−15 / +30), `setSpeed(_:)`, `setSleep(minutes: Int?)` (nil or 0 = off), `playNext()`, `keep(from: KeepSource)` (`.button`, `.remote`, `.intent`).
**Feeds** — `episodes(for show:) -> [FeedEpisode]` (cached on the device, newest first), `episode(_ id:)`, `problem(for show:) -> String?`, `refresh(show:) async`, `refreshAll() async`, `search(_ words:) async -> [FoundShow]` (`title, author, feed, artwork, id`), `add(_ found:)`, `isRefreshing`, `lastRefreshed`, `lastProblem` (plain words).
**Downloads** — `state(of episodeID:) -> DownloadState` (`.none`, `.loading(0…1)`, `.here`, `.failed(plain words)`), `fetch(_ episode: FeedEpisode)`, `remove(_ episodeID:)`, `localFile(for episodeID:) -> URL?`, `bytesUsed: Int64`.
**NoteMaker** — `pending: Int`, `retry(_ noteID:)`.
**Clips** — `url(for note:) -> URL?`, `play(_ note:)`, `stop()`, `isPlaying(_ note:) -> Bool`, `playingNoteID`, `problem`.
**Added by ENGINE (31 Dec; nothing renamed)**
- `Player.play(_:at:)` (FeedEpisode and EpisodeMark: starts at that second, the jump waits until the sound is ready; `play` then `seek(to:)` keeps the jump too), `setSleepAtEndOfEpisode()` + `sleepsAtEndOfEpisode` (cleared by `setSleep(minutes:)`; at the end it stops and the queue's next does not start), `isListeningForComment` (the podcast paused, the microphone listens), `pause()`, `Player.nothingPlaying`. `notesKeptInCurrent` is now read live from the store. `Player.init` takes `clips:` too.
- `Downloads.removeAll()` (never the file in the player nor one a waiting note needs), `fetch(id:audio:auto:)`, `fetchBySelf(show:episodes:)`, `tidy()`, `onChange(_:)`. `Downloads.init(store:)` unchanged.
- `Feeds.init(store:downloads:)`; `Feeds.noInternet`, `Feeds.unreadable` (the two plain lines).
- `NoteMaker.line(for: note) -> String?` — use it INSTEAD of `note.statusLine` on a note: it also says what this iPhone is doing right now ("Words come when the episode has loaded", "Getting the German words ready"). `NoteMaker.init(store:downloads:)`, `adopt(_:)`, `kick()`.
- `Clips.commentURL(for:)`, `hasComment(_:)`, `playComment(_:)`, `isPlayingComment`, `Clips.coming`. `play(_:)` plays the sound bit and then his comment when no words could be made of it (`note.comment == NoteWords.commentAsSound`).
- Core: `EngineRules.swift` — `Loudness`, `CommentListener`, `Press`, `NoteWork`, `WordsLanguage`, `AutoDownloads`, `Refresh`, `Summary.checked`, `NoteWords` (the engine's fixed lines and `commentName`). 10 tests in `EngineRulesTests.swift` (26 in all).
- Engine quiet rule: `Engine.isQuiet` (`-sample` or `-uiTesting`) = no sound, microphone, speech or network; `Engine.plays` = iPhone/iPad and not quiet.
- Shell: `AppParts.init` makes `downloads` before `feeds` and passes the new parameters; `PodcastNotesApp` has `@UIApplicationDelegateAdaptor(EngineAppDelegate.self)` (iOS) for episodes that finish loading while the app is closed. App Shortcut: `Engine/Shortcuts.swift`.

**Fix round (31 Dec, after the review; nothing renamed)**
- Core: `CommentListener` measures against a creeping noise level (no "surely a voice" level any more); `Press.mayKeep` / `Press.isForEnded`; `Clip.lengthsDiffer`; `Note.streamedLength` / `Note.soundMayBeOff` (kept in the note's `extra`, so no new file format); `DownloadCheck.isSound`; `WordsLanguage.best`; `NoteWords.waiting(why:)`, `episodeGone`, `episodeGoneNote`, `noSoundFile`, `storageFull`, `lockedNoRecording`, `advertsDiffer`. 36 tests.
- `Player.waitingForInternet` (shown through `problem`); `Downloads.fetchAgainOnce(_:)`; `Words.best(from:languages:)`, `Words.Outcome.later`; `CommentRecorder.Result`; `Store.ownCopyOutOfReach`, `Store.showsComing`.
- `KeepNoteIntent.perform` now gives the answer line as its dialog.
- `NoteMaker.line(for:)` also gives `NoteWords.advertsDiffer` for a ready note whose loaded copy had another length.

**The Keep intent** — `Shared/KeepIntent.swift`: `KeepNoteIntent` (an `AudioPlaybackIntent`, so it runs in the app's process) calls `KeepDoor.keep`, which `AppParts` points at `player.keep(from: .intent)`. The Control (`Extensions/Controls/Controls.swift`) only draws the button. The App Shortcut ("Keep that in Podcast Notes", "Keep the last half minute in Podcast Notes") is in `Engine/Shortcuts.swift`.

## Shell and look (for SCREENS)
- `Desk`: `part: Part` (`.listen, .notes, .shows, .queue, .settings`), `openNoteID: String?` (set by a link `amspodcastnotes://note/<id>` or `-note`; the Notes page shows that note and sets it back to nil), `showsSettings` (the iPhone's gear, on Shows).
- iPhone: tabs with identifiers `tab-listen`, `tab-notes`, `tab-shows`, `tab-queue`. iPad and Mac: side bar rows with the same identifiers plus `tab-settings`. Mac: only Notes and Settings, and the line `mac-listening-line`. Page identifiers: `listen-screen`, `notes-screen`, `shows-screen`, `queue-screen`, `settings-screen`.
- Each page file under `Screens/` owns its `NavigationStack`.
- Theme: `Theme.listen / notes / note / shows / keep / settings / alarm`, `Part.colour`, `.mainButton(colour)` (always full colour, also on the Mac), `SoftButton(colour:)` (the small side button), `RemoveButton`, `PartHeading`, `IconBadge`, `Notice`, `SettingsRow`, `Flow`, `Spread`, `Theme.ink` / `Theme.wash`, `.screenID`, `.inlineTitle()`, `.macSheet()`, `count(3, "note")`, `AppVersion.text`.

## Info.plist choices
- Plain http: `NSAllowsArbitraryLoads` is on. A feed is fetched as a file, so the media-only exception would not let an http feed load; there is no narrower setting for "any host". The app asks https first (`Feed.addresses`).
- `UIBackgroundModes: audio`, microphone and speech texts, URL scheme `amspodcastnotes`, `LSApplicationQueriesSchemes: amspara`, no app group. Mac sandbox: iCloud + network client only (no microphone).

## Last fix round (ENGINE) — added, nothing renamed

- Core `CommentListener.inARow` (3): a voice is three loud readings in a row; speech right at the press is found by the loudest lasting level.
- Core `CutTrouble.answer(_:tries:inUse:)` and `CutTrouble.wantsFreshFile(_:)`: what to do when a sound bit cannot be made.
- `Downloads.fetchAgainOnce(_:evenInUse:)` (new parameter, default false), `Downloads.mayFetchAgain(_:)`, `Downloads.isPlayingNow(_:)`.
- `CommentRecorder.record(to:patience:)` (new parameter, default 0.7 s; the player gives 2.5 s when the app is in front).
- `LocalFile.look(_:_:)` → `.value / .absent / .outOfReach`; a list that is out of reach is never saved over.
- This iPhone's list of its own notes now lies in `Application Support/Notes/made here.json` (was a UserDefaults key).
- `Disk.lookForInbox()` and `Disk.Inbox`: the light look for `Bring in.json` (5 s in the first minute, then 45 s, not in the background; iCloud asked at most every 10 s).

## 0.3: the press and the words

- Core: `TimedWord`, `Sentences` (range, paragraphs), `Align`, `FeedTranscript`, `NameFix`, `Names`. `Note` gained `clipFrom`, `clipTo`, `wordTimes`, `fromShow`, `title`, `fixedWords`; the file is format 2 and an app of 0.2 can still read it. A note without `wordTimes` shows its words as plain text.
- `Press.kind` tells a new press from an echo and from "further back"; `Press.keeps` applies the setting for double or triple press.
- `NoteMaker.makeAgain(_:)` starts the words again; `giveUp` puts a finished note back as it was. A sound file that is only in iCloud is waited for and never cut a second time.
- `Clips.play(at:)` starts a note's sound at a word; `Clips.time` drives the lit word.
- `Player.practice`: while it is set, presses go to the practice page and keep nothing. `Practice` ends by itself after two minutes without a press.
- `Store.teach`, `removeName`, `setTitle`, `setFixedWords` are the only writers of names, titles and corrected words.
- `NoteWriting(id:what:)` opens `NoteEditor` for own words, title or corrected words.

## 0.4: the player
- Core `PlayerRules.swift` (`Jump`, `StepBack`, `ShowEnds`, `MobileDownloads`, `EpisodeLine`), `Chapters.swift` (`Chapter`, `Chapters`, `ShowText`), `SoundRules.swift` (`SoundMap`, `Silences`, `LevelKeeper`, `SoundChain`). `Library.currentFormat` 3, `leastFormat` 1.
- `Show.speed / skipStart / skipEnd`; `AppSettings.jumpBack / jumpAhead / stepBack / skipSilence / clearVoices / sameLoudness / mobile`; `Library.speed(forShow:)`.
- `Player`: `jumpBack()`, `jumpAhead()`, `chapter(next:of:)`, `hasOwnSpeed`, `setOwnSpeed(_:)`, `speakerName`. `setSpeed` changes the show's own speed when it has one.
- `EpisodeFacts` (environment): `look(_:duration:)`, `episodeID`, `chapters`, `text`, `isVideo`. `SoundReader`, `SoundTap` (iOS), `VideoSound`.
- `Downloads.fetch(id:audio:auto:small:)`; `Feeds.text(showID:key:)`.
- Background downloads do not work in an unsigned simulator build: sign it ad hoc to try them.

## 0.5 to 0.8
- Core `NoteList.swift` (`NotesPlace`, `NoteFilter`, `NoteGroups`, `Bin`), `Topics.swift`, `SendOut.swift` (`Paragon`, `ParagonLine`, `BookTip`, `ShowFile`, `Markdown`, `PlainFolder`, `PictureWords`), `Shelf.swift` (`ShowOrder`, `ShowGroups`, `Quiet`, `Rhythm`, `Upcoming`, `Told`, `EpisodeSearch`, `Suggest`, `Library.isPlayed / playedIDs(_:of:) / markPlayed(upTo:)`), `Look.swift` (`PaintPart`, `PaintChoice`, `Evening`, `soundsToRetire`). `Library.currentFormat` 7, `leastFormat` 1.
- `Show.group / tells / playedUpTo / chosenAt`: `Show.taking(from:)` keeps the group, the bell and the "played up to" chosen last (`chosenAt`, `playedSetAt`), whichever device's feed read is newer.
- `SendOut` (app): `pressed(_:)` remembers the notes of this iPhone until they are sent (`Notes/to send from here.json`; `paragonHandedOver` in UserDefaults); `commentOpen` holds a note back while his comment is still sound. `ShowFile.lostHeading` = the file is left alone.
- `Notices`: `begin(showID:list:)`, `askIfNeeded()`, `plan()`, `sent()`. Background refresh `com.schabbauer.AMSPodcastNotes.refresh`: plan, `Feeds.readTold()`, `sent()`.
- `NoteMaker.onPressed`, `hasOpenComment(_:)`; `Store.onPutBack`. A note in the bin keeps its unfinished files until `Bin.holds` ends.
- `Palette.shared` holds his colours; `FollowsLook` keeps it in step and sets the evening's dark look on the windows themselves.
- App groups `group.com.schabbauer.amspara` and `group.com.schabbauer.AMSReadingCompanion` are only used to hand something over; the app's own data never lies there.
