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
        XCTAssertTrue(app.staticTexts["On its way"].waitForExistence(timeout: 5))
        snapshot("05 Team placeholder")
        app.navigationBars.buttons.firstMatch.tap()

        app.swipeUp()
        app.buttons["signOut"].tap()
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

        XCTAssertTrue(app.staticTexts["Hi, Jordan"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mia Kim'")).firstMatch.exists)
        snapshot("08 Home, family")
    }
}
