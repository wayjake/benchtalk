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
        clearPrompt()
        app.tabBars.buttons["Schedule"].tap()
        XCTAssertTrue(appears(app.buttons["scheduleAdd"], timeout: 15))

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

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(appears(field))
        field.tap()
        field.typeText(text)
    }

    /// Add one today, rename it, open its Add a game form, then delete it
    @MainActor private func tournament() {
        add("addTournament")
        type("UI Test Cup", into: app.textFields["tournamentName"])
        app.buttons["saveTournament"].tap()
        XCTAssertTrue(appears(app.navigationBars["UI Test Cup"], timeout: 15))
        XCTAssertTrue(app.staticTexts["No games yet. Add each one with its time, or pick this tournament when you edit a game already on the schedule."].exists)
        snapshot("80 Tournament")

        app.buttons["editTournament"].tap()
        type(" 2", into: app.textFields["tournamentName"])
        app.buttons["saveTournament"].tap()
        XCTAssertTrue(appears(app.navigationBars["UI Test Cup 2"]))
        XCTAssertEqual(app.descendants(matching: .any)["tournamentNotice"].label, "Saved.")

        // Add a game starts in it; leave without saving
        app.buttons["tournamentAddGame"].tap()
        XCTAssertTrue(appears(app.navigationBars["Schedule game"]))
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
        app.buttons["savePractice"].tap()

        let row = app.buttons.matching(NSPredicate(format: "identifier == 'scheduleEvent' AND label CONTAINS 'UI test field'")).firstMatch
        XCTAssertTrue(appears(row, timeout: 15))
        row.tap()
        XCTAssertTrue(appears(app.buttons["editEvent"], timeout: 15))

        app.buttons["editEvent"].tap()
        type(" 2", into: app.textFields["practiceLocation"])
        app.buttons["savePractice"].tap()
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'UI test field 2'")).firstMatch, timeout: 15))

        // Cancel it without telling anyone
        app.buttons["editEvent"].tap()
        let status = app.buttons["practiceStatus"]
        XCTAssertTrue(appears(status))
        status.tap()
        let notify = app.switches["statusNotify"]
        XCTAssertTrue(appears(notify))
        if (notify.value as? String) == "1" { notify.switches.firstMatch.tap() }
        snapshot("83 Cancel practice")
        app.buttons["confirmStatus"].tap()
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'This practice is cancelled'")).firstMatch))

        // Delete it: the event page closes
        let delete = app.buttons["deletePractice"]
        XCTAssertTrue(appears(delete))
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
        XCTAssertTrue(appears(app.buttons["editEvent"], timeout: 15))
        app.buttons["editEvent"].tap()
        let opponent = app.textFields["gameOpponent"]
        XCTAssertTrue(appears(opponent))
        XCTAssertEqual(opponent.value as? String, "Canyon Comets")
        XCTAssertTrue(app.switches["notifyFamilies"].exists)
        snapshot("84 Edit game")
        app.buttons["saveGame"].tap()
        XCTAssertTrue(app.navigationBars["Edit game"].waitForNonExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(appears(game, timeout: 15))
        XCTAssertEqual(game.label, before)
    }
}
