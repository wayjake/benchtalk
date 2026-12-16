import XCTest

/// Staff make and manage a channel against the demo team: a new 'families'
/// channel with Emma's family (not on the app, so no family test sees it),
/// renamed, archived and brought back. It makes a fresh channel each run (names
/// must be unique), so it touches nothing seeded.
final class CoachChannelsUITests: BenchTalkUITestCase {
    @MainActor func testMakeEditArchiveAChannel() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        clearPrompt()
        app.tabBars.buttons["Messages"].tap()

        let name = "carpool-\(Int(Date().timeIntervalSince1970) % 100_000)"
        makeChannel(name)
        editAndArchive(name)

        // Back on the list it's under Archived; open it and bring it back
        app.navigationBars.buttons.firstMatch.tap()
        let archived = app.buttons.matching(NSPredicate(format: "identifier == 'archivedChannel' AND label CONTAINS %@", "\(name)-x")).firstMatch
        for _ in 0..<5 where !(archived.exists && archived.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(archived, timeout: 15))
        archived.tap()
        let about = app.buttons["conversationPeople"]
        XCTAssertTrue(appears(about, timeout: 15))
        about.tap()
        let unarchive = app.buttons["unarchiveChannel"]
        XCTAssertTrue(appears(unarchive))
        unarchive.tap()
        XCTAssertTrue(appears(app.buttons["editChannel"], timeout: 15), "Back: staff can change it again")
        app.buttons["Done"].tap()
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        XCTAssertTrue(appears(composer, timeout: 15), "And post in it")
    }

    /// New channel: a name, staff and some families, Emma's family picked
    @MainActor private func makeChannel(_ name: String) {
        let newChannel = app.buttons["newChannel"]
        XCTAssertTrue(appears(newChannel, timeout: 15))
        newChannel.tap()
        let nameField = app.textFields["channelName"]
        XCTAssertTrue(appears(nameField, timeout: 15))
        nameField.tap()
        nameField.typeText(name)
        app.buttons["audience-families"].tap()
        let pick = app.buttons["pickPeople"]
        for _ in 0..<4 where !(pick.exists && pick.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(pick))
        pick.tap()
        let johan = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Johan'")).firstMatch
        XCTAssertTrue(appears(johan))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priya'")).firstMatch.exists, "A 'families' channel picks families only")
        johan.tap()
        app.buttons["confirmAdd"].tap()
        // The pick shows on the form below the fold; the About sheet checks it once the channel is made
        snapshot("85 New channel")
        app.buttons["createChannel"].tap()
    }

    /// Its About sheet: who's in it, Edit (a new name, only staff post), then Archive
    @MainActor private func editAndArchive(_ name: String) {
        let about = app.buttons["conversationPeople"]
        XCTAssertTrue(appears(about, timeout: 15))
        about.tap()
        XCTAssertTrue(appears(app.staticTexts["# \(name)"]))
        XCTAssertTrue(app.staticTexts["Staff and 1 family"].exists)
        XCTAssertTrue(app.buttons["Remove Johan Lindqvist"].exists)

        app.buttons["editChannel"].tap()
        let editName = app.textFields["channelName"]
        XCTAssertTrue(appears(editName))
        editName.tap()
        editName.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count + 2) + name + "-x")
        let staffOnly = app.switches["staffOnlyPosts"]
        for _ in 0..<4 where !(staffOnly.exists && staffOnly.isHittable) { app.swipeUp() }
        staffOnly.switches.firstMatch.tap()
        app.buttons["saveChannel"].tap()
        XCTAssertTrue(appears(app.staticTexts["# \(name)-x"], timeout: 15))
        XCTAssertTrue(app.staticTexts["Only staff post. Everyone else can react and reply in a thread."].exists)
        snapshot("86 Channel as staff")

        // Archive: read only, nobody to remove, Unarchive offered
        app.buttons["archiveChannel"].tap()
        let confirm = app.alerts.buttons["Archive"]
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(appears(app.buttons["unarchiveChannel"], timeout: 15))
        XCTAssertFalse(app.buttons["Remove Johan Lindqvist"].exists, "Archived: read only")
        XCTAssertFalse(app.buttons["editChannel"].exists)
        app.buttons["Done"].tap()
        // The open thread catches up: read only, no composer
        XCTAssertTrue(appears(app.staticTexts["This channel is archived."], timeout: 15))
        XCTAssertFalse(app.textViews["composer"].exists || app.textFields["composer"].exists)
    }
}
