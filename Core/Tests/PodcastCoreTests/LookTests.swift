import XCTest
@testable import PodcastCore

final class LookTests: XCTestCase {
    func testEachPartKeepsItsOwnColour() {
        XCTAssertEqual(PaintChoice.all([:])[.notes], .green)
        // Notes takes the player's blue: the player gets the green.
        let a = PaintChoice.choosing(.blue, for: .notes, in: [:]), now = PaintChoice.all(a)
        XCTAssertEqual(now[.notes], .blue); XCTAssertEqual(now[.listen], .green); XCTAssertEqual(Set(now.values).count, 5)
        XCTAssertEqual(PaintChoice.choosing(.green, for: .notes, in: a), [:])
        // Two devices, two choices: never two parts in one colour, and nothing unknown.
        XCTAssertEqual(Set(PaintChoice.all(["notes": "plum", "shows": "plum", "note": "teal", "listen": "indigo"]).values).count, 5)
    }
    func testWhiteWordsCanBeReadOnEveryColour() {
        func light(_ hex: String) -> Double {
            let v = Int(hex, radix: 16)!
            func part(_ shift: Int) -> Double { let x = Double((v >> shift) & 255) / 255; return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            let r = 0.2126 * part(16), g = 0.7152 * part(8), b = 0.0722 * part(0)
            return r + g + b
        }
        for n in PaintName.allCases { XCTAssertGreaterThan(1.05 / (light(n.pair.day) + 0.05), 4.5, n.title) }
    }
    func testEvening() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        func at(_ h: Int) -> Date { Date(timeIntervalSince1970: 1_798_761_600 + Double(h) * 3600) }
        XCTAssertEqual([5, 6, 19, 20, 23].map { Evening.isOn(true, from: 20, now: at($0), calendar: c) }, [true, false, false, true, true])
        XCTAssertFalse(Evening.isOn(false, from: 20, now: at(23), calendar: c)); XCTAssertEqual(Evening.calm("FFFFFF").count, 6)
    }
    func testOldSoundsGoAndWordsStay() {
        var lib = Sample.library(); let later = Sample.now.addingTimeInterval(400 * 86_400)
        XCTAssertTrue(lib.soundsToRetire(now: Sample.now).isEmpty)
        let go = lib.soundsToRetire(now: later)
        XCTAssertFalse(go.isEmpty); XCTAssertTrue(go.allSatisfy { $0.state == .ready && !$0.shownWords.isEmpty })
        var n = go[0]; let old = n; n.soundGoneAt = later; n.touch(later); lib.notes.put(n)
        XCTAssertFalse(lib.note(n.id)!.hasSound); XCTAssertEqual(lib.note(n.id)!.words, old.words)
        XCTAssertTrue(lib.soundsToClear(now: later).contains(n.id)); XCTAssertFalse(lib.soundsToRetire(now: later).contains { $0.id == n.id })
        // Another device's newer change that knows nothing of it does not bring the sound back.
        var other = old; other.touch(later.addingTimeInterval(60)); XCTAssertNotNil(other.taking(from: n).soundGoneAt)
    }
}
