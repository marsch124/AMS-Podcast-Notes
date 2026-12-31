import XCTest
@testable import PodcastCore

/// 0.4: the player's rules, each with one small test on invented data.
final class PlayerTests: XCTestCase {
    /// Damaged numbers never stop the app; without a guid the first address names the episode, also when the sound is taken from the second.
    func testDamagedAndDoubled() {
        XCTAssertEqual(Chapters.tidy([Chapter(start: 0, title: "a"), Chapter(start: 1e300, title: "b"), Chapter(start: 9, title: "c")]).count, 2)
        XCTAssertFalse(TimeText.text(1e300).isEmpty)
        XCTAssertEqual(Feed.seconds("1e300"), 0); XCTAssertEqual(Feed.seconds("inf"), 0); XCTAssertEqual(Feed.seconds("1:02:03"), 3723)
        XCTAssertFalse(MobileDownloads.small.allows(bytes: 0, duration: 1e300))
        let feed = Feed.parse(Data("<rss><channel><title>T</title><item><title>E</title><enclosure url=\"https://a.example.com/v.mp4\" type=\"video/mp4\"/><enclosure url=\"https://a.example.com/s.mp3\" type=\"audio/mpeg\"/></item></channel></rss>".utf8))
        XCTAssertEqual(feed?.episodes.first?.key, "https://a.example.com/v.mp4"); XCTAssertEqual(feed?.episodes.first?.audio, "https://a.example.com/s.mp3")
    }

