import XCTest

/// Signs in for real against a dev server seeded with the demo team
/// (scripts/demo/seed.ts), with email not set up so the server returns
/// `devCode`. Point it at the server with TEST_RUNNER_BENCHTALK_API_BASE
/// (ios/README.md). Each step attaches a screenshot to the result.
final class SignInUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-resetState"]
        if let base = ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] {
            app.launchEnvironment["BENCHTALK_API_BASE"] = base
        }
        app.launch()
    }

    @MainActor private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// iOS offers to save the password after a sign-in; it covers the screen.
    @MainActor private func dismissSavePassword() {
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 3) {
            notNow.tap()
            _ = notNow.waitForNonExistence(timeout: 5)
        }
    }

    /// iOS's save-password prompt can arrive late, at any step, and swallow a tap: clear it first.
    @MainActor private func clearPrompt() {
        let notNow = app.buttons["Not Now"]
        if notNow.exists {
            notNow.tap()
            _ = notNow.waitForNonExistence(timeout: 5)
        }
    }

    @MainActor private func tap(_ element: XCUIElement) {
        clearPrompt()
        element.tap()
    }

    /// Waits for an element, clearing the save-password prompt if it turns up meanwhile.
    @MainActor private func appears(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            clearPrompt()
            if element.waitForExistence(timeout: 0.5) { return true }
        }
        return element.exists
    }

    @MainActor private func passWelcome() {
        launch()
        let start = app.buttons["Get started"]
        XCTAssertTrue(start.waitForExistence(timeout: 15), "No welcome: is the dev server running?")
        snapshot("01 Welcome")
        start.tap()
    }

    @MainActor func testCoachSignsInWithAPassword() {
        passWelcome()
        app.buttons["Use a password"].tap()
        let email = app.textFields["email"]
        email.tap()
        email.typeText("coach@demo.benchtalk.app")
        let password = app.secureTextFields["password"]
        password.tap()
        password.typeText("nope")
        snapshot("02 Password")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["That email and password don't match."].waitForExistence(timeout: 10))
        snapshot("03 Wrong password")

        password.tap()
        password.press(forDuration: 1.2)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        password.typeText(XCUIKeyboardKey.delete.rawValue)
        password.typeText("Testing123")
        app.buttons["submit"].tap()

        XCTAssertTrue(app.staticTexts["Hi, Sam"].waitForExistence(timeout: 10))
        dismissSavePassword()
        // A row reads as one button: "Riverside Rockets, U12 · 9v9 · Fall 2026 · Owner".
        let team = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Riverside Rockets'")).firstMatch
        XCTAssertTrue(team.exists)
        snapshot("04 Home, coach")

        team.tap()
        // iOS's save-password sheet can arrive late and swallow the tap
        if !app.staticTexts["On its way"].waitForExistence(timeout: 5) {
            dismissSavePassword()
            team.tap()
        }
        XCTAssertTrue(app.staticTexts["On its way"].waitForExistence(timeout: 5))
        snapshot("05 Team placeholder")
        dismissSavePassword()
        app.navigationBars.buttons.firstMatch.tap()

        let signOut = app.buttons["signOut"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        app.swipeUp()
        signOut.tap()
        XCTAssertTrue(app.staticTexts["Sign in"].waitForExistence(timeout: 10))
    }

    @MainActor func testParentSignsInWithACode() {
        passWelcome()
        let email = app.textFields["email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("jordan.kim@example.com")
        snapshot("06 Sign in, code")
        app.buttons["submit"].tap()

        XCTAssertTrue(app.staticTexts["Check your email"].waitForExistence(timeout: 10))
        let code = app.textFields["code"]
        code.typeText("000000")
        let codeError = NSPredicate(format: "label CONTAINS 'tries left' OR label CONTAINS 'expired' OR label CONTAINS 'match'")
        XCTAssertTrue(app.staticTexts.containing(codeError).firstMatch.waitForExistence(timeout: 10))
        snapshot("07 Wrong code")

        let dev = app.buttons["devCode"]
        XCTAssertTrue(dev.exists, "No devCode: start the dev server with RESEND_API_KEY empty")
        dev.tap()

        // A parent lands on the family side's Schedule tab
        XCTAssertTrue(app.staticTexts["Next game"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.tabBars.buttons["Schedule"].isSelected)
        snapshot("08 Schedule, family")
    }

    /// Maria Lopez answers for both kids on the next game, then takes the open
    /// snack job and gives it back, so the demo data ends as it started.
    @MainActor func testFamilyAnswersAndTakesAJob() {
        passWelcome()
        app.buttons["Use a password"].tap()
        let email = app.textFields["email"]
        email.tap()
        email.typeText("maria.lopez@example.com")
        let password = app.secureTextFields["password"]
        password.tap()
        password.typeText("Testing123")
        app.buttons["submit"].tap()

        XCTAssertTrue(app.staticTexts["Next game"].waitForExistence(timeout: 15))
        dismissSavePassword()
        snapshot("09 Schedule")

        // Answered on an earlier run: open the answers again
        let change = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Change the answer for Ava'")).firstMatch
        if change.exists { tap(change) }
        let avaGoing = app.buttons["Ava: Going"].firstMatch
        XCTAssertTrue(appears(avaGoing, timeout: 5))
        tap(avaGoing)
        snapshot("10a One answered")
        tap(app.buttons["Ruby: Maybe"].firstMatch)
        if app.buttons["Done"].exists { tap(app.buttons["Done"]) }
        XCTAssertTrue(appears(app.staticTexts["Ava is going"].firstMatch, timeout: 5))
        XCTAssertTrue(app.staticTexts["Ruby: maybe"].firstMatch.exists)
        snapshot("10 Answered")

        let take = app.buttons["I'll do halftime snacks"].firstMatch
        XCTAssertTrue(appears(take, timeout: 5), "The snack job should be open (reseed the demo team)")
        tap(take)
        let giveBack = app.buttons["Can't do halftime snacks"].firstMatch
        XCTAssertTrue(appears(giveBack))
        snapshot("11 Job taken")

        tap(giveBack)
        // The confirming dialog's own button: the rows' buttons are named after their job
        let confirm = app.buttons["Can't do it"].firstMatch
        XCTAssertTrue(appears(confirm, timeout: 5))
        snapshot("12 Give back")
        tap(confirm)
        XCTAssertTrue(appears(app.buttons["I'll do halftime snacks"].firstMatch))

        // Later events, on white cards
        clearPrompt()
        app.swipeUp()
        app.swipeUp()
        dismissSavePassword()
        snapshot("13 Later events")
    }
}
