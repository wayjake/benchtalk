import XCTest

/// The family Messages loop against a dev server seeded with the demo team
/// (scripts/demo/seed.ts; reseed before running again). Jordan Kim opens the
/// team chat, says Got it to the coach's announcement, agrees to the terms
/// and sends a message, then opens a thread of replies. Point it at the
/// server with TEST_RUNNER_BENCHTALK_API_BASE (ios/README.md).
final class MessagesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// iOS's save-password prompt can arrive late, at any step, and swallow a tap: clear it first.
    @MainActor private func clearPrompt() {
        let notNow = app.buttons["Not Now"]
        if notNow.exists {
            notNow.tap()
            _ = notNow.waitForNonExistence(timeout: 5)
        }
    }

    @MainActor private func appears(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            clearPrompt()
            if element.waitForExistence(timeout: 0.5) { return true }
        }
        return element.exists
    }

    @MainActor private func signIn(_ email: String) {
        app = XCUIApplication()
        app.launchArguments = ["-resetState"]
        if let base = ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] {
            app.launchEnvironment["BENCHTALK_API_BASE"] = base
        }
        app.launch()
        let start = app.buttons["Get started"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "No welcome: is the dev server running?")
        start.tap()
        let usePassword = app.buttons["Use a password"]
        XCTAssertTrue(usePassword.waitForExistence(timeout: 5))
        usePassword.tap()
        let password = app.secureTextFields["password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        let field = app.textFields["email"]
        field.tap()
        field.typeText(email)
        password.tap()
        password.typeText("Testing123")
        app.buttons["submit"].tap()
        XCTAssertTrue(appears(app.tabBars.buttons["Messages"], timeout: 15))
    }

    /// The Messages tab. iOS's save-password prompt can arrive late and swallow the tap.
    @MainActor private func openMessages() {
        let tab = app.tabBars.buttons["Messages"]
        for _ in 0..<5 where !tab.isSelected {
            clearPrompt()
            tab.tap()
            _ = app.staticTexts["Channels"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(tab.isSelected)
    }

    @MainActor func testFamilyReadsSaysGotItAndSends() {
        signIn("jordan.kim@example.com")
        openMessages()

        let teamChat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Team chat'")).firstMatch
        XCTAssertTrue(appears(teamChat), "The team chat should be listed")
        XCTAssertTrue(app.staticTexts["Channels"].exists)
        XCTAssertTrue(app.staticTexts["Direct messages"].exists)
        snapshot("20 Messages")

        clearPrompt()
        teamChat.tap()
        let gotIt = app.buttons["Got it"].firstMatch
        XCTAssertTrue(appears(gotIt), "The announcement asks for Got it (reseed the demo team)")
        snapshot("21 Team chat")

        gotIt.tap()
        XCTAssertTrue(appears(app.staticTexts["You said Got it"].firstMatch))
        snapshot("22 Got it")

        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        XCTAssertTrue(appears(composer))
        composer.tap()
        composer.typeText("See you Saturday!")
        app.buttons["sendMessage"].tap()

        // First post: the terms come first
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) {
            snapshot("23 Terms")
            agree.tap()
        }
        XCTAssertTrue(appears(app.staticTexts["See you Saturday!"].firstMatch))
        XCTAssertFalse(app.staticTexts["Sending…"].exists)
        snapshot("24 Sent")

        // The thread under the coach's first message
        app.swipeDown()
        let replies = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '2 replies'")).firstMatch
        if !replies.exists { app.swipeDown() }
        XCTAssertTrue(appears(replies, timeout: 5))
        replies.tap()
        XCTAssertTrue(appears(app.staticTexts["Replies"].firstMatch))
        snapshot("25 Replies")
    }

    /// A channel only staff post in shows why there's no box; a message can
    /// be reported, and its sender offered for blocking (both stores require it).
    @MainActor func testChannelAndReport() {
        signIn("jordan.kim@example.com")
        openMessages()

        let channel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '# tournament-weekend'")).firstMatch
        XCTAssertTrue(appears(channel))
        clearPrompt()
        channel.tap()
        XCTAssertTrue(appears(app.staticTexts["Only staff post here. You can react and reply in a thread."].firstMatch))
        snapshot("26 Staff-only channel")
        app.navigationBars.buttons.firstMatch.tap()

        let teamChat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Team chat'")).firstMatch
        XCTAssertTrue(appears(teamChat))
        teamChat.tap()
        let question = app.staticTexts["Can someone share the field map for Oak Valley?"].firstMatch
        XCTAssertTrue(appears(question))
        question.press(forDuration: 1.0)
        let report = app.buttons["Report"].firstMatch
        XCTAssertTrue(appears(report, timeout: 5))
        snapshot("27 Message menu")
        report.tap()
        let spam = app.buttons["Spam or a scam"].firstMatch
        XCTAssertTrue(appears(spam, timeout: 5))
        snapshot("28 Report reasons")
        spam.tap()
        XCTAssertTrue(appears(app.staticTexts["Reported"].firstMatch))
        XCTAssertTrue(app.buttons["Block Carlos"].exists)
        snapshot("29 Reported, offer to block")

        // Blocking hides their messages
        app.buttons["Block Carlos"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10), "A blocked person's messages are hidden")
        snapshot("30 Blocked")

        // Unblock from the account menu, and they come back
        app.navigationBars.buttons.firstMatch.tap()
        let menu = app.buttons["Menu"]
        XCTAssertTrue(appears(menu))
        menu.tap()
        let blockedPeople = app.buttons["Blocked people"]
        XCTAssertTrue(appears(blockedPeople, timeout: 5))
        blockedPeople.tap()
        let unblock = app.buttons["Unblock"].firstMatch
        XCTAssertTrue(appears(unblock))
        XCTAssertTrue(app.staticTexts["Carlos Rivera"].exists)
        snapshot("31 Blocked people")
        unblock.tap()
        XCTAssertTrue(unblock.waitForNonExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(appears(teamChat))
        teamChat.tap()
        XCTAssertTrue(appears(question), "Unblocked, their messages show again")

        // A reaction from the menu shows as a chip
        question.press(forDuration: 1.0)
        let thumbs = app.buttons["👍"].firstMatch
        XCTAssertTrue(appears(thumbs, timeout: 5))
        thumbs.tap()
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '👍 1'")).firstMatch
        XCTAssertTrue(appears(chip), "The reaction shows under the message")
        snapshot("32 Reacted")

        // Your own message can be deleted in a private thread (not in the team chat, as on the web)
        app.navigationBars.buttons.firstMatch.tap()
        let coach = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sam Ortega'")).firstMatch
        XCTAssertTrue(appears(coach))
        coach.tap()
        let composer = app.textViews["composer"].exists ? app.textViews["composer"] : app.textFields["composer"]
        composer.tap()
        composer.typeText("Wrong thread, sorry")
        app.buttons["sendMessage"].tap()
        let agree = app.buttons["agreeTerms"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }
        let mine = app.staticTexts["Wrong thread, sorry"].firstMatch
        XCTAssertTrue(appears(mine))
        XCTAssertTrue(app.staticTexts["Sending…"].waitForNonExistence(timeout: 10))
        mine.press(forDuration: 1.0)
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(appears(delete, timeout: 5))
        delete.tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(appears(confirm, timeout: 5))
        confirm.tap()
        // With no replies under it, it's gone (a placeholder stays only for replies)
        XCTAssertTrue(mine.waitForNonExistence(timeout: 10))
        snapshot("33 Deleted")
    }
}
