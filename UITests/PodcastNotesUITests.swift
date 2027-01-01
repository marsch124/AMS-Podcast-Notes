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

    /// The frame: the four tabs, each with its page; the small player opens the player; the gear opens Settings.
    /// On the Mac: the notes with the open one beside them.
    func testTabs() {
        let app = launch()
        #if os(macOS)
        XCTAssertTrue(el(app, "notes-screen").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "note-heading").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "mac-listening-line").exists)
        #else
        XCTAssertTrue(tab(app, "notes").waitForExistence(timeout: 30))
        // Search is last elsewhere (testSearch): while it is open iOS folds the other tabs into one button.
        for name in ["shows", "queue", "notes"] {
            tab(app, name).tap()
            XCTAssertTrue(el(app, name + "-screen").waitForExistence(timeout: 10), name)
        }
        el(app, "mini-open").tap()
        XCTAssertTrue(el(app, "listen-keep").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "listen-speed").exists)
        el(app, "listen-queue").tap()
        XCTAssertTrue(el(app, "queue-screen").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "listen-keep").waitForNonExistence(timeout: 10))
        tab(app, "notes").tap()
        el(app, "open-settings").tap()
        XCTAssertTrue(el(app, "settings-done").waitForExistence(timeout: 10))
        el(app, "settings-done").tap()
        XCTAssertTrue(el(app, "settings-done").waitForNonExistence(timeout: 10))
        #endif
    }

    /// The main path on invented data: open a note and play its sound bit again; then a show's page.
    func testNoteAndShow() {
        let app = launch()
        let row = el(app, "note-note_sample1")
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        XCTAssertTrue(el(app, "note-heading").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "note-words-text").exists)
        let play = el(app, "note-play")
        XCTAssertEqual(play.label, "Play this bit again")
        play.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'note-play' AND label == 'Stop'")).firstMatch.waitForExistence(timeout: 5))
        el(app, "note-play").tap()
        XCTAssertTrue(el(app, "note-copy").exists)
        XCTAssertTrue(el(app, "note-more").exists)
        #if !os(macOS)
        // His own words: the page opens on top, Save brings them onto the note.
        app.swipeUp()
        el(app, "note-own-edit").tap()
        XCTAssertTrue(el(app, "words-editor").waitForExistence(timeout: 10))
        app.typeText(" Tried it")
        el(app, "words-save").tap()
        XCTAssertTrue(el(app, "words-editor").waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Tried it'")).firstMatch.waitForExistence(timeout: 10))
        #endif
        #if !os(macOS)
        // The Mac has no Shows: listening is on the iPhone. (Scrolling down has folded the tab bar; back up it opens.)
        for _ in 0..<3 where !tab(app, "shows").exists { app.swipeDown() }
        tab(app, "shows").tap()
        XCTAssertTrue(el(app, "shows-add").waitForExistence(timeout: 10))
        let show = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'show-show_'")).firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10))
        show.tap()
        XCTAssertTrue(el(app, "show-settings").waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'episode-'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "mini-open").exists)
        #endif
    }

    /// 0.3: a word put right, the name it teaches, a title; the practice page and the names in Settings.
    func testCorrectAndTeach() {
        #if !os(macOS)
        let app = launch(["-note", "note_sample2"])
        XCTAssertTrue(el(app, "note-words-text").waitForExistence(timeout: 30))
        el(app, "note-correct").tap()
        let editor = el(app, "words-editor")
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        app.typeText(" Berggren")
        el(app, "words-save").tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'note-words-text' AND label CONTAINS 'Berggren'")).firstMatch.waitForExistence(timeout: 10))
        el(app, "note-more").tap()
        el(app, "note-title-edit").tap()
        XCTAssertTrue(el(app, "title-field").waitForExistence(timeout: 10))
        app.typeText("Restarts")
        el(app, "words-save").tap()
        XCTAssertTrue(app.staticTexts["Restarts"].firstMatch.waitForExistence(timeout: 10))
        app.terminate()

        let settings = launch(["-open", "settings", "-page", "practice", "-arrived"])
        XCTAssertTrue(el(settings, "practice-state").waitForExistence(timeout: 30))
        XCTAssertEqual(el(settings, "practice-state").label, "Triple press arrived")
        settings.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(el(settings, "press-which").waitForExistence(timeout: 10))
        settings.buttons["Double press"].firstMatch.tap()
        XCTAssertTrue(settings.staticTexts["AirPods: double press"].firstMatch.waitForExistence(timeout: 10) || settings.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'AirPods: double press'")).firstMatch.exists)
        settings.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<4 where !el(settings, "settings-names").exists || !el(settings, "settings-names").isHittable { settings.swipeUp() }
        el(settings, "settings-names").tap()
        el(settings, "names-add").tap()
        XCTAssertTrue(el(settings, "name-right").waitForExistence(timeout: 10))
        settings.typeText("Ylva Strand")
        el(settings, "name-save").tap()
        XCTAssertTrue(settings.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Ylva Strand'")).firstMatch.waitForExistence(timeout: 10))
        #endif
    }

    /// Search finds a note by a word and a show by its name.
    func testSearch() {
        #if !os(macOS)
        let app = launch(["-open", "search", "-search", "slow miles"])
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'found-note_'")).firstMatch.waitForExistence(timeout: 30))
        let show = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'found-show_'")).firstMatch
        XCTAssertTrue(show.exists)
        show.tap()
        XCTAssertTrue(el(app, "show-settings").waitForExistence(timeout: 10))
        #endif
    }

    /// 0.4: chapters and text in the player, the chosen jump, a show's own speed, how far he has listened.
    func testThePlayer() {
        #if !os(macOS)
        let app = launch(["-open", "listen"])
        XCTAssertTrue(el(app, "chapter-now").waitForExistence(timeout: 30))
        XCTAssertTrue(el(app, "chapter-now").label.hasPrefix("4 of 6"))
        el(app, "chapter-next").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'chapter-now' AND label BEGINSWITH '5 of 6'")).firstMatch.waitForExistence(timeout: 10))
        el(app, "listen-episode").tap()
        XCTAssertTrue(el(app, "chapter-1").waitForExistence(timeout: 10))
        el(app, "chapter-1").tap()
        el(app, "episode-done").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'chapter-now' AND label BEGINSWITH '2 of 6'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "listen-speaker").exists)
        el(app, "listen-speed").tap()
        XCTAssertTrue(el(app, "speed-own").waitForExistence(timeout: 10))
        app.switches["speed-own"].switches.firstMatch.tap()
        el(app, "speed-3").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'speed-now' AND label == 'Speed 3'")).firstMatch.waitForExistence(timeout: 5))
        app.terminate()

        // The speed of all shows is another one; the jump he picks is the one on the button.
        let settings = launch(["-open", "settings"])
        XCTAssertTrue(el(settings, "settings-jump-ahead").waitForExistence(timeout: 30))
        settings.segmentedControls["settings-jump-ahead"].buttons["45"].tap()
        el(settings, "settings-done").tap()
        el(settings, "mini-open").tap()
        XCTAssertTrue(settings.buttons["Ahead 45 seconds"].waitForExistence(timeout: 10))
        settings.terminate()

        let show = launch(["-open", "shows", "-show", "first", "-sheet", "showsettings"])
        XCTAssertTrue(el(show, "show-opening").waitForExistence(timeout: 30))
        show.steppers["show-opening"].buttons.element(boundBy: 1).tap()
        el(show, "show-settings-save").tap()
        XCTAssertTrue(el(show, "heard-bar").waitForExistence(timeout: 10))
        #endif
    }

    /// 0.5: by date, chosen ones removed and brought back from the bin, the archive, one show's notes.
    func testReadAndFind() {
        #if !os(macOS)
        let app = launch()
        XCTAssertTrue(el(app, "note-note_sample1").waitForExistence(timeout: 30))
        XCTAssertFalse(el(app, "note-note_sample7").exists)
        el(app, "notes-filter").tap()
        app.buttons["By date"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'notes-day-'")).firstMatch.waitForExistence(timeout: 10))
        el(app, "notes-more").tap(); el(app, "notes-choose").tap()
        el(app, "choose-note_sample1").tap(); el(app, "choose-note_sample2").tap()
        XCTAssertEqual(el(app, "choose-count").label, "2 notes chosen")
        el(app, "choose-remove").tap()
        XCTAssertTrue(el(app, "note-note_sample1").waitForNonExistence(timeout: 10))
        el(app, "notes-more").tap(); el(app, "notes-bin").tap()
        XCTAssertTrue(el(app, "bin-back-note_sample1").waitForExistence(timeout: 10))
        el(app, "bin-back-note_sample1").tap()
        XCTAssertTrue(el(app, "bin-back-note_sample1").waitForNonExistence(timeout: 10))
        el(app, "notes-all").tap()
        let note = el(app, "note-note_sample1")
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.swipeLeft()
        el(app, "swipe-archive").tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 10))
        el(app, "notes-more").tap(); el(app, "notes-archive").tap()
        XCTAssertTrue(el(app, "note-note_sample1").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "note-note_sample7").exists)
        el(app, "notes-more").tap(); el(app, "notes-by-show").tap()
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'counts-show_'")).firstMatch.tap()
        XCTAssertTrue(el(app, "show-notes-head").waitForExistence(timeout: 10))
        el(app, "notes-all").tap()
        XCTAssertTrue(el(app, "show-notes-head").waitForNonExistence(timeout: 10))
        #endif
    }

    /// 0.6: the ways to send a note, each page opened and left again.
    func testSend() {
        #if !os(macOS)
        let app = launch(["-note", "first"])
        XCTAssertTrue(el(app, "note-share").waitForExistence(timeout: 30))
        el(app, "note-share").tap(); el(app, "send-task").tap()
        XCTAssertTrue(el(app, "task-words").waitForExistence(timeout: 10))
        XCTAssertTrue(el(app, "task-day").exists)
        el(app, "task-cancel").tap()
        el(app, "note-share").tap(); el(app, "send-picture").tap()
        XCTAssertTrue(el(app, "picture-image").waitForExistence(timeout: 10)); XCTAssertTrue(el(app, "picture-share").exists)
        el(app, "picture-cancel").tap()
        el(app, "note-share").tap(); el(app, "send-book").tap()
        XCTAssertEqual(app.textFields["book-title"].value as? String, "The Quiet Kiln")
        el(app, "book-send").tap()
        XCTAssertTrue(el(app, "book-title").waitForNonExistence(timeout: 10))
        el(app, "note-anna").tap()
        XCTAssertTrue(el(app, "anna-address").waitForExistence(timeout: 10))
        el(app, "anna-cancel").tap()
        #endif
    }

    /// 0.7: groups, covers, the two lists behind the three dots, older ones played, episodes by word.
    func testShelf() {
        #if !os(macOS)
        let app = launch(["-open", "shows"])
        XCTAssertTrue(el(app, "shows-more").waitForExistence(timeout: 30))
        el(app, "shows-more").tap(); app.buttons["By group"].firstMatch.tap()
        XCTAssertTrue(el(app, "shelf-Evening").waitForExistence(timeout: 10))
        el(app, "shows-more").tap(); el(app, "shows-upcoming").tap()
        XCTAssertTrue(el(app, "upcoming-hint").waitForExistence(timeout: 10)); app.navigationBars.buttons.firstMatch.tap()
        el(app, "shows-more").tap(); el(app, "shows-quiet").tap()
        XCTAssertTrue(app.staticTexts["Letters from the Coast"].waitForExistence(timeout: 10)); app.navigationBars.buttons.firstMatch.tap()
        el(app, "shows-more").tap(); el(app, "shows-grid").tap()
        let cover = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'cover-show_'")).firstMatch
        XCTAssertTrue(cover.waitForExistence(timeout: 10)); cover.tap()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'episode-show_'")).element(boundBy: 1)
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.press(forDuration: 1.2)
        el(app, "episode-older-played").tap(); el(app, "older-played-yes").tap()
        XCTAssertTrue(app.images["Played"].firstMatch.waitForExistence(timeout: 10))
        #endif
    }

    /// 0.8: a colour for a part, the evening, the check page, the sounds after a year.
    func testLookAndCheck() {
        #if !os(macOS)
        let app = launch(["-open", "settings", "-page", "look"])
        XCTAssertTrue(el(app, "colour-notes-blue").waitForExistence(timeout: 30))
        el(app, "colour-notes-blue").tap()
        XCTAssertTrue(el(app, "colours-first").waitForExistence(timeout: 10))
        XCTAssertEqual(el(app, "colour-of-listen").label, "Green"); XCTAssertEqual(el(app, "colour-of-notes").label, "Blue")
        el(app, "colours-first").tap(); XCTAssertTrue(el(app, "colours-first").waitForNonExistence(timeout: 10))
        let evening = app.switches["look-evening"].firstMatch; if !evening.isHittable { app.swipeUp() }
        evening.switches.firstMatch.tap(); XCTAssertTrue(el(app, "look-evening-from").waitForExistence(timeout: 10))
        app.swipeUp(); XCTAssertTrue(el(app, "icon-Night").waitForExistence(timeout: 10))
        app.terminate()
        let check = launch(["-open", "settings", "-page", "check"])
        XCTAssertTrue(el(check, "check-fix-microphone").waitForExistence(timeout: 30)); XCTAssertTrue(el(check, "check-sum").exists)
        #endif
    }
}