    func testJumpsAndStepBack() {
        XCTAssertEqual([5, 15, 22, 40, 500].map(Jump.tidy), [10, 15, 15, 45, 60])
        XCTAssertEqual(StepBack.place(100, back: 3), 97)
        XCTAssertEqual(StepBack.place(2, back: 5), 0)
        XCTAssertEqual(StepBack.place(62, back: 5, opening: 60), 60)      // not back into the opening
        XCTAssertEqual(StepBack.place(40, back: 5, opening: 60), 35)      // he is in the opening by his own wish
        XCTAssertEqual(AppSettings.speed(3.4), 3)
    }
    func testOpeningAndEnd() {
        XCTAssertEqual(ShowEnds.start(opening: 60, end: 30, duration: 1800), 60)
        XCTAssertEqual(ShowEnds.start(opening: 60, end: 30, duration: 0), 60)
        XCTAssertEqual(ShowEnds.start(opening: 60, end: 30, duration: 100), 0)      // a trailer
        XCTAssertEqual(ShowEnds.stop(opening: 60, end: 30, duration: 1800), 1770)
        XCTAssertNil(ShowEnds.stop(opening: 0, end: 30, duration: 0)); XCTAssertNil(ShowEnds.stop(opening: 0, end: 30, duration: 70)); XCTAssertNil(ShowEnds.stop(opening: 10, end: 0, duration: 1800))
    }
    func testMobile() {
        XCTAssertTrue(MobileDownloads.small.allows(bytes: 30_000_000, duration: 0)); XCTAssertFalse(MobileDownloads.small.allows(bytes: 90_000_000, duration: 60))
        XCTAssertTrue(MobileDownloads.small.allows(bytes: 0, duration: 1800)); XCTAssertFalse(MobileDownloads.small.allows(bytes: 0, duration: 0)); XCTAssertFalse(MobileDownloads.small.allows(bytes: 0, duration: 600, isVideo: true))
        XCTAssertFalse(MobileDownloads.never.allows(bytes: 1, duration: 1)); XCTAssertTrue(MobileDownloads.always.allows(bytes: 0, duration: 0))
    }
    func testBar() {
        XCTAssertEqual(EpisodeLine.part(position: 30, duration: 60, played: false), 0.5)
        XCTAssertNil(EpisodeLine.part(position: 30, duration: 60, played: true)); XCTAssertNil(EpisodeLine.part(position: 0, duration: 60, played: false)); XCTAssertNil(EpisodeLine.part(position: 9, duration: 0, played: false))
    }
    /// New fields travel; a file of 0.3 gets the usual values; a word of a later version stays in the file.
    func testStored() throws {
        var lib = Sample.library()
        var show = lib.liveShows[0]; show.speed = 1.6; show.skipStart = 45; show.skipEnd = 20; lib.shows.put(show)
        lib.settings.speed = 1.2; lib.settings.jumpAhead = 45; lib.settings.mobile = "roaming"
        let back = try JSONDecoder.app.decode(Library.self, from: JSONEncoder.app.encode(lib))
        XCTAssertEqual(back, lib); XCTAssertEqual(back.speed(forShow: show.id), 1.6); XCTAssertEqual(back.speed(forShow: lib.liveShows[1].id), 1.2); XCTAssertEqual(back.speed(forShow: nil), 1.2)
        XCTAssertEqual(back.settings.mobileDownloads, .never); XCTAssertEqual(back.settings.mobile, "roaming")
        let old = try JSONDecoder.app.decode(AppSettings.self, from: Data(#"{"speed":1.5}"#.utf8))
        XCTAssertEqual([old.jumpBack, old.jumpAhead, old.stepBack], [15, 30, 3]); XCTAssertFalse(old.skipSilence); XCTAssertTrue(old.sameLoudness)
        XCTAssertLessThanOrEqual(Library.leastFormat, 2)
    }

    func testChapterJumps() {
        let c = Chapters.tidy([Chapter(start: 300, title: "Two"), Chapter(start: 0, title: " One "), Chapter(start: 300, title: "again"), Chapter(start: 900, title: "", link: "javascript:x"), Chapter(start: 5000, title: "past the end")], duration: 1200)
        XCTAssertEqual(c, [Chapter(start: 0, title: "One"), Chapter(start: 300, title: "Two"), Chapter(start: 900, title: "Chapter 3")])
        XCTAssertEqual(Chapters.index(at: 310, in: c), 1); XCTAssertEqual(Chapters.next(from: 310, in: c), 900); XCTAssertNil(Chapters.next(from: 950, in: c))
        XCTAssertEqual(Chapters.previous(from: 310, in: c), 300); XCTAssertEqual(Chapters.previous(from: 301, in: c), 0); XCTAssertEqual(Chapters.previous(from: 1, in: c), 0)
        XCTAssertTrue(Chapters.tidy([Chapter(start: 0, title: "alone")]).isEmpty)
        XCTAssertEqual(Chapters.json(Data(#"{"version":"1.2.0","chapters":[{"startTime":0,"title":"Hello"},{"startTime":"62.5","title":"Tea","url":"https://a.example.com"},{"startTime":70,"toc":false}]}"#.utf8)),
                       [Chapter(start: 0, title: "Hello"), Chapter(start: 62.5, title: "Tea", link: "https://a.example.com")])
        XCTAssertTrue(Chapters.json(Data("<html>".utf8)).isEmpty)
    }
    /// An mp3's own chapters, in both kinds of ID3; a damaged tag gives none and never breaks the app.
    func testID3() {
        for v4 in [false, true] {
            func number(_ n: Int, _ seven: Bool) -> [UInt8] { seven ? [21, 14, 7, 0].map { UInt8(n >> $0 & 0x7F) } : [24, 16, 8, 0].map { UInt8(n >> $0 & 0xFF) } }
            func frame(_ name: String, _ body: [UInt8]) -> [UInt8] { Array(name.utf8) + number(body.count, v4) + [0, 0] + body }
            func chap(_ id: String, _ ms: Int, _ title: String) -> [UInt8] {
                frame("CHAP", Array(id.utf8) + [0] + number(ms, false) + number(ms + 1000, false) + [255, 255, 255, 255, 255, 255, 255, 255] + frame("TIT2", [3] + Array(title.utf8)))
            }
            let body = frame("TIT2", [0] + Array("Episode".utf8)) + frame("APIC", [UInt8](repeating: 7, count: 300)) + chap("c0", 0, "Början") + chap("c1", 754_000, "Tea")
            let tag = [0x49, 0x44, 0x33, v4 ? 4 : 3, 0, 0] + number(body.count, true) + body
            XCTAssertEqual(Chapters.id3(Data(tag)), [Chapter(start: 0, title: "Början"), Chapter(start: 754, title: "Tea")])
            XCTAssertEqual(Chapters.id3Size(Data(tag)), tag.count)
            for cut in stride(from: 0, to: tag.count, by: 7) { _ = Chapters.id3(Data(tag.prefix(cut))) }
        }
        XCTAssertTrue(Chapters.id3(Data([1, 2, 3])).isEmpty)
    }
    func testText() {
        let t = ShowText("<p>Hello &amp; <b>welcome</b>, see <a href=\"https://a.example.com/x?a=1&amp;b=2\">the page</a>.</p><ul><li>00:00 Start</li><li>(12:30) The restart</li><li>1:02:03 &#8211; End</li></ul><script>bad()</script><a href='javascript:x'>no</a> https://b.example.com/y. At 18:30 sharp (5:10)", duration: 4000)
        XCTAssertEqual(t.lines[0].map(\.text).joined(), "Hello & welcome, see the page.")
        XCTAssertEqual(t.lines[0].compactMap(\.link), ["https://a.example.com/x?a=1&b=2"])
        XCTAssertEqual(t.lines[1].compactMap(\.time) + t.lines[2].compactMap(\.time) + t.lines[3].compactMap(\.time), [0, 750, 3723])
        let last = t.lines[4]
        XCTAssertEqual(last.map(\.text).joined(), "no https://b.example.com/y. At 18:30 sharp (5:10)")
        XCTAssertEqual(last.compactMap(\.link), ["https://b.example.com/y"]); XCTAssertEqual(last.compactMap(\.time), [310])
        XCTAssertEqual(Chapters.fromText(t, duration: 4000).map(\.title), ["Start", "The restart", "End"])
        XCTAssertTrue(Chapters.fromText(ShowText("5:00 one\n3:00 two\n6:00 three"), duration: 0).isEmpty)
        XCTAssertEqual(ShowText("One\nTwo 5 < 6").lines.count, 2)
        XCTAssertTrue(ShowText("<p> </p>").isEmpty)
    }
    func testFeed() throws {
        let text = """
        <rss xmlns:psc="x" xmlns:podcast="y" xmlns:content="z"><channel><title>T</title>
        <item><title>A</title><guid>a</guid><description>short</description><content:encoded><![CDATA[<p>The long text</p>]]></content:encoded>
        <enclosure url="https://m.example.com/a.mp4" type="video/mp4"/><enclosure url="https://m.example.com/a.mp3" type="audio/mpeg"/>
        <podcast:chapters url="https://m.example.com/a.json" type="application/json+chapters"/>
        <psc:chapters><psc:chapter start="00:00:00.000" title="One"/><psc:chapter start="00:05:10.500" title="Two"/></psc:chapters></item>
        <item><title>V</title><guid>v</guid><enclosure url="https://m.example.com/v.mp4" type="video/mp4"/></item></channel></rss>
        """
        let f = try XCTUnwrap(Feed.parse(Data(text.utf8)))
        XCTAssertEqual(f.episodes[0].audio, "https://m.example.com/a.mp3"); XCTAssertFalse(f.episodes[0].isVideo); XCTAssertTrue(f.episodes[1].isVideo)
        XCTAssertEqual(f.episodes[0].chapterFile, "https://m.example.com/a.json"); XCTAssertEqual(f.episodes[0].chapters?.map(\.start), [0, 310.5])
        XCTAssertEqual(f.texts, ["a": "<p>The long text</p>"])
    }

    func testSilences() {
        // 2 s speech, 1.5 s silence, 1 s speech, 0.4 s breath, 1 s speech, 2 s quiet music, 1 s speech; a level every 0.02 s.
        func part(_ db: Float, _ s: Double) -> [Float] { [Float](repeating: db, count: Int((s / 0.02).rounded())) }
        let l = part(-20, 2) + part(-70, 1.5) + part(-22, 1) + part(-70, 0.4) + part(-20, 1) + part(-38, 2) + part(-20, 1)
        let speech = Silences.speechLevel(l)!
        XCTAssertEqual(speech, -20.4, accuracy: 0.6)
        let m = SoundMap(level: speech, length: 8.9, skips: Silences.skips(l, step: 0.02, speech: speech))
        XCTAssertEqual(m.skips.count, 2); XCTAssertEqual(m.skips[0], 2.16, accuracy: 0.001); XCTAssertEqual(m.skips[1], 3.34, accuracy: 0.001)
        XCTAssertEqual(m.saved, 1.18, accuracy: 0.001)
        XCTAssertNil(m.target(at: 1.9)); XCTAssertEqual(m.target(at: 2.2)!, 3.34, accuracy: 0.001); XCTAssertNil(m.target(at: 3.3)); XCTAssertNil(m.target(at: 5))
        XCTAssertNil(Silences.speechLevel(part(-90, 1))); XCTAssertTrue(SoundMap(level: nil, length: 0, skips: []).starts.isEmpty)
    }
    /// Plays a tone through the chain; gives the loudness of its last second and the highest peak of all.
    private func play(_ amplitude: Double, _ want: SoundChain.Want, hz: Double = 500, seconds: Double = 6) -> (level: Double, peak: Double) {
        let rate = 16_000.0, chain = SoundChain(want), size = 512
        chain.prepare(rate: rate, channels: 2)
        let a = UnsafeMutablePointer<Float>.allocate(capacity: size), b = UnsafeMutablePointer<Float>.allocate(capacity: size)
        defer { a.deallocate(); b.deallocate() }
        var sum = 0.0, n = 0, top = 0.0, t = 0
        while Double(t) < seconds * rate {
            for i in 0..<size { a[i] = Float(amplitude * sin(2 * .pi * hz * Double(t + i) / rate)); b[i] = a[i] }
            chain.lanes[0] = a; chain.lanes[1] = b
            chain.process(frames: size, lanes: 2)
            t += size
            for i in 0..<size { top = max(top, abs(Double(b[i]))); if Double(t) > (seconds - 1) * rate { sum += Double(b[i]) * Double(b[i]); n += 1 } }
        }
        return (10 * log10(sum / Double(n)), top)
    }
    private let even = SoundChain.Want(clear: false, level: true), clear = SoundChain.Want(clear: true, level: false)
    /// Switched off, the sound is untouched; nothing is ever clipped.
    func testSoundUntouchedAndNeverClipped() {
        XCTAssertEqual(play(0.1, .init(clear: false, level: false), seconds: 1.5).peak, 0.1, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(play(1, .init(clear: true, level: true, known: -40), seconds: 3).peak, 0.9501)
    }
    /// A quiet and a loud show end up equally loud, heard for the first time or read before.
    func testSameLoudnessQuiet() { XCTAssertEqual(play(0.05, even).level, -19, accuracy: 0.5) }
    func testSameLoudnessLoud() { XCTAssertEqual(play(0.4, even).level, -19, accuracy: 0.5) }
    func testSameLoudnessKnown() { XCTAssertEqual(play(0.05, .init(clear: false, level: true, known: -29.03), seconds: 3).level, -19, accuracy: 0.3) }
    /// Clearer voices: rumble goes down, the band of the consonants comes up.
    func testClearVoicesBand() {
        let middle = play(0.02, clear, hz: 500, seconds: 2).level
        XCTAssertLessThan(play(0.02, clear, hz: 40, seconds: 2).level, middle - 12)
        XCTAssertGreaterThan(play(0.02, clear, hz: 2800, seconds: 2).level, middle + 3)
    }
    /// Quiet words come nearer to loud ones (20 dB apart before).
    func testClearVoicesCompress() { XCTAssertLessThan(play(0.5, clear, seconds: 2).level - play(0.05, clear, seconds: 2).level, 15) }
    func testLevelKeeper() {
        var k = LevelKeeper(); XCTAssertNil(k.level); k.hear(power: 0.01, for: 5); k.hear(power: 0.000_001, for: 60); XCTAssertEqual(k.level!, -20, accuracy: 0.01)
    }
}
