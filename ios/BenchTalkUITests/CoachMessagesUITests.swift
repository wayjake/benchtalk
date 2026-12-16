import XCTest

/// The coach's Messages tab against the demo team. It never opens Jordan's
/// thread with Sam (CoachUITests expects it unread on Home), and writes only
/// in a private thread it starts with Emma's family, who aren't on the app.
final class CoachMessagesUITests: BenchTalkUITestCase {
    @MainActor func testInboxNewThreadAndMarkUnread() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        clearPrompt()
        app.tabBars.buttons["Messages"].tap()

        // The team chat and channels, then Sam's own threads
        let teamChat = app.buttons.matching(NSPredicate(format: "identifier == 'conversation' AND label BEGINSWITH 'Team chat'")).firstMatch
        XCTAssertTrue(appears(teamChat, timeout: 15))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'conversation' AND label BEGINSWITH 'Jordan Kim'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Channels"].exists)
        snapshot("77 Coach messages")

        // New message: one family not on the app opens Sam's private thread with them
        app.buttons["newMessage"].tap()
        let emma = app.buttons.matching(NSPredicate(format: "identifier == 'person' AND label CONTAINS 'Emma'")).firstMatch
        for _ in 0..<5 where !emma.isHittable { app.swipeUp() }
        XCTAssertTrue(appears(emma))
        emma.tap()
        XCTAssertFalse(app.textFields["groupName"].exists, "One family is a private thread, not a group")
        app.buttons["startConversation"].tap()

        let markUnread = app.buttons["markUnread"]
        XCTAssertTrue(appears(markUnread, timeout: 15))
        XCTAssertFalse(app.buttons["conversationPeople"].exists, "A private thread has no people panel")
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        XCTAssertTrue(appears(composer))
        // With email set up on the server, the Email switch starts on: Emma's family isn't on the app
        let emailToggle = app.switches["emailToggle"]
        let emailing = emailToggle.waitForExistence(timeout: 3)
        if emailing { XCTAssertEqual(emailToggle.value as? String, "1") }
        composer.tap()
        composer.typeText("Hi! Does Emma need cleats for Saturday?")
        app.buttons["sendMessage"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }
        XCTAssertTrue(appears(app.staticTexts["Hi! Does Emma need cleats for Saturday?"]))
        if emailing {
            // A test server's email always fails: the message says so, with Try again
            let again = app.buttons["emailAgain"]
            XCTAssertTrue(appears(again, timeout: 10))
            again.tap()
            XCTAssertTrue(appears(app.buttons["emailAgain"]), "Still failing, still offered")
        }
        snapshot("78 Coach private thread")

        // Mark unread: back to the list, and the thread counts as unread
        markUnread.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier == 'conversation' AND label CONTAINS 'Does Emma need cleats'")).firstMatch
        XCTAssertTrue(appears(row, timeout: 15))
        XCTAssertTrue(row.label.contains("1 unread"), "Marked unread: \(row.label)")
        XCTAssertTrue(row.label.contains("By email"), "Emma's family isn't on the app: \(row.label)")
    }
}
