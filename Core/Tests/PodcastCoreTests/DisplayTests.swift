import XCTest
@testable import PodcastCore

// One small data test per display rule. Invented shows and notes only.
final class DisplayTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    /// 12 Dec 2026, 06:00 UTC.
    private let dec12 = Date(timeIntervalSince1970: 1_797_055_200)
    private var now: Date { dec12.addingTimeInterval(18 * 86_400) }

    func testBriefDay() {
        XCTAssertEqual(DayText.brief(dec12, now: now, calendar: utc), "12 Dec")
        XCTAssertEqual(DayText.brief(dec12, now: now.addingTimeInterval(30 * 86_400), calendar: utc), "12 Dec 2026")
    }

    func testListenLines() {
        XCTAssertEqual(ListenText.remaining(position: 1421, duration: 3466), "−34:05")
        XCTAssertEqual(ListenText.remaining(position: 10, duration: 0), "")
        XCTAssertEqual(ListenText.kept(0), ""); XCTAssertEqual(ListenText.kept(1), "1 note kept"); XCTAssertEqual(ListenText.kept(2), "2 notes kept")
        XCTAssertEqual(ListenText.keepButton(secondsBefore: 30), "Keep the last half minute")
        XCTAssertEqual(ListenText.keepButton(secondsBefore: 60), "Keep the last minute")
        XCTAssertEqual(ListenText.keepButton(secondsBefore: 45), "Keep the last 45 seconds")
        XCTAssertEqual(ListenText.speed(1), "1"); XCTAssertEqual(ListenText.speed(1.2), "1.2"); XCTAssertEqual(ListenText.speed(2.5), "2.5")
        XCTAssertEqual(ListenText.sleep(endsAt: nil, now: now), "Sleep off")
        XCTAssertEqual(ListenText.sleep(endsAt: now.addingTimeInterval(-5), now: now), "Sleep off")
        XCTAssertEqual(ListenText.sleep(endsAt: now.addingTimeInterval(1790), now: now), "Sleep 30 min")
    }

    func testNoteLines() {
        var n = Note(id: "note_a", showID: "show_x", showTitle: "The Morning Desk", episodeKey: "e1", episodeTitle: "Why small routines stick", from: 1361, to: 1406, state: .makingWords)
        XCTAssertNil(n.firstLine); XCTAssertEqual(n.span, "22:41 to 23:26")
        n.ownWords = "Try it on Monday. Then see."
        XCTAssertEqual(n.firstLine, "Try it on Monday.")
        n.summary = "Small is what lasts."
        XCTAssertEqual(n.firstLine, "Small is what lasts.")
        XCTAssertEqual(SearchCount.text(found: 3, total: 41), "3 of 41 notes"); XCTAssertEqual(SearchCount.text(found: 0, total: 1), "0 of 1 note")
    }

    func testShowAndEpisodeLines() {
        let show = Sample.morning, list = Sample.feedEpisodes(for: show), lib = Sample.library()
        // One is being listened to, one is played, two are untouched.
        XCTAssertEqual(ShowLine.newCount(list, addedAt: show.addedAt) { lib.episode($0) }, 2)
        // Nothing that came out before the show was added counts as new.
        XCTAssertEqual(ShowLine.newCount(list, addedAt: Sample.now) { _ in nil }, 0)
        XCTAssertEqual(ShowLine.text(new: 3, last: dec12, now: now, calendar: utc), "3 new · last 12 Dec")
        XCTAssertEqual(ShowLine.text(new: 0, last: dec12, now: now, calendar: utc), "last 12 Dec")
        XCTAssertEqual(ShowLine.text(new: 0, last: nil), "No episodes yet")
        XCTAssertEqual(EpisodeLine.text(date: dec12, duration: 58 * 60, now: now, calendar: utc), "12 Dec · 58 min")
        XCTAssertEqual(EpisodeLine.text(date: dec12, duration: 58 * 60, position: 35 * 60, now: now, calendar: utc), "12 Dec · 58 min · 23 min left")
        XCTAssertEqual(EpisodeLine.text(date: nil, duration: 0), "")
    }

    func testSizes() {
        XCTAssertEqual(SizeText.text(0), "Nothing"); XCTAssertEqual(SizeText.text(900_000), "Under 1 MB")
        XCTAssertEqual(SizeText.text(412_000_000), "412 MB"); XCTAssertEqual(SizeText.text(1_420_000_000), "1.4 GB")
    }
}
