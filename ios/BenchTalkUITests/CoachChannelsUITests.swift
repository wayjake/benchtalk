import XCTest

/// Staff make and manage a channel against the demo team: a new 'families'
/// channel with Maria's family, renamed, archived and brought back. It makes a
/// fresh channel each run (names must be unique), so it touches nothing seeded.
final class CoachChannelsUITests: BenchTalkUITestCase {
    @MainActor func testMakeEditArchiveAChannel() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        clearPrompt()
        app.tabBars.buttons["Messages"].tap()

        // New channel: a name, staff and some families, Maria's family picked
        let newChannel = app.buttons["newChannel"]
        XCTAssertTrue(appears(newChannel, timeout: 15))
        newChannel.tap()
        let name = "carpool-\(Int(Date().timeIntervalSince1970) % 100_000)"
        let nameField = app.textFields["channelName"]
        XCTAssertTrue(appears(nameField, timeout: 15))
        nameField.tap()
        nameField.typeText(name)
        app.buttons["audience-families"].tap()
        let pick = app.buttons["pickPeople"]
        for _ in 0..<4 where !(pick.exists && pick.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(pick))
        pick.tap()
        let maria = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maria'")).firstMatch
        XCTAssertTrue(appears(maria))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Priya'")).firstMatch.exists, "A 'families' channel picks families only")
        maria.tap()
        app.buttons["confirmAdd"].tap()
        XCTAssertTrue(appears(app.staticTexts["Maria Lopez"]), "Picked, shown on the form")
        snapshot("85 New channel")
        app.buttons["createChannel"].tap()

        // It opens; its About sheet shows who's in it and what staff can do
        let about = app.buttons["conversationPeople"]
        XCTAssertTrue(appears(about, timeout: 15))
        about.tap()
        XCTAssertTrue(appears(app.staticTexts["# \(name)"]))
        XCTAssertTrue(app.staticTexts["Staff and 1 family"].exists)
        XCTAssertTrue(app.buttons["Remove Maria Lopez"].exists)

        // Edit: a new name, and only staff post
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
        XCTAssertFalse(app.buttons["Remove Maria Lopez"].exists, "Archived: read only")
        XCTAssertFalse(app.buttons["editChannel"].exists)
        app.buttons["Done"].tap()

        // Back on the list it's under Archived; open it and bring it back
        app.navigationBars.buttons.firstMatch.tap()
        let archived = app.buttons.matching(NSPredicate(format: "identifier == 'archivedChannel' AND label CONTAINS %@", "\(name)-x")).firstMatch
        for _ in 0..<5 where !(archived.exists && archived.isHittable) { app.swipeUp() }
        XCTAssertTrue(appears(archived, timeout: 15))
        archived.tap()
        XCTAssertTrue(appears(about, timeout: 15))
        about.tap()
        let unarchive = app.buttons["unarchiveChannel"]
        XCTAssertTrue(appears(unarchive))
        unarchive.tap()
        XCTAssertTrue(appears(app.buttons["editChannel"], timeout: 15), "Back: staff can change it again")
    }
}
