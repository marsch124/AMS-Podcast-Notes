import XCTest
@testable import PodcastCore

final class OwnWordsTests: XCTestCase {
    func testNothingWrittenIsLost() {
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "a b", stored: "a"), "a b")
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "", stored: "a"), "")            // he cleared it, nobody else touched it
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "a", stored: "new"), "new")      // he changed nothing
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "", stored: "new"), "new")
        XCTAssertEqual(OwnWords.merged(start: "", mine: "phone", stored: "pad"), "pad\n\nphone")
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "a b\nc", stored: "a b"), "a b\nc")
        XCTAssertEqual(OwnWords.merged(start: "a", mine: "a", stored: ""), "")            // cleared on the other device
        XCTAssertEqual(OwnWords.merged(start: "", mine: "yes", stored: "yesterday"), "yesterday\n\nyes")
    }
}
