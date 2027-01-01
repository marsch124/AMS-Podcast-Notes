import XCTest
@testable import PodcastCore

final class ShelfTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    /// 1 Jan 2027 is a Friday.
    private func day(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_798_761_600 + Double(n) * 86_400 + 6 * 3600) }
    private func show(_ t: String, group: String = "") -> Show { var s = Show(title: t, feed: "https://example.com/" + t, now: day(-400)); s.group = group; return s }
    private func episode(_ s: Show, _ n: Int, _ title: String = "An episode") -> FeedEpisode { Sample.feedEpisodes(for: Sample.morning)[0].with(show: s.id, key: "e\(n)", title: title, date: day(n)) }

    func testShelves() {
        let a = show("A", group: "News"), b = show("B"), c = show("C", group: "news "), d = show("D", group: "Evening")
        XCTAssertEqual(ShowGroups.shelves([a, b, c, d], order: .group, notes: [:]).map { $0.title + ":" + $0.shows.map(\.title).joined() }, ["Evening:D", "News:AC", "No group:B"])
        XCTAssertEqual(ShowGroups.shelves([a, b, c, d], order: .notes, notes: [c.id: 4, b.id: 1])[0].shows.map(\.title), ["C", "B", "A", "D"])
        XCTAssertEqual(ShowGroups.names([show("X", group: "news"), show("Y", group: "Kitchen")]), ["Evening", "Kitchen", "News", "Training"])
    }
    func testOlderOnesPlayed() {
        let s = show("A"); var lib = Library(shows: [s])
        let old = episode(s, -30), mid = episode(s, -20), new = episode(s, -1)
        _ = lib.remember(old); lib.markPlayed(upTo: mid)
        XCTAssertEqual([old, mid, new].map(lib.isPlayed), [true, true, false])
        XCTAssertEqual(ShowLine.newCount([new, mid], addedAt: day(-100), playedUpTo: lib.show(s.id)?.playedUpTo) { lib.episode($0) }, 1)
        // One of them taken up again is not played any more.
        _ = lib.remember(mid); XCTAssertFalse(lib.isPlayed(mid))
    }
    func testQuiet() {
        let s = show("A")
        XCTAssertNil(Quiet.line(s, lastUse: day(-60), now: day(0), calendar: cal))
        XCTAssertEqual(Quiet.line(s, lastUse: day(-130), now: day(0), calendar: cal), "Not played for 4 months")
        XCTAssertEqual(Quiet.line(s, lastUse: nil, now: day(0), calendar: cal), "Never played, added 13 months ago")
    }
    func testRhythm() {
        let fridays = (0..<8).map { day(-7 * $0) }
        XCTAssertEqual(Rhythm.of(fridays, calendar: cal), .days([6])); XCTAssertEqual(Rhythm.of(fridays, calendar: cal)?.text(), "Fridays")
        let workdays = (0..<20).map { day(-$0) }.filter { !cal.isDateInWeekend($0) }
        XCTAssertEqual(Rhythm.of(workdays, calendar: cal)?.text(), "Monday to Friday")
        XCTAssertEqual(Rhythm.of((0..<5).map { day(-14 * $0) }, calendar: cal), .every(14))
        XCTAssertNil(Rhythm.of([day(0), day(-7)], calendar: cal))
        // Today's has come already: the next Friday is a week on, outside the seven days.
        XCTAssertEqual(Rhythm.days([6]).next(after: day(0), now: day(0), calendar: cal), [])
        let a = show("A"), b = show("B")
        let up = Upcoming.days([a, b], dates: { $0.id == a.id ? fridays.map { $0.addingTimeInterval(-7 * 86_400) } : (10..<20).map { self.day(-7 * $0) } }, now: day(0), calendar: cal)
        XCTAssertEqual(up.map { Upcoming.title($0.day, now: day(0), calendar: cal) }, ["Today"]); XCTAssertEqual(up[0].shows, [a])
    }
    func testToldOnce() {
        let s = show("A"), old = [episode(s, -2), episode(s, -40)]
        var told = Told(began: day(0), list: old)
        XCTAssertEqual(told.take(old, now: day(0)).count, 0)
        // One comes late with yesterday's midnight as its date, one is new today; each is told once, also when its date moves.
        let late = [episode(s, 1), episode(s, 0)] + old
        XCTAssertEqual(told.take(late, now: day(1).addingTimeInterval(60)).map(\.key), ["e1", "e0"])
        var moved = late; moved[0].date = day(2)
        XCTAssertEqual(told.take(moved, now: day(2).addingTimeInterval(60)), [])
    }
    func testGroupAndBellOutliveANewerFeedRead() {
        var mine = show("A"); mine.group = "News"; mine.tells = true; mine.chosenAt = day(1); mine.playedUpTo = day(0); mine.playedSetAt = day(1); mine.touch(day(1))
        var feed = show("A"); feed.author = "New author"; feed.touch(day(2))
        let both = Library.merged(Library(shows: [mine]), Library(shows: [feed])).liveShows[0]
        XCTAssertEqual(both.author, "New author"); XCTAssertEqual(both.group, "News"); XCTAssertTrue(both.tells); XCTAssertEqual(both.playedUpTo, day(0))
        // A safety copy from before brought back: its state wins over the shared file, also where it says nothing.
        var back = show("A"); back.stampAll(day(3))
        let after = Library.merged(Library(shows: [both]), Library(shows: [back])).liveShows[0]
        XCTAssertNil(after.playedUpTo); XCTAssertEqual(after.group, ""); XCTAssertFalse(after.tells)
    }
    func testSearchEpisodesAndSuggestions() {
        let s = show("A"), e = episode(s, 0, "Die Kunst der Pause")
        let w = EpisodeSearch.words("kunst PAUSE")
        XCTAssertEqual(EpisodeSearch.rank(e, show: "A", text: "", words: w), 2)
        XCTAssertEqual(EpisodeSearch.rank(e, show: "A", text: "with Märta", words: EpisodeSearch.words("pause marta")), 1)
        XCTAssertEqual(EpisodeSearch.rank(e, show: "A", text: "", words: EpisodeSearch.words("violin")), 0)
        let asks = Suggest.asks([([.food], "sv-SE"), ([.food, .work], "sv"), ([.food], "en"), ([.work], "xx")])
        XCTAssertEqual(asks.map(\.word), ["matlagning", "hantverk"])
    }
}
private extension FeedEpisode {
    func with(show: String, key: String, title: String, date: Date) -> FeedEpisode { var e = self; e.showID = show; e.key = key; e.title = title; e.date = date; e.about = ""; return e }
}
