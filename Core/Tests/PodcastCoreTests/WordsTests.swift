import XCTest
@testable import PodcastCore

/// Invented words only.
final class WordsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    /// Words said one after another, 0.4 s each, with a pause of `gap` after each word that ends with "|".
    private func said(_ text: String, from: Double = 0, gap: Double = 1) -> [TimedWord] {
        var t = from
        return text.split(separator: " ").map { w in
            let bar = w.hasSuffix("|"), word = String(bar ? w.dropLast() : w)
            defer { t += 0.4 + (bar ? gap : 0) }
            return TimedWord(word, t, t + 0.4)
        }
    }
    private func text(_ w: some Collection<TimedWord>) -> String { w.map(\.text).joined(separator: " ") }

    func testPiecesBecomeWords() {
        let w = TimedWord.words(from: [("Hal", 0, 0.2), ("den said", 0.2, 1.0), (" so.", 1.0, 1.4), (" ", nil, nil), ("Then", nil, nil), (" he left", 2, 3)])
        XCTAssertEqual(w.map(\.text), ["Halden", "said", "so.", "Then", "he", "left"])
        XCTAssertEqual(w[0].start, 0); XCTAssertEqual(w[4].start, 2); XCTAssertEqual(w[5].end, 3, accuracy: 0.001)
        XCTAssertTrue(zip(w, w.dropFirst()).allSatisfy { $0.start <= $1.start })
        XCTAssertTrue(TimedWord.words(from: []).isEmpty)
    }

    func testTimesAreKeptWithTheWords() {
        let w = said("One two three.| Four")
        let back = TimedWord.unpack(TimedWord.pack(w), for: "One two\n\nthree. Four", end: 5)
        XCTAssertEqual(back?.map(\.text), ["One", "two", "three.", "Four"]); XCTAssertEqual(back?[3].start, 2.2); XCTAssertEqual(back?[3].end, 5)
        XCTAssertNil(TimedWord.unpack(TimedWord.pack(w), for: "One two", end: 5))       // the times of other words
        XCTAssertNil(TimedWord.unpack("", for: "", end: 5)); XCTAssertNil(TimedWord.unpack("1 x", for: "a b", end: 5))
        XCTAssertNil(TimedWord.index(at: 0, in: said("a", from: 1))); XCTAssertEqual(TimedWord.index(at: 0.9, in: w), 2); XCTAssertEqual(TimedWord.index(at: 99, in: w), 3)
    }

    func testSentenceEnds() {
        for yes in ["done.", "really?", "stop!”", "2026.", "ja…"] { XCTAssertTrue(Sentences.ends(yes), yes) }
        for no in ["Dr.", "e.g.", "3.", "A.", "word", "well,", "bzw.", ""] { XCTAssertFalse(Sentences.ends(no), no) }
    }

    func testTheNoteStartsAndEndsWithASentence() {
        // Seconds: sentence two is 2.0 … 4.4, three 4.8 … 6.8 (0.4 a word).
        let w = said("the end of one. Now the second one starts here. And this is the third. Tail that never")
        XCTAssertEqual(Sentences.range(w, from: 3, to: 5).map { text(w[$0]) }, "Now the second one starts here. And this is the third.")
        // No sentence begins before it in this piece: from the nearest whole word. None ends after it: to a whole word.
        XCTAssertEqual(Sentences.range(w, from: 0.9, to: 7.1).map { text(w[$0]) }, "of one. Now the second one starts here. And this is the third. Tail that")
        // The piece begins with the episode: its first word begins a sentence.
        XCTAssertEqual(Sentences.range(w, from: 0.9, to: 1, atStart: true), 0...3)
        // No full stops at all: pauses.
        let p = said("one two| three four five| six seven")
        XCTAssertEqual(Sentences.range(p, from: 2.4, to: 2.6).map { text(p[$0]) }, "three four five")
        XCTAssertNil(Sentences.range([], from: 0, to: 1))
        // He pressed in silence, after the last word: still something, never a crash.
        XCTAssertEqual(Sentences.range(said("a b"), from: 50, to: 60), 1...1)
    }

    func testParagraphs() {
        let one = "It was a small room. " , w = said("One was here. Two went off.| Three stayed. Four came in. Five sat down. Six left again. The end.")
        XCTAssertEqual(Sentences.paragraphs(w), "One was here. Two went off.\n\nThree stayed. Four came in. Five sat down. Six left again. The end.")     // the last two words are no paragraph
        let long = said(String(repeating: one, count: 9))
        XCTAssertEqual(Sentences.paragraphs(long).components(separatedBy: "\n\n").count, 2 + 0)
        XCTAssertEqual(Sentences.paragraphs([]), "")
        // Apple's engine hides the silence in the next word ("She" lasts 1.3 seconds).
        var slow = said("One was here. Two went off. She stayed on. Four came in. Five sat down.")
        slow[6].end += 0.9; for i in 7..<slow.count { slow[i].start += 0.9; slow[i].end += 0.9 }
        XCTAssertTrue(Sentences.paragraphs(slow).contains("off.\n\nShe"))
    }

    func testANoteFromItsSound() {
        var n = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 103, to: 105, now: t0)
        n.clipFrom = 100; n.clipTo = 109; n.setWords(state: .makingWords, clipFile: "x.m4a", now: t0)
        n.setFixedWords("old correction", now: t0)
        XCTAssertTrue(n.setHeard(said("the end of one. Now the second one starts here. And this is the third. Tail that never"), language: "en", now: t0.addingTimeInterval(1)))
        XCTAssertEqual(n.words, "Now the second one starts here. And this is the third.")
        XCTAssertEqual(n.from, 101.6, accuracy: 0.21); XCTAssertEqual(n.to, 106, accuracy: 0.31); XCTAssertEqual(n.fixedWords, "")
        XCTAssertEqual(n.timedWords?.count, 11); XCTAssertEqual(n.timedWords?.first?.start ?? 0, 1.6, accuracy: 0.01)
        XCTAssertEqual(n.clipPart?.from ?? 0, 1.6, accuracy: 0.21)
        // Made again from the same sound: the same note.
        let first = n
        XCTAssertTrue(n.setHeard(said("the end of one. Now the second one starts here. And this is the third. Tail that never"), language: "en", now: t0.addingTimeInterval(2)))
        XCTAssertEqual(n.words, first.words); XCTAssertEqual(n.from, first.from); XCTAssertEqual(n.to, first.to)
        // Pauses between the sentences: made again and again, it never grows.
        let calm = said("It was so.| Then she left the house.| He stayed there alone.| Nobody came back.| The end came soon.| All went home.", gap: 0.6)
        var g = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 103, to: 105, now: t0); g.clipFrom = 100; g.clipTo = 114
        g.setHeard(calm, language: "en"); let once = g
        for _ in 0..<5 { g.setHeard(calm, language: "en") }
        XCTAssertEqual(g.words, once.words); XCTAssertEqual(g.to, once.to); XCTAssertEqual(g.from, once.from)
        // An engine without times: all words stay, and the note is the whole file.
        var u = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 115, to: 160, now: t0); u.clipFrom = 100; u.clipTo = 175
        u.setHeard("One two three. Four five six. Seven eight nine.".split(separator: " ").map { TimedWord(String($0), 0, 0) }, language: "sv")
        XCTAssertEqual(u.words, "One two three. Four five six. Seven eight nine."); XCTAssertEqual(u.from, 100); XCTAssertEqual(u.to, 175); XCTAssertNil(u.timedWords)
        // An iPhone still on 0.2 took the words and dropped what belongs to them: it comes back.
        var stripped = first; stripped.clipFrom = nil; stripped.clipTo = nil; stripped.wordTimes = ""; stripped.from = 103; stripped.to = 105; stripped.setOwnWords("typed", now: t0.addingTimeInterval(50))
        for m in [mergeRecord(stripped, first), mergeRecord(first, stripped)] { XCTAssertEqual(m.ownWords, "typed"); XCTAssertEqual(m.clipFrom, 100); XCTAssertNotNil(m.timedWords); XCTAssertEqual(m.from, first.from) }
        // A very short last sentence stays, however often it is fitted.
        let yeah = said("It was so. Then one and two. Yeah. More came after that.")
        var y = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 101.5, to: 103.15, now: t0); y.clipFrom = 100; y.clipTo = 114
        for _ in 0..<3 { y.setHeard(yeah, language: "en"); XCTAssertEqual(y.words, "Then one and two. Yeah.") }
        var two = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 115, to: 160, now: t0); two.clipFrom = 100; two.clipTo = 175
        two.setHeard(["Yes.", "Buy", "milk."].map { TimedWord($0, 0, 0) }, language: "sv"); XCTAssertEqual(two.words, "Yes. Buy milk.")
        // Nothing heard: nothing changes.
        XCTAssertFalse(n.setHeard([], language: "en")); XCTAssertEqual(n.words, first.words)
        // A note from before 0.3 keeps all its words: its file holds no more than the note.
        var old = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 10, to: 20, now: t0)
        XCTAssertTrue(old.setHeard(said("half a sentence. And half"), language: "en")); XCTAssertEqual(old.words, "half a sentence. And half"); XCTAssertEqual(old.from, 10); XCTAssertNil(old.clipPart)
    }

    func testCorrectionsAndTitle() {
        var n = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 0, to: 9, state: .ready, words: "Then holden wrote the book.", now: t0)
        n.wordTimes = TimedWord.pack(said("Then holden wrote the book."))
        n.setFixedWords("Then Tove Halden wrote the book.", now: t0)
        XCTAssertEqual(n.shownWords, "Then Tove Halden wrote the book.")
        let t = n.timedWords ?? []
        XCTAssertEqual(t.count, 6); XCTAssertEqual(t[3].start, 0.8); XCTAssertTrue(t[1].start > 0 && t[1].start < t[2].start && t[2].start < 0.8)
        XCTAssertEqual(n.firstLine, "Then Tove Halden wrote the book."); XCTAssertTrue(NoteSearch.matches(n, "halden")); XCTAssertTrue(ShareText.text(n).contains("Tove Halden"))
        n.setTitle("  How it began ", now: t0); XCTAssertEqual(n.firstLine, "How it began"); XCTAssertTrue(ShareText.text(n).hasPrefix("How it began\n"))
        n.setFixedWords("Then holden wrote the book.", now: t0); XCTAssertEqual(n.fixedWords, "")        // as it was heard = no correction
        // Two devices change one part each: all stay. An older version of the app keeps what it does not know.
        var a = n, b = n
        a.setTitle("Mine", now: t0.addingTimeInterval(5)); b.setFixedWords("Then Halden wrote it.", now: t0.addingTimeInterval(9)); b.setOwnWords("own", now: t0.addingTimeInterval(9))
        for m in [mergeRecord(a, b), mergeRecord(b, a)] { XCTAssertEqual(m.title, "Mine"); XCTAssertEqual(m.fixedWords, "Then Halden wrote it."); XCTAssertEqual(m.ownWords, "own") }
        XCTAssertEqual(try JSONDecoder.app.decode(Note.self, from: JSONEncoder.app.encode(b)), b)
    }

    func testFurtherBack() {
        var n = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 40, to: 85, now: t0)
        XCTAssertTrue(n.goFurtherBack(30)); XCTAssertEqual(n.from, 10); XCTAssertTrue(n.goFurtherBack(30)); XCTAssertEqual(n.from, 0)
        XCTAssertFalse(n.goFurtherBack(30))                                     // the episode begins here
        var cut = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 400, to: 445, state: .makingWords, now: t0)
        XCTAssertFalse(cut.goFurtherBack(30)); cut.state = .waitingForSound
        var presses = 0; while cut.goFurtherBack(30) { presses += 1 }
        XCTAssertEqual(presses, 7)                                              // about four minutes and no longer
    }

    func testNamesHeTaught() {
        let fixes = [NameFix(heard: "holden", right: "Halden"), NameFix(heard: "to veh lind", right: "Tove Lind")]
        let w = NameFix.apply(fixes, to: said("So Holden, and to veh lind. Beholden to me."))
        XCTAssertEqual(text(w), "So Halden, and Tove Lind. Beholden to me."); XCTAssertEqual(w[1].start, 0.4); XCTAssertEqual(w[5].start, 2.4, accuracy: 0.001)
        XCTAssertEqual(NameFix.apply(fixes, to: "One  two\nHolden!"), "One  two\nHalden!")
        XCTAssertEqual(NameFix.apply([NameFix(heard: "", right: "Halden")], to: "a b"), "a b")
        // What a correction teaches: names only, not every mended word.
        let l = NameFix.learned(from: "Then holden wrote there book with to veh lind.", to: "Then Halden wrote their book with Tove Lind.")
        XCTAssertEqual(l.map(\.heard), ["holden", "to veh"]); XCTAssertEqual(l.map(\.right), ["Halden", "Tove"])
        XCTAssertTrue(NameFix.learned(from: "all the same", to: "all the same").isEmpty)
        XCTAssertTrue(NameFix.learned(from: "So it was. they went where he stood.", to: "So it was. She went. There he stood.").isEmpty)
        XCTAssertEqual(NameFix.learned(from: "Holden wrote it with bow.", to: "Halden wrote it with Bo.").map(\.right), ["Halden", "Bo"])
        var s = Note(showID: "s", showTitle: "T", episodeKey: "e", episodeTitle: "E", from: 0, to: 9, state: .ready, words: "Then holden wrote it.", summary: "What holden wrote.")
        s.setFixedWords("Then Halden wrote it."); XCTAssertEqual(s.firstLine, "What Halden wrote."); s.setFixedWords(""); XCTAssertEqual(s.firstLine, "What holden wrote.")
        // In the library: the same hearing taught again changes the one that is there; removing holds on both devices.
        var lib = Library(); lib.teach(NameFix(id: "a", heard: "holden", right: "Halden", now: t0)); lib.teach(NameFix(id: "b", heard: "Holden", right: "Haldén", now: t0))
        XCTAssertEqual(lib.liveNames.map(\.right), ["Haldén"]); XCTAssertFalse(lib.holdsNothing)
        let other = lib; lib.removeName("a")
        XCTAssertTrue(Library.merged(lib, other).liveNames.isEmpty); XCTAssertTrue(Library.merged(other, lib).liveNames.isEmpty)
        lib.putBack(removedAt: lib.names["a"]!.removedAt!); XCTAssertEqual(Library.merged(other, lib).liveNames.count, 1)
    }

    func testNamesStandOut() {
        let w = "Yesterday Tove Lind said will Lind's brother Will read the book The Quiet Kiln of Ore, or “Cold Harbour”?".split(separator: " ").map(String.init)
        XCTAssertEqual(Names.books(w), ["The Quiet Kiln of Ore", "Cold Harbour"])
        XCTAssertEqual(Names.byCapitals(w).first, "Tove Lind")
        XCTAssertEqual(Names.marks(w, names: ["Tove Lind", "Will", "Lind"]), [1, 2, 5, 7])
        XCTAssertTrue(Names.marks([], names: ["A"]).isEmpty); XCTAssertTrue(Names.books(["book"]).isEmpty); XCTAssertTrue(Names.byCapitals([]).isEmpty)
    }

    func testTheShowsOwnTranscript() {
        let vtt = "WEBVTT\n\nNOTE made by hand\n\n1\n00:00:01.000 --> 00:00:04.000\n<v Tove>Halden said &amp; wrote\n\n00:00:04.000 --> 00:00:05.000\nTOVE LIND: it down .\n"
        XCTAssertEqual(FeedTranscript.words(Data(vtt.utf8), kind: "text/vtt"), ["Halden", "said", "wrote", "it", "down."])
        XCTAssertEqual(FeedTranscript.words(Data("1\r\n00:00:01,000 --> 00:00:02,000\r\nHello there\r\n".utf8), kind: "application/x-subrip"), ["Hello", "there"])
        XCTAssertEqual(FeedTranscript.words(Data(#"{"version":"1.0.0","segments":[{"speaker":"T","startTime":1,"body":"Hello"},{"body":"there."}]}"#.utf8), kind: "application/json"), ["Hello", "there."])
        XCTAssertEqual(FeedTranscript.words(Data("<html><style>p{}</style><cite>Tove:</cite><time>0:01</time><p>Hello there</p></html>".utf8), kind: "text/html"), ["Hello", "there"])
        XCTAssertEqual(FeedTranscript.words(Data("1\n00:01 --> 00:02\nTove: The question is: who\n1984\n\n2\n00:02 --> 00:03\nTove: Remember: pay\n".utf8), kind: "text/vtt").joined(separator: " "), "The question is: who 1984 Remember: pay")
        XCTAssertTrue(FeedTranscript.words(Data("{".utf8), kind: "application/json").isEmpty)

        let script = (0..<400).map { "filler\($0)" } + "Tove Halden built the kiln in one winter, and nobody in the village believed it would ever hold its heat.".split(separator: " ").map(String.init) + (0..<400).map { "later\($0)" }
        let heard = said("to a holden built the kill in one winter and nobody in the village believed it would ever hold its heat", from: 3)
        let m = FeedTranscript.matching(heard, in: script)
        XCTAssertTrue(m.map { text($0) }?.contains("Halden built the kiln in one winter,") ?? false)
        XCTAssertEqual(m?.first { $0.text == "built" }?.start ?? 0, 4.2, accuracy: 0.001); XCTAssertEqual(m?.last?.text, "heat.")
        XCTAssertNil(FeedTranscript.matching(said("something else was said here that has no word in common with that other text at all today"), in: script))
        XCTAssertNil(FeedTranscript.matching([], in: script)); XCTAssertNil(FeedTranscript.matching(heard, in: []))
    }

    func testTheFeedNamesATranscript() {
        func feed(_ tags: String) -> FeedTranscript? {
            Feed.parse(Data("<rss><channel><title>T</title><item><title>A</title>\(tags)<enclosure url=\"https://m.example.com/a.mp3\" type=\"audio/mpeg\"/></item></channel></rss>".utf8))?.episodes.first?.transcript
        }
        XCTAssertNil(feed("")); XCTAssertNil(feed("<podcast:transcript url=\"https://m.example.com/a.pdf\" type=\"application/pdf\"/>")); XCTAssertNil(feed("<podcast:transcript url=\"file:///x\" type=\"text/vtt\"/>"))
        XCTAssertEqual(feed("<podcast:transcript url=\"https://m.example.com/a.html\" type=\"text/html\"/><podcast:transcript url=\"https://m.example.com/a.vtt\" type=\"text/vtt\"/><podcast:transcript url=\"https://m.example.com/a.json\" type=\"application/json\"/>")?.kind, "text/vtt")
    }

    /// Four minutes of quick speech against a three-hour transcript: done in moments.
    func testLongTranscriptIsQuick() {
        let many = (0..<30_000).map { "w\(($0 * 7919) % 5000)" }
        let heard = said(many[12_000..<12_800].joined(separator: " "))
        let start = Date()
        XCTAssertEqual(FeedTranscript.matching(heard, in: many)?.count, 800)
        XCTAssertLessThan(Date().timeIntervalSince(start), 8)
    }
}
