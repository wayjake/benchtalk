import XCTest

/// The Roster (roster.players) against the demo team, as Sam. It adds its own
/// player, edits them, makes them a guest, ends the guest's time and removes
/// them, so the seeded players (which other tests look for by name, and which
/// have money history) are only read. Photos aren't uploaded here: that goes
/// to the real file host.
final class CoachRosterUITests: BenchTalkUITestCase {
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(appears(field))
        field.tap()
        field.typeText(text)
    }

    @MainActor private func openRoster() {
        signIn("coach@demo.benchtalk.app", family: false)
        let teamTab = app.tabBars.buttons["Team"]
        XCTAssertTrue(teamTab.waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until the row shows
        let row = app.buttons["teamRoster"]
        for _ in 0..<3 where !row.exists {
            clearPrompt()
            teamTab.tap()
            _ = appears(row, timeout: 8)
        }
        row.tap()
        XCTAssertTrue(appears(app.buttons["player-Mia Kim"], timeout: 15))
    }

    @MainActor func testAddEditGuestAndRemoveAPlayer() {
        openRoster()
        // The seed's positions and coach's note show on Mia's row
        let mia = app.buttons["player-Mia Kim"]
        XCTAssertTrue(mia.label.contains("CF"), mia.label)
        XCTAssertTrue(mia.label.contains("Fast on the ball"), mia.label)
        XCTAssertTrue(scrollTo(app.links["importRoster"]), "Importing a file links to the web")
        snapshot("90 Roster")

        // Add player: a name, a number and a position
        app.buttons["addPlayer"].tap()
        XCTAssertTrue(appears(app.textFields["playerName"]))
        snapshot("91 Add player")
        type("Test Striker", into: app.textFields["playerName"])
        type("99", into: app.textFields["playerJersey"])
        let striker = app.buttons["position-CF"]
        XCTAssertTrue(scrollTo(striker))
        striker.tap()
        XCTAssertTrue(striker.isSelected)
        app.buttons["savePlayer"].tap()

        let row = app.buttons["player-Test Striker"]
        XCTAssertTrue(scrollTo(row))
        XCTAssertTrue(row.label.contains("99"), row.label)
        XCTAssertTrue(row.label.contains("CF"), row.label)

        // Edit: a note, and a guest until the suggested last day
        row.tap()
        let name = app.textFields["playerName"]
        XCTAssertTrue(appears(name))
        XCTAssertEqual(name.value as? String, "Test Striker")
        let guest = app.switches["playerGuest"]
        XCTAssertTrue(scrollTo(guest))
        guest.switches.firstMatch.tap()
        XCTAssertTrue(appears(app.datePickers["playerLastDay"]))
        snapshot("92 Guest player")
        // A multi-line field shows as a text view or a text field, depending on iOS
        let notes = app.descendants(matching: .any).matching(identifier: "playerNotes").firstMatch
        XCTAssertTrue(scrollTo(notes))
        type("Left foot", into: notes)
        app.buttons["savePlayer"].tap()
        let guestRow = app.buttons.matching(NSPredicate(format: "identifier == 'player-Test Striker' AND label CONTAINS 'Guest'")).firstMatch
        XCTAssertTrue(appears(guestRow, timeout: 15))
        XCTAssertTrue(guestRow.label.contains("Left foot"), guestRow.label)

        // End guest access now: they move to Past guests
        guestRow.tap()
        let end = app.buttons["endGuest"]
        XCTAssertTrue(scrollTo(end))
        end.tap()
        XCTAssertTrue(appears(app.descendants(matching: .any)["archivedGuestNote"], timeout: 15))
        snapshot("93 Past guest")
        app.buttons["Cancel"].tap()
        let pastGuests = app.buttons["pastGuests"]
        XCTAssertTrue(scrollTo(pastGuests))
        XCTAssertTrue(pastGuests.label.contains("Past guests · 1"), pastGuests.label)
        pastGuests.tap()
        let past = app.buttons["player-Test Striker"]
        XCTAssertTrue(scrollTo(past))
        XCTAssertTrue(past.label.contains("ended"), past.label)

        // Remove from team, asked first
        past.tap()
        let remove = app.buttons["removePlayer"]
        XCTAssertTrue(scrollTo(remove))
        remove.tap()
        // iOS lists the dialog's button more than once: take the first
        let confirm = app.buttons.matching(identifier: "confirmRemovePlayer").firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(app.buttons["player-Test Striker"].waitForNonExistence(timeout: 15))
        XCTAssertFalse(app.buttons["pastGuests"].exists, "No past guests left")
    }

    @MainActor func testAPlayerWithMoneyHistoryStays() {
        openRoster()
        let mia = app.buttons["player-Mia Kim"]
        mia.tap()
        let remove = app.buttons["removePlayer"]
        XCTAssertTrue(scrollTo(remove))
        remove.tap()
        let confirm = app.buttons.matching(identifier: "confirmRemovePlayer").firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        // The server says why, in the form
        let reason = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'has money history on this team'")).firstMatch
        for _ in 0..<4 where !reason.exists { app.swipeDown() }
        XCTAssertTrue(appears(reason, timeout: 15))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(appears(app.buttons["player-Mia Kim"]))
    }
}
