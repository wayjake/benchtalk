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

    /// The coach home has Settings too, with the staff-only kinds, email
    /// switches, a new calendar link, and who takes over their team.
    @MainActor func testCoachSettings() {
        signIn("coach@demo.benchtalk.app", family: false)
        openSettings()
        let name = app.textFields["nameField"]
        XCTAssertTrue(appears(name))
        name.tap()
        name.typeText(" Jr")
        app.buttons["saveName"].tap()
        XCTAssertTrue(appears(app.staticTexts["Saved"].firstMatch))
        XCTAssertTrue(app.navigationBars["Settings"].exists, "Settings stays open after /me reloads")

        XCTAssertTrue(appears(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Players dropping out'")).firstMatch))
        let byEmail = app.switches["Venmo and Zelle payments to record by email"]
        for _ in 0..<4 where !byEmail.isHittable { app.swipeUp() }
        XCTAssertEqual(byEmail.value as? String, "1")
        byEmail.switches.firstMatch.exists ? byEmail.switches.firstMatch.tap() : byEmail.tap()
        XCTAssertTrue(appears(app.switches.matching(NSPredicate(format: "label == 'Venmo and Zelle payments to record by email' AND value == '0'")).firstMatch))
        snapshot("48 Coach notifications")

        for _ in 0..<4 where !app.buttons["Reset link"].isHittable { app.swipeUp() }
        app.buttons["Reset link"].tap()
        let makeNew = app.buttons["Make a new link"].firstMatch
        XCTAssertTrue(appears(makeNew, timeout: 5))
        makeNew.tap()
        XCTAssertTrue(appears(app.buttons["Reset link"].firstMatch))
        XCTAssertFalse(app.images["exclamationmark.circle"].exists, "No error banner")

        app.swipeUp()
        app.buttons["deleteAccount"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Riverside Rockets passes to Priya Nair."].firstMatch))
        snapshot("49 Coach delete account")
        app.navigationBars["Delete account"].buttons.firstMatch.tap()

        // Saved on the server: the email switch is still off after reopening
        app.navigationBars["Settings"].buttons["Done"].tap()
        openSettings()
        let again = app.switches["Venmo and Zelle payments to record by email"]
        for _ in 0..<4 where !again.isHittable { app.swipeUp() }
        XCTAssertEqual(again.value as? String, "0")
        XCTAssertEqual(app.textFields["nameField"].value as? String, "Sam Ortega Jr")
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
