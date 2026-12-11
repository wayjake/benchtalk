import XCTest

/// A family's invite link (/join/<code>) opening the app, against a dev server
/// seeded with the demo team (scripts/demo/seed.ts; reseed before running again)
/// and Resend blanked, so the sign-in code comes back to the app (ios/README.md).
/// The link arrives through -openLink, the way a tap in Mail hands the app a
/// Universal Link; whether iOS hands it over at all is down to the association
/// file, which only a TestFlight build against www.benchtalk.app can show.
final class InviteUITests: BenchTalkUITestCase {
    private let link = "https://www.benchtalk.app/join/demo0invite1"

    /// Signed in as another family on a youth team: the kids would join that account, and it says so.
    @MainActor func testSignedInAsSomeoneElseIsWarned() {
        // Signed in first, then the link opens the app from cold
        signIn("jordan.kim@example.com")
        app.terminate()
        app.launchArguments = ["-openLink", link]
        app.launch()
        let title = app.staticTexts["inviteTitle"]
        XCTAssertTrue(appears(title), "The invite should open over the app once signed in")
        XCTAssertEqual(title.label, "Join as Isla's family")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'will be added to that account'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["joinTeam"].exists)
        snapshot("40 Invite, signed in as someone else")
        app.buttons["closeInvite"].tap()
        XCTAssertFalse(title.waitForExistence(timeout: 2))
    }

    /// Signed out: the code goes to the invited email, and signing in joins the team.
    @MainActor func testSignedOutJoinsWithTheEmailedCode() {
        app = XCUIApplication()
        app.launchArguments = ["-resetState", "-openLink", link]
        if let base = ProcessInfo.processInfo.environment["BENCHTALK_API_BASE"] {
            app.launchEnvironment["BENCHTALK_API_BASE"] = base
        }
        app.launch()

        let title = app.staticTexts["inviteTitle"]
        XCTAssertTrue(appears(title, timeout: 15), "The invite should open over the welcome (reseed the demo team)")
        XCTAssertEqual(title.label, "Join as Isla's family")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'kate.murphy@example.com'")).firstMatch.exists)
        snapshot("41 Invite, signed out")

        app.buttons["inviteSendCode"].tap()
        let devCode = app.buttons["devCode"]
        XCTAssertTrue(appears(devCode), "The dev server's code should show (blank RESEND_API_KEY)")
        devCode.tap()

        let done = app.buttons["inviteDone"]
        XCTAssertTrue(appears(done, timeout: 15), "Signing in should join the team")
        snapshot("42 Joined")
        done.tap()
        clearPrompt()
        XCTAssertTrue(appears(app.tabBars.buttons["Messages"], timeout: 10), "Kate is a family on the app now")
        snapshot("43 Family home")
    }
}
