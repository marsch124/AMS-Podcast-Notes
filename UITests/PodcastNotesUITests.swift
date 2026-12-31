import XCTest

// Screen tests, by identifier, on invented data in a temporary folder (`-sample`: never iCloud, no network).
final class PodcastNotesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-sample"] + extra; app.launch(); return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The shell: the four tabs are there (on the Mac: Notes and Settings), and each opens its page.
    func testTabs() {
        let app = launch()
        #if os(macOS)
        XCTAssertTrue(el(app, "tab-notes").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "tab-settings").exists)
        XCTAssertTrue(el(app, "mac-listening-line").exists)
        #else
        XCTAssertTrue(el(app, "tab-listen").waitForExistence(timeout: 30))
        for (tab, screen) in [("tab-notes", "notes-screen"), ("tab-shows", "shows-screen"), ("tab-queue", "queue-screen"), ("tab-listen", "listen-screen")] {
            XCTAssertTrue(el(app, tab).exists, tab)
            el(app, tab).tap()
            XCTAssertTrue(el(app, screen).waitForExistence(timeout: 10), screen)
        }
        #endif
    }
}
