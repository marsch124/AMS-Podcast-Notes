import XCTest
@testable import PodcastCore

// One small data test per rule. Invented shows and notes only.
final class RulesTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    private func note(_ id: String = "note_a", episode: String = "e1", from: Double = 100, pressed: Double = 0, words: String = "", own: String = "") -> Note {
        Note(id: id, showID: "show_x", showTitle: "The Morning Desk", episodeKey: episode, episodeTitle: "Why small routines stick", from: from, to: from + 45,
             pressedAt: at(pressed), state: .ready, words: words, ownWords: own, now: at(pressed))
    }
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    func testClipWindow() {
        var w = Clip.window(pressedAt: 1421, before: 30, after: 15, duration: 2520)
        XCTAssertEqual(w.from, 1391); XCTAssertEqual(w.to, 1436)
        w = Clip.window(pressedAt: 12, before: 30, after: 15, duration: 2520)      // near the start
        XCTAssertEqual(w.from, 0); XCTAssertEqual(w.to, 27)
        w = Clip.window(pressedAt: 2515, before: 30, after: 15, duration: 2520)    // near the end
        XCTAssertEqual(w.from, 2485); XCTAssertEqual(w.to, 2520)
        w = Clip.window(pressedAt: 500, before: 30, after: 15, duration: 0)        // length not known
        XCTAssertEqual(w.from, 470); XCTAssertEqual(w.to, 515)
    }

    func testTimeText() {
        XCTAssertEqual(TimeText.text(7), "0:07")
        XCTAssertEqual(TimeText.text(1421), "23:41")
        XCTAssertEqual(TimeText.text(3723.9), "1:02:03")
        XCTAssertEqual(TimeText.text(-5), "0:00")
        XCTAssertEqual(TimeText.length(45), "45 sec"); XCTAssertEqual(TimeText.length(3900), "1 h 5 min")
    }

    func testMergeNewerWinsAndTombstonesWin() {
        var a = Library(), b = Library()
        var show = Show(title: "The Morning Desk", feed: "https://feeds.example.com/morning-desk", now: at(0))
        a.shows.put(show); b.shows.put(show)
        show.title = "The Morning Desk (new)"; show.touch(at(10)); b.shows.put(show)
        XCTAssertEqual(Library.merged(a, b).show(show.id)?.title, "The Morning Desk (new)")
        XCTAssertEqual(Library.merged(a, b), Library.merged(b, a))
        // Removed on one device, changed later on another that did not know: it stays removed.
        var n = note(); a.notes.put(n); b.notes.put(n)
        a.removeNote(n.id, now: at(20))
        n.setOwnWords("typed without knowing", now: at(30)); b.notes.put(n)
        let m = Library.merged(a, b)
        XCTAssertNil(m.note(n.id)); XCTAssertEqual(m.notes.items.count, 1)
        // Undo brings it back, and that holds against the other copy too.
        var back = m; back.putBack(removedAt: m.notes.items[0].removedAt!, now: at(40))
        XCTAssertNotNil(Library.merged(back, a).note(n.id))
    }

    func testWordsAndOwnWordsBothStay() {
        let start = note()
        var phone = start, mac = start
        phone.setWords(state: .ready, words: "The routine that sticks is small.", summary: "Small routines stick.", now: at(50))
        mac.setOwnWords("Try it with the stretch.", now: at(60))       // the Mac is newer as a whole
        for m in [mergeRecord(phone, mac), mergeRecord(mac, phone)] {
            XCTAssertEqual(m.words, "The routine that sticks is small."); XCTAssertEqual(m.summary, "Small routines stick.")
            XCTAssertEqual(m.ownWords, "Try it with the stretch.")
        }
        // Merging the mixture with either side again changes nothing.
        let mixed = mergeRecord(phone, mac)
        XCTAssertEqual(mergeRecord(mixed, phone), mixed); XCTAssertEqual(mergeRecord(mac, mixed), mixed)
    }

    func testQueueMergesAndKeepsOrder() {
        var a = Library(); a.queue.add("s/1", now: at(0)); a.queue.add("s/2", now: at(1)); a.queue.add("s/3", now: at(2))
        var b = a
        a.queue.move("s/3", to: 0, now: at(10))          // one device drags the last to the top
        b.queue.add("s/4", now: at(11)); b.queue.remove("s/1", now: at(12))   // the other adds one and removes one
        let m = Library.merged(a, b)
        XCTAssertEqual(m.queue.ids, ["s/3", "s/2", "s/4"])
        var c = m; c.queue.add("s/9", next: true, now: at(20))
        XCTAssertEqual(c.queue.ids.first, "s/9")
    }

    func testGroupingByEpisode() {
        let notes = [note("n1", episode: "old", from: 900, pressed: 0), note("n2", episode: "new", from: 800, pressed: 100),
                     note("n3", episode: "new", from: 200, pressed: 200), note("n4", episode: "old", from: 100, pressed: 50)]
        let g = NoteGroups.byEpisode(notes)
        XCTAssertEqual(g.map(\.notes).map { $0.map(\.id) }, [["n3", "n2"], ["n4", "n1"]])
    }

    func testSearchIgnoresCapitalsAndAccents() {
        var n = note(words: "A good Smörgås needs time.", own: "Für später")
        n.comment = "Ask Ines"
        XCTAssertTrue(NoteSearch.matches(n, "smorgas TIME"))
        XCTAssertTrue(NoteSearch.matches(n, "fur"))
        XCTAssertTrue(NoteSearch.matches(n, "morning desk"))       // the show
        XCTAssertTrue(NoteSearch.matches(n, "ines routines"))      // comment + episode
        XCTAssertFalse(NoteSearch.matches(n, "smorgas tomorrow"))
        XCTAssertEqual(NoteSearch.filter([n], "  ").count, 1)
    }

    func testFirstSentence() {
        XCTAssertEqual(Summary.firstSentence("Plan the restart. Then the habit."), "Plan the restart.")
        XCTAssertEqual(Summary.firstSentence("It took 3.5 hours, e.g. on a Sunday! Then rest."), "It took 3.5 hours, e.g. on a Sunday!")
        XCTAssertEqual(Summary.firstSentence("no full stop here"), "no full stop here")
        let long = Summary.firstSentence(String(repeating: "word ", count: 60))
        XCTAssertTrue(long.count <= 121 && long.hasSuffix("…"), long)
        XCTAssertEqual(Summary.firstSentence("  "), "")
    }

    func testShareTextAndParagonLink() {
        var n = note(from: 1391, words: "Plan the restart.", own: "Good one")
        n.summary = "Restarts matter."; n.comment = "For January"; n.episodeDate = Date(timeIntervalSince1970: 1_798_520_400)   // 29 Dec 2026
        XCTAssertEqual(ShareText.text(n, calendar: utc), """
        Restarts matter.
        “Plan the restart.”
        Said right after: For January
        My words: Good one
        The Morning Desk — Why small routines stick (29 Dec 2026), at 23:11
        """)
        XCTAssertTrue(ShareText.paragonText(n, calendar: utc).hasSuffix("\namspodcastnotes://note/note_a"))
        XCTAssertEqual(Paragon.captureLink("Plan & rest: ö\n1"), "amspara://capture?text=Plan%20%26%20rest%3A%20%C3%B6%0A1")
        XCTAssertEqual(Paragon.noteID(fromLink: "amspodcastnotes://note/note_a"), "note_a")
        XCTAssertNil(Paragon.noteID(fromLink: "amspodcastnotes://show/x"))
        // Sound only: no empty quote.
        var s = note(from: 60); s.state = .soundOnly("")
        XCTAssertEqual(ShareText.text(s, calendar: utc), "The Morning Desk — Why small routines stick, at 1:00")
    }

    func testEveryStateHasPlainWords() {
        var n = note()
        for s in [Note.State.waitingForSound, .makingWords, .soundOnly(""), .soundOnly("Sound kept. Swedish words cannot be made on this iPhone."), .failed("")] {
            n.state = s
            XCTAssertFalse((n.statusLine ?? "").isEmpty, "\(s)")
            XCTAssertFalse(n.headline.isEmpty)
        }
        n.state = .ready; XCTAssertNil(n.statusLine)
    }

    func testFeedParser() throws {
        let feed = try XCTUnwrap(Feed.parse(Data(Sample.feedText.utf8)))
        XCTAssertEqual(feed.title, "The Morning Desk"); XCTAssertEqual(feed.author, "Halden Audio"); XCTAssertEqual(feed.language, "en-gb")
        XCTAssertEqual(feed.artwork, "https://media.example.com/morning-desk/cover.jpg")
        XCTAssertEqual(feed.episodes.map(\.title), ["Why small routines stick", "The two-minute rule, tested", "A calendar with nothing in it"])   // newest first, no sound = left out
        let e = feed.episodes
        XCTAssertEqual(e[0].key, "morning-48"); XCTAssertEqual(e[0].duration, 2520); XCTAssertEqual(e[0].bytes, 20_160_000); XCTAssertEqual(e[0].kind, "audio/mpeg")
        XCTAssertEqual(e[1].duration, 2285); XCTAssertEqual(e[1].about, "We tried it for a month. What worked & what fell away.")
        XCTAssertEqual(e[1].date, Date(timeIntervalSince1970: 1_797_915_600))                    // 22 Dec 2026 06:00 +0100
        XCTAssertEqual(e[2].key, "http://media.example.com/morning-desk/46.mp3"); XCTAssertEqual(e[2].duration, 3723)   // no guid: the audio address
        XCTAssertNotNil(e[2].date)
        XCTAssertNil(Feed.parse(Data("<html><body>Not a feed</body></html>".utf8)))
        XCTAssertEqual(Feed.normal("HTTP://Feeds.Example.com/Morning-Desk/"), Feed.normal("https://feeds.example.com/Morning-Desk"))
        XCTAssertEqual(Feed.addresses("http://feeds.example.com/a"), ["https://feeds.example.com/a", "http://feeds.example.com/a"])
        XCTAssertEqual(Feed.addresses("feed://feeds.example.com/a"), ["https://feeds.example.com/a"])
        let show = Show(title: "x", feed: "https://feeds.example.com/morning-desk")
        XCTAssertEqual(feed.episodes(for: show)[0].id, show.id + "/morning-48")
    }

    func testBringIn() throws {
        let json = """
        [ { "title": "The Morning Desk", "feed": "https://feeds.example.com/morning-desk" },
          { "title": "Again", "feed": "http://FEEDS.example.com/morning-desk/" },
          { "title": "No feed" }, "nonsense",
          { "title": "Slow Miles Club", "feed": "https://feeds.example.com/slow-miles" } ]
        """
        let list = try XCTUnwrap(BringIn.read(Data(json.utf8)))
        XCTAssertEqual(list.map(\.title), ["The Morning Desk", "Slow Miles Club"])
        XCTAssertNil(BringIn.read(Data("not json".utf8)))
        XCTAssertEqual(BringIn.read(Data(#"{"shows":[{"title":"A","feed":"https://feeds.example.com/a"}]}"#.utf8))?.count, 1)
        var lib = Library()
        XCTAssertEqual(lib.bringIn(list, now: at(0)), 2)
        XCTAssertEqual(lib.bringIn(list, now: at(5)), 0)                    // each show once
        XCTAssertEqual(lib.liveShows.map(\.title), ["Slow Miles Club", "The Morning Desk"])
        // The same file read on a second device makes the same shows, not second ones.
        var other = Library(); other.bringIn(list, now: at(9))
        XCTAssertEqual(Library.merged(lib, other).shows.items.count, 2)
    }

    func testFileKeepsWhatItDoesNotKnow() throws {
        let lib = Sample.library()
        let bytes = try JSONEncoder.app.encode(lib)
        XCTAssertEqual(try JSONDecoder.app.decode(Library.self, from: bytes), lib)
        XCTAssertTrue(DataGuard.bytesHold(bytes, lib))
        // A newer version's file: an unknown part, an unknown field, and a note in a state this version does not know.
        let newer = """
        {"format":9,"least":1,"later":{"a":1},"shows":[{"id":"show_1","title":"T","feed":"https://feeds.example.com/t","changedAt":"2026-12-30T10:00:00.000Z","colour":"blue"}],
         "notes":[{"id":"note_z","state":"translated","changedAt":"2026-12-30T10:00:00.000Z"},{"id":"note_y","words":"ok","changedAt":"2026-12-30T10:00:00.000Z"}]}
        """
        let read = try JSONDecoder.app.decode(Library.self, from: Data(newer.utf8))
        XCTAssertFalse(read.isFromNewerVersion)
        XCTAssertEqual(read.notes.items.map(\.id), ["note_y"]); XCTAssertEqual(read.notes.unreadable.count, 1)
        let again = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder.app.encode(read))
        XCTAssertEqual(again["later"]?["a"], .number(1))
        XCTAssertEqual(again["format"], .number(9))
        guard case .array(let shows)? = again["shows"], case .array(let notes)? = again["notes"] else { return XCTFail() }
        XCTAssertEqual(shows[0]["colour"]?.text, "blue")
        XCTAssertTrue(notes.contains { $0["state"]?.text == "translated" })
        XCTAssertTrue(Library().holdsNothing); XCTAssertFalse(lib.holdsNothing)
    }

    func testRestoreHoldsOnEveryDevice() {
        var copy = Library(); copy.notes.put(note("kept", pressed: 0)); copy.notes.put(note("gone-later", pressed: 0))
        var current = copy
        current.removeNote("gone-later", now: at(10))
        current.notes.put(note("new-since", pressed: 20))
        let r = DataGuard.restored(copy: copy, current: current, now: at(100))
        XCTAssertEqual(r.broughtBack, 2); XCTAssertEqual(r.removed, 1)
        XCTAssertEqual(Set(r.data.liveNotes.map(\.id)), ["kept", "gone-later"])
        // Another device that still has the old state cannot undo the restore.
        XCTAssertEqual(Set(Library.merged(current, r.data).liveNotes.map(\.id)), ["kept", "gone-later"])
    }

    func testSampleIsWhole() {
        let lib = Sample.library()
        XCTAssertEqual(lib.liveShows.count, 5); XCTAssertEqual(lib.liveNotes.count, 7); XCTAssertEqual(lib.liveNotes.filter(\.isNew).count, 2); XCTAssertEqual(lib.queued.count, 3)
        XCTAssertTrue(lib.liveNotes.contains { $0.language == "sv" && $0.statusLine?.contains("Sound kept") == true })
        XCTAssertTrue(lib.liveNotes.contains { $0.language == "de" })
        XCTAssertEqual(lib.noteTimes(inEpisode: lib.inProgress[0].id), [1391, 2075])
        for s in Sample.shows { XCTAssertFalse(Sample.feedEpisodes(for: s).isEmpty) }
        XCTAssertEqual(AppSettings.speed(3), 3); XCTAssertEqual(AppSettings.speed(1.26), 1.3)
    }

    func testGuideIsShort() {
        XCTAssertEqual(Guide.appVersion, ChangeLog.newest.version)
        for p in Guide.parts {
            XCTAssertTrue((2...5).contains(p.lines.count), p.id)
            XCTAssertEqual(p.marks.map(\.n), p.lines.compactMap(\.n), p.id)
            for l in p.lines { XCTAssertTrue(l.text.count <= 90 && l.text.filter({ $0 == "." }).count <= 1, l.text) }
        }
        XCTAssertFalse(Guide.signs.isEmpty)
    }
}
