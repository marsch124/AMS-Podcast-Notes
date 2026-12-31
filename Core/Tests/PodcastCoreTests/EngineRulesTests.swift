import XCTest
@testable import PodcastCore

// One small data test per engine rule. Invented shows and episodes only.
final class EngineRulesTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testLoudnessOfSamples() {
        XCTAssertEqual(Loudness.level([]), -120)
        XCTAssertEqual(Loudness.level([0, 0, 0, 0]), -120)
        XCTAssertEqual(Loudness.level([1, -1, 1, -1]), 0, accuracy: 0.01)
        XCTAssertEqual(Loudness.level([0.1, -0.1, 0.1, -0.1]), -20, accuracy: 0.01)
    }

    /// Feeds the listener one level for a while; gives the verdict it ended on.
    private func feed(_ l: inout CommentListener, _ level: Double, for seconds: Double) -> CommentListener.Verdict {
        var v = CommentListener.Verdict.carryOn
        var t = 0.0
        while t < seconds - 0.0001 { v = l.hear(level: level, for: 0.1); t += 0.1; if v != .carryOn { break } }
        return v
    }

    func testCommentEndsAfterTwoSecondsOfQuiet() {
        var l = CommentListener()
        XCTAssertEqual(feed(&l, -55, for: 0.5), .carryOn)            // the room
        XCTAssertEqual(feed(&l, -25, for: 4), .carryOn)              // he speaks
        XCTAssertEqual(feed(&l, -55, for: 1.8), .carryOn)            // a pause to think
        XCTAssertEqual(feed(&l, -25, for: 1), .carryOn)              // and on
        XCTAssertEqual(feed(&l, -55, for: 2.5), .stop(heard: true))
        XCTAssertEqual(l.elapsed, 9.3, accuracy: 0.11)
    }

    func testCommentWithNothingSaidEndsAfterThreeSeconds() {
        var l = CommentListener()
        XCTAssertEqual(feed(&l, -58, for: 5), .stop(heard: false))
        XCTAssertEqual(l.elapsed, 3, accuracy: 0.11)
        // A steady noise (wind) is not a voice.
        var wind = CommentListener()
        XCTAssertEqual(feed(&wind, -30, for: 5), .stop(heard: false))
        // He speaks at once, loudly, with nothing quiet before: still a voice.
        var atOnce = CommentListener()
        XCTAssertEqual(feed(&atOnce, -15, for: 2.5), .carryOn)
        XCTAssertEqual(feed(&atOnce, -50, for: 2.5), .stop(heard: true))
    }

    func testCommentIsThirtySecondsAtMost() {
        var l = CommentListener()
        _ = feed(&l, -55, for: 0.3)
        XCTAssertEqual(feed(&l, -20, for: 40), .stop(heard: true))
        XCTAssertEqual(l.elapsed, 30, accuracy: 0.11)
    }

    func testTwoPressesAreOneNote() {
        XCTAssertTrue(Press.isNew(last: nil, now: t0))
        XCTAssertFalse(Press.isNew(last: t0, now: t0.addingTimeInterval(0.4)))
        XCTAssertFalse(Press.isNew(last: t0, now: t0.addingTimeInterval(4.9)))
        XCTAssertTrue(Press.isNew(last: t0, now: t0.addingTimeInterval(5)))
        XCTAssertTrue(Press.isNew(last: t0, now: t0.addingTimeInterval(-60)))     // the clock was set back
    }

    func testWhatANoteStillNeeds() {
        typealias W = NoteWork
        XCTAssertEqual(W.next(state: .waitingForSound, clipOnDisk: false, tailPlaying: true, episodeHere: true), .waitForTail)
        XCTAssertEqual(W.next(state: .waitingForSound, clipOnDisk: false, tailPlaying: false, episodeHere: false), .waitForEpisode)
        XCTAssertEqual(W.next(state: .waitingForSound, clipOnDisk: false, tailPlaying: false, episodeHere: true), .cut)
        // The app was closed between writing the sound bit and saying so on the note.
        XCTAssertEqual(W.next(state: .waitingForSound, clipOnDisk: true, tailPlaying: false, episodeHere: false), .words)
        XCTAssertEqual(W.next(state: .makingWords, clipOnDisk: true, tailPlaying: false, episodeHere: false), .words)
        // The sound bit is gone again: cut it once more.
        XCTAssertEqual(W.next(state: .makingWords, clipOnDisk: false, tailPlaying: false, episodeHere: true), .cut)
        XCTAssertEqual(W.next(state: .makingWords, clipOnDisk: false, tailPlaying: false, episodeHere: false), .waitForEpisode)
        for done in [Note.State.ready, .soundOnly("x"), .failed("x")] {
            XCTAssertEqual(W.next(state: done, clipOnDisk: true, tailPlaying: false, episodeHere: true), .nothing)
        }
        XCTAssertEqual(W.again(state: .failed("x"), clipOnDisk: false), .waitingForSound)
        XCTAssertEqual(W.again(state: .soundOnly("x"), clipOnDisk: true), .makingWords)
        XCTAssertNil(W.again(state: .ready, clipOnDisk: true))
    }

    func testLanguageChoice() {
        XCTAssertEqual(WordsLanguage.candidates(show: "sv-se", preferred: ["en-SE", "de-DE"]), ["sv-SE"])
        XCTAssertEqual(WordsLanguage.candidates(show: "", preferred: ["en-SE", "sv-SE"]), ["en-SE", "sv-SE", "de"])
        XCTAssertEqual(WordsLanguage.candidates(show: "English", preferred: []), ["en", "sv", "de"])
        XCTAssertEqual(WordsLanguage.locale("sv"), "sv-SE"); XCTAssertEqual(WordsLanguage.locale("de_at"), "de-AT"); XCTAssertEqual(WordsLanguage.locale("en"), "en-US")
        XCTAssertEqual(WordsLanguage.cannot("sv-SE"), "Sound kept. Swedish words cannot be made on this iPhone.")
        XCTAssertEqual(WordsLanguage.gettingReady("de"), "Getting the German words ready")
    }

    func testEpisodesFetchedByThemselves() {
        func ep(_ n: Int, daysAfterAdding d: Double) -> FeedEpisode {
            FeedEpisode(showID: "show_x", key: "e\(n)", title: "Episode \(n)", date: t0.addingTimeInterval(d * 86_400), audio: "https://media.example.com/\(n).mp3")
        }
        let old = [ep(3, daysAfterAdding: -1), ep(2, daysAfterAdding: -8), ep(1, daysAfterAdding: -15)]
        // Just added: only the newest of what was already out.
        XCTAssertEqual(AutoDownloads.wanted(old, played: [], addedAt: t0, count: 3).map(\.key), ["e3"])
        // Two new ones came since.
        let later = [ep(5, daysAfterAdding: 9), ep(4, daysAfterAdding: 2)] + old
        XCTAssertEqual(AutoDownloads.wanted(later, played: [], addedAt: t0, count: 3).map(\.key), ["e5", "e4"])
        XCTAssertEqual(AutoDownloads.wanted(later, played: ["show_x/e5"], addedAt: t0, count: 3).map(\.key), ["e4"])
        XCTAssertEqual(AutoDownloads.wanted(later, played: [], addedAt: t0, count: 1).map(\.key), ["e5"])
        XCTAssertEqual(AutoDownloads.wanted(later, played: [], addedAt: t0, count: 0), [])
        // A played file goes after a day.
        XCTAssertFalse(AutoDownloads.isDone(played: true, lastPlayedAt: t0, now: t0.addingTimeInterval(3600)))
        XCTAssertTrue(AutoDownloads.isDone(played: true, lastPlayedAt: t0, now: t0.addingTimeInterval(90_000)))
        XCTAssertFalse(AutoDownloads.isDone(played: false, lastPlayedAt: t0, now: t0.addingTimeInterval(900_000)))
    }

    func testFeedsAreReadEveryFewHours() {
        XCTAssertTrue(Refresh.isDue(last: nil, now: t0))
        XCTAssertFalse(Refresh.isDue(last: t0, now: t0.addingTimeInterval(3600)))
        XCTAssertTrue(Refresh.isDue(last: t0, now: t0.addingTimeInterval(3 * 3600)))
    }

    func testASummaryMayOnlyShorten() {
        let words = "The routine that sticks is the small one. Ten minutes at the desk every morning beats an hour once a week, because the kettle reminds you."
        XCTAssertEqual(Summary.checked("\"Small routines every morning stick better than a long one once a week.\"", from: words),
                       "Small routines every morning stick better than a long one once a week.")
        XCTAssertNil(Summary.checked("Scientists in Geneva proved meditation doubles productivity.", from: words))   // invented
        XCTAssertNil(Summary.checked("", from: words))
        XCTAssertNil(Summary.checked(words + " And more.", from: words))                                              // not shorter
    }
}
