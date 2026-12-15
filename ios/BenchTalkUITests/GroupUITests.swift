import XCTest

/// Group chats against the demo team (reseed before running again). Maria
/// Lopez starts a named group with two families, posts in it, renames it,
/// takes someone out and leaves it; picking only a coach opens the private
/// thread; a channel shows what it's for.
final class GroupUITests: BenchTalkUITestCase {
    @MainActor private func openMessages() {
        let tab = app.tabBars.buttons["Messages"]
        for _ in 0..<5 where !tab.isSelected {
            clearPrompt()
            tab.tap()
            _ = app.staticTexts["Channels"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(tab.isSelected)
    }

    @MainActor private func newMessage() {
        let button = app.buttons["newMessage"]
        XCTAssertTrue(appears(button))
        clearPrompt()
        button.tap()
        XCTAssertTrue(appears(app.navigationBars["New message"]))
    }

    @MainActor private func pick(_ name: String) {
        let row = app.buttons.matching(NSPredicate(format: "identifier == 'person' AND label BEGINSWITH %@", name)).firstMatch
        for _ in 0..<5 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(appears(row))
        row.tap()
    }

    /// The people panel's section header, however iOS cases it
    @MainActor private func peopleCount(_ count: Int) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "\(count) people")).firstMatch
    }

    @MainActor func testStartRenameRemoveAndLeaveAGroup() {
        signIn("maria.lopez@example.com")
        openMessages()
        newMessage()
        pick("Lin Chen")
        pick("Jordan Kim")
        let name = app.textFields["groupName"]
        XCTAssertTrue(appears(name))
        name.tap()
        name.typeText("Field day crew")
        snapshot("30 New group")
        app.buttons["startConversation"].tap()

        XCTAssertTrue(appears(app.navigationBars.staticTexts["Field day crew"].firstMatch, timeout: 15))
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        XCTAssertTrue(appears(composer))
        composer.tap()
        composer.typeText("Who can bring the canopy?")
        app.buttons["sendMessage"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }
        XCTAssertTrue(appears(app.staticTexts["Who can bring the canopy?"]))

        // The people panel: Maria organizes it
        app.buttons["conversationPeople"].tap()
        XCTAssertTrue(appears(app.staticTexts["groupNameShown"]))
        XCTAssertTrue(appears(peopleCount(3)))
        snapshot("31 Group people")
        app.buttons["renameGroup"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(appears(field))
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2) + "Canopy crew")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(appears(app.staticTexts.matching(NSPredicate(format: "identifier == 'groupNameShown' AND label == 'Canopy crew'")).firstMatch))

        app.buttons["Remove Lin Chen"].tap()
        XCTAssertTrue(appears(app.alerts["Remove Lin Chen?"]))
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(appears(peopleCount(2)), "Lin is out")

        app.buttons["leaveConversation"].tap()
        XCTAssertTrue(appears(app.alerts["Leave this group?"]))
        app.alerts.buttons["Leave"].tap()

        // Back on the list, without it
        XCTAssertTrue(appears(app.buttons["newMessage"]))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Canopy crew'")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor func testOneCoachOpensThePrivateThread() {
        signIn("maria.lopez@example.com")
        openMessages()
        newMessage()
        pick("Sam Ortega")
        let start = app.buttons["startConversation"]
        XCTAssertTrue(appears(start))
        XCTAssertEqual(start.label, "Message Sam")
        start.tap()
        XCTAssertTrue(appears(app.navigationBars.staticTexts["Sam Ortega"].firstMatch, timeout: 15))
        XCTAssertFalse(app.buttons["conversationPeople"].exists, "A private thread has no people panel")
    }

    @MainActor func testAChannelSaysWhatItsFor() {
        signIn("maria.lopez@example.com")
        openMessages()
        let channel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '# tournament-weekend'")).firstMatch
        XCTAssertTrue(appears(channel))
        clearPrompt()
        channel.tap()
        app.buttons["conversationPeople"].tap()
        XCTAssertTrue(appears(app.staticTexts["Hotel, maps and schedule for the Winter Kickoff Cup"]))
        XCTAssertFalse(app.buttons["leaveConversation"].exists, "Everyone on the team reads it")
        snapshot("32 About a channel")
    }
}
