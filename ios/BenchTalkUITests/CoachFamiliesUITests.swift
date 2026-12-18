import XCTest

/// Families (roster.families) against the demo team, as Sam. The seeded
/// families are only read; the add, edit and remove test makes its own player
/// and family and takes both away again. Invites from the test server are
/// link-only (it has no email keys), so nothing is sent.
final class CoachFamiliesUITests: BenchTalkUITestCase {
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<10 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(appears(field))
        field.tap()
        field.typeText(text)
    }

    @MainActor private func openTeamRow(_ id: String) {
        let teamTab = app.tabBars.buttons["Team"]
        XCTAssertTrue(teamTab.waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until the row shows
        let row = app.buttons[id]
        for _ in 0..<3 where !row.exists {
            clearPrompt()
            teamTab.tap()
            _ = appears(row, timeout: 8)
        }
        row.tap()
    }

    @MainActor private func backToTeam() {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        for _ in 0..<3 where !app.buttons["teamRoster"].exists && back.exists {
            back.tap()
        }
    }

    @MainActor func testAFamilysPageAndMessagingThem() {
        signIn("coach@demo.benchtalk.app", family: false)
        openTeamRow("teamFamilies")
        let lopez = app.buttons["household-Ava Lopez & Ruby Lopez"]
        XCTAssertTrue(appears(lopez, timeout: 15))
        XCTAssertTrue(appears(app.buttons["role-maria.lopez@example.com"]), "The owner can give a parent on the app a team role")
        snapshot("94 Families")
        // A pending invite: Resend and its link to share
        let resend = app.buttons["invite-johan.l@example.com"]
        XCTAssertTrue(scrollTo(resend))
        XCTAssertTrue(app.descendants(matching: .any)["shareInvite-johan.l@example.com"].exists)
        snapshot("94b Pending invite")
        for _ in 0..<10 where !lopez.isHittable { app.swipeDown() }

        lopez.tap()
        let summary = app.descendants(matching: .any)["familySummary"]
        XCTAssertTrue(appears(summary, timeout: 15))
        XCTAssertTrue(summary.label.contains("On the app"), summary.label)
        XCTAssertTrue(appears(app.buttons["familyNotes"]))
        snapshot("95 A family")

        // Message opens the private thread on the Messages tab
        app.buttons["messageFamily"].tap()
        XCTAssertTrue(appears(app.descendants(matching: .any)["composer"], timeout: 15))
        XCTAssertTrue(app.tabBars.buttons["Messages"].isSelected)
    }

    @MainActor func testANewGuestsFamilyFromTheRoster() {
        signIn("coach@demo.benchtalk.app", family: false)
        openTeamRow("teamRoster")
        let add = app.buttons["addPlayer"]
        XCTAssertTrue(appears(add, timeout: 15))
        add.tap()
        type("Test Guest", into: app.textFields["playerName"])
        let guest = app.switches["playerGuest"]
        XCTAssertTrue(scrollTo(guest))
        guest.switches.firstMatch.tap()
        app.buttons["savePlayer"].tap()

        // A new youth guest: the Roster offers to add their family, here in the app
        let addFamily = app.buttons["Add their family"]
        XCTAssertTrue(appears(addFamily, timeout: 15))
        addFamily.tap()
        XCTAssertTrue(appears(app.textFields["guardianName-0"], timeout: 15))
        let picked = app.buttons["familyPlayer-Test Guest"]
        XCTAssertTrue(scrollTo(picked))
        XCTAssertTrue(picked.isSelected, "Started from the new guest")
        app.buttons["Cancel"].tap()

        let row = app.buttons.matching(NSPredicate(format: "identifier == 'player-Test Guest'")).firstMatch
        XCTAssertTrue(scrollTo(row))
        row.tap()
        let removePlayer = app.buttons["removePlayer"]
        XCTAssertTrue(scrollTo(removePlayer))
        removePlayer.tap()
        let confirm = app.buttons.matching(identifier: "confirmRemovePlayer").firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 15))
    }

    @MainActor func testAddEditAndRemoveAFamily() {
        signIn("coach@demo.benchtalk.app", family: false)

        // A player of our own, so no seeded family changes
        openTeamRow("teamRoster")
        let add = app.buttons["addPlayer"]
        XCTAssertTrue(appears(add, timeout: 15))
        add.tap()
        type("Test Kid", into: app.textFields["playerName"])
        app.buttons["savePlayer"].tap()
        XCTAssertTrue(scrollTo(app.buttons["player-Test Kid"]))
        backToTeam()

        // They have no family yet: Add family for them, then Save and invite
        openTeamRow("teamFamilies")
        let forKid = app.buttons["addFamilyFor-Test Kid"]
        XCTAssertTrue(scrollTo(forKid))
        forKid.tap()
        type("Test Parent", into: app.textFields["guardianName-0"])
        type("test.parent@example.com", into: app.textFields["guardianEmail-0"])
        let picked = app.buttons["familyPlayer-Test Kid"]
        XCTAssertTrue(scrollTo(picked))
        XCTAssertTrue(picked.isSelected, "Started from the player")
        snapshot("96 Add family")
        let saveInvite = app.buttons["saveInviteFamily"]
        XCTAssertTrue(scrollTo(saveInvite))
        saveInvite.tap()

        let banner = app.descendants(matching: .any)["familiesBanner"]
        XCTAssertTrue(appears(banner, timeout: 15))
        XCTAssertTrue(banner.label.contains("invite"), banner.label)
        app.swipeDown()
        let household = app.buttons["household-Test Kid"]
        XCTAssertTrue(scrollTo(household))
        XCTAssertTrue(app.descendants(matching: .any)["shareInvite-test.parent@example.com"].exists, "The link can be shared")

        // Edit from the family's page: a phone number
        household.tap()
        let edit = app.buttons["editFamily"]
        XCTAssertTrue(appears(edit, timeout: 15))
        edit.tap()
        let name = app.textFields["guardianName-0"]
        XCTAssertTrue(appears(name, timeout: 15))
        XCTAssertEqual(name.value as? String, "Test Parent")
        type("5550100", into: app.textFields["guardianPhone-0"])
        app.buttons["saveFamily"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 15))

        // Remove family, asked first: back to the list, and the player is missing a family again
        edit.tap()
        let remove = app.buttons["removeFamily"]
        XCTAssertTrue(scrollTo(remove))
        remove.tap()
        let confirm = app.buttons.matching(identifier: "confirmRemoveFamily").firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(appears(app.buttons["addFamilyFor-Test Kid"], timeout: 15) || scrollTo(app.buttons["addFamilyFor-Test Kid"]))
        XCTAssertFalse(app.buttons["household-Test Kid"].exists)

        // And the player goes too
        backToTeam()
        openTeamRow("teamRoster")
        let kid = app.buttons["player-Test Kid"]
        XCTAssertTrue(scrollTo(kid))
        kid.tap()
        let removePlayer = app.buttons["removePlayer"]
        XCTAssertTrue(scrollTo(removePlayer))
        removePlayer.tap()
        let confirmPlayer = app.buttons.matching(identifier: "confirmRemovePlayer").firstMatch
        XCTAssertTrue(appears(confirmPlayer))
        confirmPlayer.tap()
        XCTAssertTrue(app.buttons["player-Test Kid"].waitForNonExistence(timeout: 15))
    }
}
