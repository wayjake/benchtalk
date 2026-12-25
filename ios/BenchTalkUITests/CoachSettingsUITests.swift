import XCTest

/// A team's Settings (settings.team, settings.staff) against the demo team, as
/// Sam, its owner. Each test puts back what it changed, since other tests use
/// the same staff: the team number and games' arrival time, Priya's role, an
/// invite (revoked), Remove (asked, then kept), and Archive then Unarchive.
final class CoachSettingsUITests: BenchTalkUITestCase {
    @MainActor private func onScreen(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return !frame.isEmpty && frame.minY > 80 && frame.maxY < app.frame.maxY - 120
    }

    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<16 where !onScreen(element) {
            // The save-password prompt can arrive late and block swipes
            clearPrompt()
            app.swipeUp(velocity: .slow)
        }
        return onScreen(element)
    }

    /// An item in the menu that's open, not a button with the same words on the page (the invite's role picker)
    @MainActor private func menuItem(_ label: String) -> XCUIElement {
        app.collectionViews.buttons[label].firstMatch
    }

    /// Opens a menu and taps one of its items, again if the save-password prompt swallowed the tap
    @MainActor private func choose(_ item: String, from menu: XCUIElement) {
        let target = menuItem(item)
        for _ in 0..<3 where !target.exists {
            clearPrompt()
            menu.tap()
            _ = target.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(target.exists, "\(item) in the menu")
        target.tap()
    }

    @MainActor private func starting(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// The Team tab, then Team settings (the save-password prompt can swallow the first taps)
    @MainActor private func openTeamSettings() {
        signIn("coach@demo.benchtalk.app", family: false)
        let tab = app.tabBars.buttons["Team"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        let row = app.buttons["teamSettings"]
        let name = app.textFields["teamName"]
        for _ in 0..<3 where !name.exists {
            clearPrompt()
            tab.tap()
            if appears(row, timeout: 8) { row.tap() }
            _ = appears(name, timeout: 10)
        }
        XCTAssertTrue(name.exists)
    }

    @MainActor private func pickArrival(_ label: String) {
        let games = app.buttons["arriveGames"]
        XCTAssertTrue(scrollTo(games))
        choose(label, from: games)
    }

    @MainActor func testTheTeamsDetailsAndArrivalTimes() {
        openTeamSettings()
        snapshot("99i Team settings")
        let number = app.textFields["teamNumber"]
        let save = app.buttons["saveDetails"]
        XCTAssertFalse(save.isEnabled, "Nothing to save yet")
        // Add to the end of the team number, save, then take it off again
        clearPrompt()
        number.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        number.typeText(" B")
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(appears(app.staticTexts["Team details saved"], timeout: 15))
        XCTAssertEqual(number.value as? String, "G12-07 B")
        number.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        number.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        save.tap()
        XCTAssertTrue(appears(app.staticTexts["Team details saved"], timeout: 15))
        XCTAssertEqual(number.value as? String, "G12-07")

        // Games from 45 minutes early to an hour, then back
        pickArrival("1 hr early")
        let saveArrival = app.buttons["saveArrival"]
        XCTAssertTrue(scrollTo(saveArrival))
        saveArrival.tap()
        XCTAssertTrue(appears(app.staticTexts["Arrival times saved"], timeout: 15))
        pickArrival("45 min early")
        XCTAssertTrue(scrollTo(saveArrival))
        saveArrival.tap()
        XCTAssertTrue(appears(app.staticTexts["Arrival times saved"], timeout: 15))
        XCTAssertFalse(saveArrival.isEnabled)

        // The team has players, so its kind can't change
        XCTAssertTrue(scrollTo(starting("Switching a team that has players")))
    }

    @MainActor func testTheStaffInvitesAndArchive() {
        openTeamSettings()
        // Priya to team manager and back
        let priya = app.buttons["role-Priya Nair"]
        XCTAssertTrue(scrollTo(priya))
        snapshot("99j Team staff")
        choose("Team manager", from: priya)
        XCTAssertTrue(appears(app.staticTexts["Priya Nair is now team manager"], timeout: 15))
        choose("Assistant coach", from: priya)
        XCTAssertTrue(appears(app.staticTexts["Priya Nair is now assistant coach"], timeout: 15))

        // Remove asks first; keep her
        choose("Remove from staff", from: priya)
        let confirmRemove = app.buttons["confirmRemoveStaff"].firstMatch
        XCTAssertTrue(appears(confirmRemove))
        // iOS 26 shows the dialog's cancel as a tap outside it
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
        XCTAssertTrue(confirmRemove.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["role-Priya Nair"].exists, "She's still on the staff")

        // Invite someone: without email set up locally, the link is there to share
        let email = app.textFields["inviteEmail"]
        XCTAssertTrue(scrollTo(email))
        email.tap()
        email.typeText("newcoach@example.com")
        app.segmentedControls.buttons["Assistant coach"].tap()
        app.buttons["sendInvite"].tap()
        XCTAssertTrue(appears(starting("Invite created for newcoach@example.com"), timeout: 20))
        XCTAssertTrue(app.buttons["copyInviteLink"].exists)
        snapshot("99k Staff invite")

        // It's pending now; revoke it
        let pending = app.buttons["invite-newcoach@example.com"]
        XCTAssertTrue(scrollTo(pending))
        choose("Revoke invite", from: pending)
        app.buttons["confirmRevoke"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Invite revoked"], timeout: 15))
        XCTAssertFalse(pending.exists)

        // Archive asks first, then Unarchive puts it back
        let archive = app.buttons["archiveTeam"]
        XCTAssertTrue(scrollTo(archive))
        archive.tap()
        app.buttons["confirmArchive"].firstMatch.tap()
        XCTAssertTrue(appears(starting("Archived."), timeout: 15))
        let unarchive = app.buttons["unarchiveTeam"]
        XCTAssertTrue(scrollTo(unarchive))
        unarchive.tap()
        XCTAssertTrue(appears(app.staticTexts["Back in your team list and switcher."], timeout: 15))
    }
}
