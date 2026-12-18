import XCTest

/// Adding and editing the schedule against the demo team (schedule.staff).
/// Everything it adds it deletes again: a tournament, and a practice today
/// (cancelled without notifying, then deleted). Games can't be deleted, so it
/// opens the new-game form without saving, and saves Canyon Comets without
/// changing anything, which checks every field comes back as it went.
final class CoachScheduleEditUITests: BenchTalkUITestCase {
    @MainActor func testAddAndEditTheSchedule() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Schedule"].waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until the Schedule shows
        for _ in 0..<3 where !app.buttons["scheduleAdd"].exists {
            clearPrompt()
            app.tabBars.buttons["Schedule"].tap()
            _ = appears(app.buttons["scheduleAdd"], timeout: 8)
        }
        XCTAssertTrue(app.buttons["scheduleAdd"].exists)

        tournament()
        practice()
        gameSavedUnchanged()
    }

    @MainActor private func add(_ what: String) {
        app.buttons["scheduleAdd"].tap()
        let item = app.buttons[what]
        XCTAssertTrue(appears(item))
        item.tap()
    }

    /// A sheet's Save, tapped once it can take the tap, until the sheet closes
    @MainActor private func save(_ id: String, closing title: String) {
        let button = app.buttons[id]
        for _ in 0..<3 where app.navigationBars[title].exists {
            let end = Date().addingTimeInterval(5)
            while !(button.exists && button.isHittable && button.isEnabled) && Date() < end { usleep(200_000) }
            button.tap()
            _ = app.navigationBars[title].waitForNonExistence(timeout: 10)
        }
        XCTAssertFalse(app.navigationBars[title].exists, "\(title) didn't close")
    }

    /// Edit on the event page, once the last sheet has gone
    @MainActor private func openEdit(_ title: String) {
        open("editEvent", sheet: title)
    }

    /// A button that opens a sheet, tapped once it can take the tap, until the sheet is up.
    /// Toolbar buttons can't take one while a push or a sheet is still animating.
    @MainActor private func open(_ id: String, sheet title: String) {
        let button = app.buttons[id]
        for _ in 0..<3 where !app.navigationBars[title].exists {
            XCTAssertTrue(appears(button, timeout: 15))
            let end = Date().addingTimeInterval(5)
            while !button.isHittable && Date() < end { usleep(200_000) }
            button.tap()
            _ = appears(app.navigationBars[title], timeout: 5)
        }
        XCTAssertTrue(app.navigationBars[title].exists, "\(title) didn't open")
    }

    /// Rows at the bottom of a form only exist once they're scrolled to
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(appears(field))
        field.tap()
        field.typeText(text)
    }

    /// Add one today, rename it, open its Add a game form, then delete it
    @MainActor private func tournament() {
        add("addTournament")
        type("UI Test Cup", into: app.textFields["tournamentName"])
        save("saveTournament", closing: "Add tournament")
        XCTAssertTrue(appears(app.navigationBars["UI Test Cup"], timeout: 15))
        XCTAssertTrue(app.staticTexts["No games yet. Add each one with its time, or pick this tournament when you edit a game already on the schedule."].exists)
        snapshot("80 Tournament")

        open("editTournament", sheet: "Edit tournament")
        type(" 2", into: app.textFields["tournamentName"])
        save("saveTournament", closing: "Edit tournament")
        XCTAssertTrue(appears(app.navigationBars["UI Test Cup 2"]))
        XCTAssertEqual(app.descendants(matching: .any)["tournamentNotice"].label, "Saved.")

        // Add a game starts in it; leave without saving
        open("tournamentAddGame", sheet: "Schedule game")
        let picker = app.buttons["gameTournament"]
        XCTAssertTrue(appears(picker))
        XCTAssertTrue(picker.label.contains("UI Test Cup 2"), picker.label)
        XCTAssertFalse(app.buttons["saveGame"].isEnabled)
        type("Rovers", into: app.textFields["gameOpponent"])
        app.segmentedControls["gameHomeAway"].buttons["Away"].tap()
        XCTAssertTrue(app.buttons["saveGame"].isEnabled)
        snapshot("81 New game in a tournament")
        app.buttons["Cancel"].tap()

        app.buttons["deleteTournament"].tap()
        let confirm = app.alerts.buttons["Delete"]
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(appears(app.buttons["scheduleAdd"]))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier == 'scheduleTournament' AND label CONTAINS 'UI Test Cup'")).firstMatch.exists)
    }

    /// Add one today, change its place, cancel it quietly, then delete it
    @MainActor private func practice() {
        add("addPractice")
        XCTAssertTrue(appears(app.navigationBars["Add practice"]))
        app.segmentedControls["practiceRepeat"].buttons["Just once"].tap()
        type("UI test field", into: app.textFields["practiceLocation"])
        snapshot("82 New practice")
        save("savePractice", closing: "Add practice")

        let row = app.buttons.matching(NSPredicate(format: "identifier == 'scheduleEvent' AND label CONTAINS 'UI test field'")).firstMatch
        XCTAssertTrue(appears(row, timeout: 15))
        row.tap()
        XCTAssertTrue(appears(app.buttons["editEvent"], timeout: 15))

        openEdit("Edit practice")
        type(" 2", into: app.textFields["practiceLocation"])
        save("savePractice", closing: "Edit practice")
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'UI test field 2'")).firstMatch, timeout: 15))

        // Cancel it without telling anyone
        openEdit("Edit practice")
        let status = app.buttons["practiceStatus"]
        XCTAssertTrue(scrollTo(status))
        status.tap()
        let notify = app.switches["statusNotify"]
        XCTAssertTrue(appears(notify))
        if (notify.value as? String) == "1" { notify.switches.firstMatch.tap() }
        snapshot("83 Cancel practice")
        app.buttons["confirmStatus"].tap()
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'This practice is cancelled'")).firstMatch))

        // Delete it: the event page closes
        let delete = app.buttons["deletePractice"]
        XCTAssertTrue(scrollTo(delete))
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete' AND identifier != 'deletePractice'")).firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(appears(app.buttons["scheduleAdd"], timeout: 15))
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    /// Canyon Comets' form has its values; saving it as it is changes nothing
    @MainActor private func gameSavedUnchanged() {
        let game = app.buttons.matching(NSPredicate(format: "identifier == 'scheduleEvent' AND label CONTAINS 'vs Canyon Comets'")).firstMatch
        XCTAssertTrue(appears(game, timeout: 15))
        let before = game.label
        game.tap()
        openEdit("Edit game")
        let opponent = app.textFields["gameOpponent"]
        XCTAssertTrue(appears(opponent))
        XCTAssertEqual(opponent.value as? String, "Canyon Comets")
        XCTAssertTrue(scrollTo(app.switches["notifyFamilies"]))
        snapshot("84 Edit game")
        save("saveGame", closing: "Edit game")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(appears(game, timeout: 15))
        XCTAssertEqual(game.label, before)
    }
}
