import XCTest

// Screen tests, by identifier, on invented data in a temporary folder (`-sample`: never iCloud, no network).
final class PodcastNotesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-sample"] + extra; app.launch(); return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// A tab: iOS does not hand a tab's identifier to its tab bar, so there it is found by its word.
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        #if os(macOS)
        return el(app, "tab-" + name)
        #else
        return app.tabBars.buttons[name.capitalized].firstMatch
        #endif
    }

    /// The shell: the four tabs are there (on the Mac: Notes and Settings), and each opens its page.
    func testTabs() {
        let app = launch()
        #if os(macOS)
        XCTAssertTrue(el(app, "tab-notes").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "tab-settings").exists)
        XCTAssertTrue(el(app, "mac-listening-line").exists)
        #else
        XCTAssertTrue(tab(app, "listen").waitForExistence(timeout: 30))
        for name in ["notes", "shows", "queue", "listen"] {
            let screen = name + "-screen"
            XCTAssertTrue(tab(app, name).exists, name)
            tab(app, name).tap()
            XCTAssertTrue(el(app, screen).waitForExistence(timeout: 10), screen)
        }
        #endif
    }

    /// The main path on invented data: open a note and play its sound bit again; then Shows and a show's page.
    func testNoteAndShow() {
        let app = launch()
        XCTAssertTrue(tab(app, "notes").waitForExistence(timeout: 30))
        tab(app, "notes").tap()
        XCTAssertTrue(el(app, "notes-search").waitForExistence(timeout: 10))
        let row = el(app, "note-note_sample1")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(el(app, "note-heading").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "note-words").exists)
        let play = el(app, "note-play")
        XCTAssertTrue(play.exists)
        XCTAssertEqual(play.label, "Play this bit again")
        play.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'note-play' AND label == 'Stop'")).firstMatch.waitForExistence(timeout: 5))
        el(app, "note-play").tap()
        XCTAssertTrue(el(app, "note-own-edit").exists)
        XCTAssertTrue(el(app, "note-copy").exists)
        #if !os(macOS)
        // The Mac has no Shows: listening is on the iPhone.
        tab(app, "shows").tap()
        XCTAssertTrue(el(app, "shows-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "shows-add").exists)
        let show = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'show-show_'")).firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10))
        show.tap()
        XCTAssertTrue(el(app, "show-page").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "show-settings").exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'episode-'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "mini-player").exists)
        #endif
    }
}
