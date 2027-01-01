import XCTest
@testable import PodcastCore

final class NoteListTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .iso8601); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private let now = Sample.now
    private func note(_ id: String, daysAgo: Double = 0, show: String = "s1", from: Double = 10) -> Note {
        let at = now.addingTimeInterval(-daysAgo * 86_400)
        return Note(id: id, showID: show, showTitle: "Show " + show, episodeKey: "e", episodeTitle: "Ep", from: from, to: from + 45, pressedAt: at, state: .ready, words: "Plan the restart.", now: at)
    }

    func testLookedAtAndArchiveMerge() throws {
        let a = note("a")
        XCTAssertTrue(a.isNew)
        var seen = a; seen.look(now: now.addingTimeInterval(5))
        var filed = a; filed.setArchived(true, now: now.addingTimeInterval(9))
        for m in [mergeRecord(seen, filed), mergeRecord(filed, seen)] { XCTAssertFalse(m.isNew); XCTAssertTrue(m.archived) }
        var back = filed; back.setArchived(false, now: now.addingTimeInterval(20))
        XCTAssertFalse(mergeRecord(filed, back).archived)
        // A note from before 0.5 has been looked at.
        let old = #"{"id":"note_o","words":"ok","changedAt":"2026-12-30T10:00:00.000Z"}"#
        XCTAssertFalse(try JSONDecoder.app.decode(Note.self, from: Data(old.utf8)).isNew)
        XCTAssertEqual(try JSONDecoder.app.decode(Note.self, from: JSONEncoder.app.encode(filed)), filed)
    }

    func testPlacesAndCounts() {
        var lib = Library(notes: [note("a"), note("b", show: "s2"), note("c", show: "s2"), note("d", show: "s2")])
        lib.archive(["c"], true, now: now); lib.removeNotes(["d", "a"], now: now)
        XCTAssertEqual(lib.notes(in: .all, now: now).map(\.id), ["b"])
        XCTAssertEqual(lib.notes(in: .archive, now: now).map(\.id), ["c"])
        XCTAssertEqual(lib.notes(in: .show("s2"), now: now).map(\.id), ["b", "c"])
        XCTAssertEqual(lib.notes(in: .bin, now: now).map(\.id), ["d", "a"])
        XCTAssertEqual(lib.notesByShow.map(\.count), [2])
        // One Undo brings both back.
        let at = lib.notes["a"]?.removedAt
        XCTAssertEqual(at, lib.notes["d"]?.removedAt)
        lib.putBack(removedAt: at ?? now, now: now.addingTimeInterval(3))
        XCTAssertEqual(lib.liveNotes.count, 4)
    }

    func testBin() {
        var lib = Library(notes: [note("a", daysAgo: 60), note("b", daysAgo: 60), note("c", daysAgo: 60)])
        lib.removeNotes(["a"], now: now.addingTimeInterval(-29.5 * 86_400)); lib.removeNotes(["b"], now: now.addingTimeInterval(-31 * 86_400)); lib.removeNotes(["c"], now: now.addingTimeInterval(-38 * 86_400))
        XCTAssertEqual(lib.notes(in: .bin, now: now).map(\.id), ["a"])
        XCTAssertEqual(Bin.line(lib.notes["a"]!, now: now), "Gone in 1 day")
        XCTAssertEqual(lib.soundsToClear(now: now), ["c"])
        lib.putBackNotes(["c"], now: now)
        XCTAssertEqual(lib.soundsToClear(now: now), [])
    }

    func testPeriodAndDays() {
        // 30 Dec 2026 is a Wednesday.
        XCTAssertTrue(NotePeriod.week.holds(now.addingTimeInterval(-2 * 86_400), now: now, calendar: utc))
        XCTAssertFalse(NotePeriod.week.holds(now.addingTimeInterval(-3 * 86_400), now: now, calendar: utc))
        XCTAssertFalse(NotePeriod.month.holds(now.addingTimeInterval(-31 * 86_400), now: now, calendar: utc))
        XCTAssertTrue(NotePeriod.year.holds(now.addingTimeInterval(-200 * 86_400), now: now, calendar: utc))
        let days = NoteGroups.byDay([note("a"), note("b", daysAgo: 0.1), note("c", daysAgo: 1), note("d", daysAgo: 20)], now: now, calendar: utc)
        XCTAssertEqual(days.map(\.title), ["Today", "Yesterday", "10 Dec"]); XCTAssertEqual(days[0].notes.map(\.id), ["a", "b"])
        XCTAssertTrue(NoteFilter(period: .week, topic: .mind, onlyNew: true).line == "This week · Mind and habits · Not looked at")
    }

    func testTopics() {
        let notes = Dictionary(uniqueKeysWithValues: Sample.library().liveNotes.map { ($0.id, Topics.of($0)) })
        XCTAssertEqual(notes["note_sample1"]?.first, .mind)
        XCTAssertEqual(notes["note_sample2"]?.first, .mind)
        XCTAssertEqual(notes["note_sample5"]?.first, .work)
        XCTAssertEqual(Topics.find(strong: [], weak: ["He said hello and left."]), [])
        XCTAssertEqual(Topics.find(strong: [], weak: ["Träning och löpning varje dag ger styrka."]).first, .training)
        XCTAssertEqual(Topics.find(strong: [], weak: ["Guter Schlaf ist gesund, sagt der Arzt."]).first, .health)
        XCTAssertEqual(Topics.find(strong: ["A new Mac"], weak: ["the app and the keyboard"]).first, .tech)
        // "training" is not "rain", "article" is not "art".
        XCTAssertEqual(Topics.find(strong: ["The article"], weak: []), [])
    }

    func testSearchCommentsAndManyNotes() {
        var a = note("a", from: 60); a.comment = "For January"
        var b = note("b", from: 20); b.ownWords = "Try it"
        XCTAssertEqual(NoteSearch.filter([a, b], "plan", in: .comments).count, 0)
        XCTAssertEqual(NoteSearch.filter([a, b], "january", in: .comments).map(\.id), ["a"])
        XCTAssertEqual(NoteSearch.filter([a, b], "try", in: .comments).map(\.id), ["b"])
        XCTAssertEqual(ShareText.many([a, b], calendar: utc), "Show s1 — Ep\n\nAt 0:20\n“Plan the restart.”\nMy words: Try it\n\nAt 1:00\n“Plan the restart.”\nSaid right after: For January")
        XCTAssertEqual(ShareText.many([a]), ShareText.text(a))
    }
}
