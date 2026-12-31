import XCTest
@testable import PodcastCore

final class CoverToneTests: XCTestCase {
    private func cover(_ parts: [(CoverTone.RGB, Int)]) -> [UInt8] {
        parts.flatMap { c, n in Array(repeating: [UInt8(c.r * 255), UInt8(c.g * 255), UInt8(c.b * 255), 255], count: n).flatMap { $0 } }
    }
    /// The strongest colour wins over white and black; a cover without colour, or no cover, gives the calm one.
    func testStrongestColour() {
        let blue = CoverTone.pick(cover([(.init(1, 1, 1), 60), (.init(0.1, 0.2, 0.8), 30), (.init(0, 0, 0), 10)]))
        XCTAssertGreaterThan(blue.b, blue.r); XCTAssertGreaterThan(blue.b, blue.g)
        XCTAssertEqual(CoverTone.pick(cover([(.init(1, 1, 1), 50), (.init(0.2, 0.2, 0.2), 50)])), CoverTone.plain)
        XCTAssertEqual(CoverTone.pick([]), CoverTone.plain)
    }
    /// White words stay readable on every colour a cover can have, and it is never teal.
    func testAlwaysReadableNeverTeal() {
        for h in stride(from: 0.0, to: 1, by: 0.02) {
            for (s, v) in [(1.0, 1.0), (0.4, 1), (1, 0.3), (0.5, 0.5)] {
                let c = CoverTone.readable(CoverTone.rgb(h, s, v)), l = CoverTone.light(c)
                XCTAssertLessThanOrEqual(l, CoverTone.lightest + 0.001); XCTAssertGreaterThanOrEqual(l, CoverTone.darkest - 0.001, "\(h) \(s) \(v)")
                let now = CoverTone.hsv(c).h
                XCTAssertFalse(now > 0.44 && now < 0.54, "teal at \(h)")
            }
        }
    }
    func testShowSearch() {
        let shows = [Show(title: "Kvällsbänken", author: "Mia Ek", feed: "https://a.example/1"), Show(title: "Slow Miles Club", author: "J. Park", feed: "https://a.example/2")]
        XCTAssertEqual(ShowSearch.filter(shows, "kvalls").map(\.title), ["Kvällsbänken"])
        XCTAssertEqual(ShowSearch.filter(shows, "park slow").map(\.title), ["Slow Miles Club"])
        XCTAssertTrue(ShowSearch.filter(shows, "  ").isEmpty)
    }
}
