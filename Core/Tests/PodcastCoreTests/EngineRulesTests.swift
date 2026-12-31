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

    /// Loudness readings of a real room: one sound near 6 s, then murmur that swings by 10 dB. The murmur must not hold the podcast.
    func testRoomMurmurAfterAVoiceEndsTheComment() {
        let room: [Double] = [-54,-49,-46,-36,-39,-45,-46,-43,-41,-40, -44,-42,-45,-43,-44,-42,-43,-42,-49,-55, -46,-44,-51,-45,-44,-54,-46,-30,-34,-44,
            -50,-52,-50,-53,-55,-54,-54,-56,-50,-33, -29,-40,-33,-32,-43,-49,-51,-42,-38,-50, -55,-58,-60,-61,-61,-62,-64,-52,-43,-34,
            -31,-24,-26,-26,-29,-31,-40,-32,-34,-40, -48,-56,-57,-57,-46,-41,-39,-47,-54,-48, -42,-49,-55,-54,-55,-54,-54,-49,-55,-48,
            -48,-52,-55,-55,-52,-41,-44,-48,-54,-56, -57,-56,-58,-48,-45,-43,-50,-53,-54,-52, -53,-56,-57,-49,-47,-52,-54,-53,-54,-51]
        var l = CommentListener()
        var v = CommentListener.Verdict.carryOn
        for level in room { v = l.hear(level: level, for: 0.1); if v != .carryOn { break } }
        XCTAssertNotEqual(v, .carryOn)
        XCTAssertLessThan(l.elapsed, 10.5)
    }

    /// One bump before he speaks, or a loud first word, must not make the rest of his comment count as silence.
    func testOneLoudMomentDoesNotCutTheComment() {
        var l = CommentListener()
        XCTAssertEqual(feed(&l, -55, for: 0.6), .carryOn)
        XCTAssertEqual(feed(&l, -20, for: 2), .carryOn)
        XCTAssertEqual(feed(&l, -37, for: 12), .carryOn)
        XCTAssertEqual(feed(&l, -55, for: 2.5), .stop(heard: true))
        var bump = CommentListener()
        XCTAssertEqual(feed(&bump, -55, for: 0.6), .carryOn)
        XCTAssertEqual(feed(&bump, -12, for: 0.4), .carryOn)
        XCTAssertEqual(feed(&bump, -30, for: 12), .carryOn)
    }

    func testCommentWithNothingSaidEndsAfterThreeSeconds() {
        var l = CommentListener()
        XCTAssertEqual(feed(&l, -58, for: 5), .stop(heard: false))
        XCTAssertEqual(l.elapsed, 3, accuracy: 0.11)
        // A steady noise (wind) is not a voice.
        var wind = CommentListener()
        XCTAssertEqual(feed(&wind, -30, for: 5), .stop(heard: false))
        // He speaks at once: the first small gap between his words shows what the noise is.
        var atOnce = CommentListener()
        XCTAssertEqual(feed(&atOnce, -15, for: 0.8), .carryOn)
        XCTAssertEqual(feed(&atOnce, -45, for: 0.1), .carryOn)
        XCTAssertEqual(feed(&atOnce, -15, for: 2), .carryOn)
        XCTAssertEqual(feed(&atOnce, -45, for: 2.5), .stop(heard: true))
    }

    func testSteadyNoiseIsNeverAVoice() {
        // The microphone wakes up with one dead reading, then steady traffic: that must not set the noise level.
        var l = CommentListener()
        XCTAssertEqual(l.hear(level: -160, for: 0.1), .carryOn)
        XCTAssertEqual(feed(&l, -42, for: 5), .stop(heard: false))
        XCTAssertEqual(l.elapsed, 3, accuracy: 0.11)
        // Loud wind, as loud as a voice, is still no voice.
        var wind = CommentListener()
        XCTAssertEqual(feed(&wind, -18, for: 5), .stop(heard: false))
        // A voice over the traffic is one.
        var over = CommentListener()
        _ = feed(&over, -42, for: 1)
        XCTAssertEqual(feed(&over, -28, for: 3), .carryOn)
        XCTAssertEqual(feed(&over, -42, for: 2.5), .stop(heard: true))
    }

    func testAShortCommentSpokenAtOnceIsKept() {
        // "Good one." said right at the press, in a quiet room: his voice is the first thing the microphone hears.
        for (from, to) in [(0.0, 0.5), (0.1, 0.9), (0.2, 1.2)] {
            var l = CommentListener()
            var t = 0.0, verdict = CommentListener.Verdict.carryOn
            while verdict == .carryOn, t < 10 {
                verdict = l.hear(level: t >= from - 0.001 && t < to - 0.001 ? -25 : -55, for: 0.1)
                t += 0.1
            }
            XCTAssertEqual(verdict, .stop(heard: true), "spoken \(from)–\(to) s")
            XCTAssertLessThan(l.elapsed, to + 2.6)
        }
    }

    func testGustsAreNotAVoice() {
        // Noise that swings 6 dB up and down around −30 from reading to reading: no three loud ones in a row.
        var l = CommentListener()
        var verdict = CommentListener.Verdict.carryOn, i = 0
        while verdict == .carryOn, i < 100 { verdict = l.hear(level: i % 2 == 0 ? -24 : -36, for: 0.1); i += 1 }
        XCTAssertEqual(verdict, .stop(heard: false))
        XCTAssertEqual(l.elapsed, 3, accuracy: 0.11)
        // One slammed door in a quiet room is no comment either.
        var door = CommentListener()
        _ = feed(&door, -55, for: 1)
        XCTAssertEqual(door.hear(level: -12, for: 0.1), .carryOn)
        XCTAssertEqual(feed(&door, -55, for: 5), .stop(heard: false))
    }

    func testAnEpisodeIsNotThrownAwayForAPassingTrouble() {
        // The sound bit could not be put into iCloud: wait, however often.
        XCTAssertEqual(CutTrouble.answer(.moving, tries: 1, inUse: false), .wait)
        XCTAssertEqual(CutTrouble.answer(.moving, tries: 50, inUse: false), .wait)
        // Could not be read: twice it may pass, the third time the file counts as broken.
        XCTAssertEqual(CutTrouble.answer(.reading, tries: 1, inUse: false), .wait)
        XCTAssertEqual(CutTrouble.answer(.reading, tries: 2, inUse: false), .wait)
        XCTAssertEqual(CutTrouble.answer(.reading, tries: 3, inUse: false), .fetchAgain)
        XCTAssertEqual(CutTrouble.answer(.noSound, tries: 1, inUse: false), .fetchAgain)
        // A file that is playing is never taken away.
        XCTAssertEqual(CutTrouble.answer(.reading, tries: 9, inUse: true), .wait)
        XCTAssertEqual(CutTrouble.answer(.noSound, tries: 1, inUse: true), .wait)
        XCTAssertEqual(CutTrouble.answer(.tooShort, tries: 1, inUse: false), .fail)
        XCTAssertEqual(CutTrouble.answer(.writing, tries: 1, inUse: true), .fail)
    }

    func testTryAgainAfterAFailedCutFetchesAFreshFile() {
        XCTAssertTrue(CutTrouble.wantsFreshFile(.failed(NoteWords.cutFailed)))
        XCTAssertFalse(CutTrouble.wantsFreshFile(.failed(NoteWords.wordsFailed)))
        XCTAssertFalse(CutTrouble.wantsFreshFile(.makingWords))
    }

    func testCommentIsThirtySecondsAtMost() {
        var l = CommentListener()
        _ = feed(&l, -55, for: 0.6)
        XCTAssertEqual(feed(&l, -20, for: 40), .stop(heard: true))
        XCTAssertEqual(l.elapsed, 30, accuracy: 0.11)
    }

    func testTwoPressesAreOneNote() {
        XCTAssertEqual(Press.kind(last: nil, now: t0), .new)
        XCTAssertEqual(Press.kind(last: t0, now: t0.addingTimeInterval(0.4)), .echo)
        XCTAssertEqual(Press.kind(last: t0, now: t0.addingTimeInterval(4.9)), .further)
        XCTAssertEqual(Press.kind(last: t0, now: t0.addingTimeInterval(5)), .new)
        XCTAssertEqual(Press.kind(last: t0, now: t0.addingTimeInterval(-60)), .new)     // the clock was set back
        // Which press keeps: as always, or swapped; never both, never none.
        XCTAssertTrue(Press.keeps(.previous, doubleKeeps: false)); XCTAssertFalse(Press.keeps(.next, doubleKeeps: false))
        XCTAssertFalse(Press.keeps(.previous, doubleKeeps: true)); XCTAssertTrue(Press.keeps(.next, doubleKeeps: true))
    }

    func testAPressFromOutsideNeedsSomethingPlaying() {
        XCTAssertTrue(Press.mayKeep(fromOutside: true, playing: true, pausedAt: nil, now: t0))
        XCTAssertTrue(Press.mayKeep(fromOutside: true, playing: false, pausedAt: t0.addingTimeInterval(-240), now: t0))
        XCTAssertFalse(Press.mayKeep(fromOutside: true, playing: false, pausedAt: t0.addingTimeInterval(-400), now: t0))
        XCTAssertFalse(Press.mayKeep(fromOutside: true, playing: false, pausedAt: nil, now: t0))          // paused since before the app started
        XCTAssertTrue(Press.mayKeep(fromOutside: false, playing: false, pausedAt: nil, now: t0))          // the big button
        // Just after an episode's end the press belongs to that episode.
        XCTAssertTrue(Press.isForEnded(endedAt: t0.addingTimeInterval(-4), now: t0, positionInNext: 4))
        XCTAssertFalse(Press.isForEnded(endedAt: t0.addingTimeInterval(-40), now: t0, positionInNext: 40))
        XCTAssertFalse(Press.isForEnded(endedAt: nil, now: t0, positionInNext: 2))
    }

    func testStreamedAndLoadedLength() {
        XCTAssertFalse(Clip.lengthsDiffer(streamed: 2520, file: 2521.5))
        XCTAssertTrue(Clip.lengthsDiffer(streamed: 2520, file: 2581))
        XCTAssertFalse(Clip.lengthsDiffer(streamed: 0, file: 2581))          // not known: nothing to say
        var n = Note(showID: "show_x", showTitle: "The Morning Desk", episodeKey: "e1", episodeTitle: "Why small routines stick", from: 100, to: 145, now: t0)
        XCTAssertNil(n.streamedLength); XCTAssertFalse(n.soundMayBeOff)
        n.streamedLength = 2520; n.soundMayBeOff = true
        // It travels in the file and comes back, also through a version that does not know it.
        let back = try! JSONDecoder.app.decode(Note.self, from: JSONEncoder.app.encode(n))
        XCTAssertEqual(back.streamedLength, 2520); XCTAssertTrue(back.soundMayBeOff)
    }

    func testWhatIsNotAnEpisodeFile() {
        XCTAssertTrue(DownloadCheck.isSound(kind: "audio/mpeg", bytes: 40_000_000))
        XCTAssertTrue(DownloadCheck.isSound(kind: nil, bytes: 40_000_000))
        XCTAssertFalse(DownloadCheck.isSound(kind: "text/html; charset=utf-8", bytes: 90_000))
        XCTAssertFalse(DownloadCheck.isSound(kind: "audio/mpeg", bytes: 312))
    }

    func testWhichHearingOfACommentIsBelieved() {
        XCTAssertEqual(WordsLanguage.best([("try the stretch", 0.9), ("trä de stretch", nil), ("drei", 0.2)]), 0)
        XCTAssertEqual(WordsLanguage.best([("prova med stretchen", 0.31), ("Prova med stretchen i morgon.", nil)]), 1)
        XCTAssertEqual(WordsLanguage.best([("", 0.9), ("  ", nil), ("Morgen ausprobieren", 0.4)]), 2)
        XCTAssertNil(WordsLanguage.best([("", nil), ("", 0.8)]))
        XCTAssertEqual(NoteWords.waiting(why: "No internet"), "No internet. Words come when the episode has loaded.")
        XCTAssertEqual(NoteWords.waiting(why: ""), "Words come when the episode has loaded")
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
