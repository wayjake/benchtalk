import XCTest

/// Settings and Delete account against the demo team (reseed before running
/// again: one test deletes Erin Brooks's account). Lin Chen renames, turns a
/// kind of notification off and finds it off after reopening, sees the
/// calendar links and Blocked people; Erin deletes her account.
final class SettingsUITests: BenchTalkUITestCase {
    @MainActor func testFamilyChangesSettings() {
        signIn("lin.chen@example.com")
        openSettings()
        snapshot("40 Settings")

        let name = app.textFields["nameField"]
        XCTAssertTrue(appears(name))
        XCTAssertEqual(name.value as? String, "Lin Chen")
        name.tap()
        name.press(forDuration: 1.2)
        let selectAll = app.menuItems["Select All"]
        if selectAll.waitForExistence(timeout: 2) { selectAll.tap() }
        name.typeText("Lin C. Chen")
        app.buttons["saveName"].tap()
        XCTAssertTrue(appears(app.staticTexts["Saved"].firstMatch))

        // Coach-only kinds aren't listed for a family
        XCTAssertFalse(app.switches["Players dropping out"].exists)
        let reactions = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Reactions'")).firstMatch
        XCTAssertTrue(appears(reactions))
        XCTAssertEqual(reactions.value as? String, "1")
        reactions.switches.firstMatch.exists ? reactions.switches.firstMatch.tap() : reactions.tap()
        XCTAssertTrue(appears(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Reactions' AND value == '0'")).firstMatch))
        let team = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Team announcements'")).firstMatch
        XCTAssertFalse(team.isEnabled, "Team announcements are always on")

        app.swipeUp()
        XCTAssertTrue(appears(app.links["Add to Apple Calendar"].firstMatch), "Opens Calendar's Subscribe sheet")
        XCTAssertTrue(app.links["Add to Google Calendar"].exists)
        XCTAssertTrue(app.buttons["Copy link"].exists)
        snapshot("41 Calendar")
        app.buttons["Blocked people"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Nobody blocked"].firstMatch))
        app.navigationBars.buttons.firstMatch.tap()

        // Saved on the server: closed and opened again, the switch is still off and the name kept
        app.buttons["Done"].firstMatch.tap()
        openSettings()
        XCTAssertTrue(appears(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Reactions' AND value == '0'")).firstMatch))
        XCTAssertEqual(app.textFields["nameField"].value as? String, "Lin C. Chen")
    }

    @MainActor func testFamilyDeletesTheirAccount() {
        signIn("erin.brooks@example.com")
        openSettings()
        app.swipeUp()
        let delete = app.buttons["deleteAccount"].firstMatch
        XCTAssertTrue(appears(delete))
        delete.tap()
        XCTAssertTrue(appears(app.staticTexts["Deleting your account"].firstMatch))
        snapshot("42 Delete account")
        app.buttons["deleteMyAccount"].tap()
        let confirm = app.buttons["Delete my account"].firstMatch
        XCTAssertTrue(appears(confirm, timeout: 5))
        snapshot("43 Confirm")
        // The dialog's button, not the screen's (which has the identifier)
        app.sheets.buttons["Delete my account"].exists ? app.sheets.buttons["Delete my account"].tap() : confirm.tap()
        XCTAssertTrue(appears(app.staticTexts["Your account is deleted. Thanks for using BenchTalk."].firstMatch, timeout: 15))
        snapshot("44 Deleted")
        app.buttons["OK"].tap()
        XCTAssertTrue(appears(app.buttons["Use a password"]), "Back at Sign in")
        XCTAssertFalse(app.tabBars.buttons["Messages"].exists)
    }
}
