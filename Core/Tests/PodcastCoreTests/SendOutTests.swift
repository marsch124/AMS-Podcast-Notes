import XCTest
@testable import PodcastCore

final class SendOutTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func note(_ id: String, _ from: Double, _ words: String, show: String = "show_a", title: String = "The Long Run", episode: String = "Easy days") -> Note {
        var n = Note(id: id, showID: show, showTitle: title, episodeKey: episode, episodeTitle: episode, episodeDate: Date(timeIntervalSince1970: 1_780_000_000), from: from, to: from + 45, pressedAt: Date(timeIntervalSince1970: 1_780_100_000 + from), state: .ready, words: words, clipFile: id + ".m4a")
        n.summary = words; return n
    }

    func testTaskCarriesDayAndLink() {
        let day = utc.date(from: DateComponents(year: 2027, month: 2, day: 3))!
        XCTAssertEqual(Paragon.taskText(" Buy\nshoes ", day: day, link: "amspodcastnotes://note/n1", calendar: utc), "Buy shoes [Note](amspodcastnotes://note/n1) >2027-02-03")
        XCTAssertEqual(Paragon.taskText("  ", day: day, link: "x", calendar: utc), "")
    }
    func testDigestIsOneLineInTheOrderOfTheEpisode() {
        let t = Paragon.digest([note("b", 90, "Second"), note("a", 20, "First\nline")], calendar: utc)
        XCTAssertFalse(t.contains("\n"))
        XCTAssertLessThan(t.range(of: "First line")!.lowerBound, t.range(of: "Second")!.lowerBound)
        XCTAssertTrue(t.contains("[1:30](amspodcastnotes://note/b)"))
    }
    func testByItselfOnceAndOnlyAfterTheSwitch() throws {
        var old = note("old", 0, "Old"); old.pressedAt = Date(timeIntervalSince1970: 100)
        var waits = note("waits", 5, ""); waits.state = .makingWords
        var lib = Library(notes: [old, waits, note("new", 10, "New")])
        XCTAssertEqual(Paragon.due(lib), [])
        lib.settings.sendAllSince = Date(timeIntervalSince1970: 1_780_000_000)
        XCTAssertEqual(Paragon.due(lib).map(\.id), ["new"])
        var sent = lib.note("new")!; sent.setSent(); let before = lib
        lib.notes.put(sent)
        XCTAssertEqual(Paragon.due(Library.merged(before, lib)), [])
        // The line is one that PARAGON reads: one JSON object, the target as it writes it itself.
        let bytes = try ParagonLine(sent, calendar: utc).bytes()
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertEqual(o["target"] as? [String: [String: String]], ["inbox": [:]])
        XCTAssertEqual(o["asTask"] as? Bool, false); XCTAssertEqual(o["key"] as? String, "podcast-new")
        XCTAssertEqual(bytes.filter { $0 == 0x0A }.count, 1)
    }
    func testBookWishes() throws {
        XCTAssertEqual(BookTip.titles(note("n", 0, "She wrote the book Quiet Miles, and the book Quiet Miles is good.")), ["Quiet Miles"])
        let one = try XCTUnwrap(BookTip.adding(title: "Quiet Miles", author: "", to: nil))
        let two = try XCTUnwrap(BookTip.adding(title: "Slow Bread", author: "Ada Lind", to: one))
        XCTAssertEqual(try JSONDecoder().decode([BookTip.Wish].self, from: two).map(\.title), ["Quiet Miles", "Slow Bread"])
        XCTAssertNil(BookTip.adding(title: "X", author: "", to: Data("damaged".utf8)))
    }
    func testShowFileKeepsHisLinesAndStrangersFiles() throws {
        var tricky = note("n", 20, "Run slowly."); tricky.ownWords = "## My own lines\nmine"
        let first = try XCTUnwrap(ShowFile.text(showID: "show_a", title: "The Long Run", notes: [tricky], old: nil, calendar: utc))
        XCTAssertNil(ShowFile.text(showID: "show_a", title: "The Long Run", notes: [tricky], old: first, calendar: utc))
        let his = first + "Read this again in May.\n"
        let second = try XCTUnwrap(ShowFile.text(showID: "show_a", title: "The Long Run", notes: [tricky, note("m", 90, "Rest more.")], old: his, calendar: utc))
        XCTAssertTrue(second.hasSuffix("## My own lines\nRead this again in May.\n")); XCTAssertTrue(second.contains("Rest more."))
        XCTAssertNil(ShowFile.text(showID: "show_a", title: "The Long Run", notes: [], old: "# My diary", calendar: utc))
        XCTAssertNil(ShowFile.text(showID: "show_b", title: "The Long Run", notes: [], old: first, calendar: utc))
    }
    func testPlainFolder() {
        let lib = Library(shows: [Show(title: "The Long Run", feed: "https://example.com/a")], notes: [note("a", 1, "One"), note("b", 2, "Two", show: "show_b", title: "the long run"), note("c", 3, "Three", episode: "Easy/days?")])
        let c = PlainFolder.content(lib, calendar: utc)
        XCTAssertEqual(c.files.count, 4); XCTAssertEqual(c.sounds.count, 3)
        XCTAssertEqual(Set(c.files.map { $0.path.lowercased() }).count, 4)
        XCTAssertTrue(c.files.contains { $0.path.hasSuffix("Easy days.md") })
        XCTAssertTrue(c.files.allSatisfy { $0.path.split(separator: "/").count <= 2 })
    }
    func testFileNames() {
        XCTAssertEqual(FileName.safe("../a:b/c."), "a b c"); XCTAssertEqual(FileName.safe(" ?? "), "No name")
        XCTAssertEqual(PictureWords.quote(note("n", 0, String(repeating: "word ", count: 200)), limit: 22), "word word word word …")
    }

    func testHisOwnPartsOfAnObsidianFileStay() {
        let notes = Sample.library().liveNotes.filter { $0.showID == Sample.morning.id }, id = Sample.morning.id
        let first = ShowFile.text(showID: id, title: "The Morning Desk", notes: notes, old: nil)!
        // Tags on top, and the heading written another way: both stay, with what is under it.
        let his = first.replacingOccurrences(of: "---\nmade-by", with: "---\ntags:\n  - a\n  - b\n  - c\n  - d\n  - e\n  - f\n  - g\n  - h\nmade-by").replacingOccurrences(of: ShowFile.own, with: "### My Own Lines") + "Ask about the kiln\n"
        XCTAssertTrue(ShowFile.belongs(his, to: id))
        let next = ShowFile.text(showID: id, title: "The Morning Desk", notes: [notes[0]], old: his)!
        XCTAssertTrue(next.contains("  - h\n")); XCTAssertTrue(next.hasSuffix("### My Own Lines\nAsk about the kiln\n"))
        XCTAssertNil(ShowFile.text(showID: id, title: "The Morning Desk", notes: [notes[0]], old: next))
        // Without the heading the file is not touched.
        XCTAssertNil(ShowFile.text(showID: id, title: "The Morning Desk", notes: [notes[0]], old: his.replacingOccurrences(of: "### My Own Lines", with: "Mine")))
    }
}
