import XCTest

/// The coach Schedule and event page against the demo team. It adds a job
/// and deletes it again, and answers only for the last player still waiting on
/// Canyon Comets, so the family tests (Ava, Ruby, Halftime snacks) and Home's
/// counts in CoachUITests still find what they expect.
final class CoachScheduleUITests: BenchTalkUITestCase {
    @MainActor func testScheduleAndEventPage() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Schedule"].waitForExistence(timeout: 10))
        clearPrompt()
        app.tabBars.buttons["Schedule"].tap()

        let game = app.buttons.matching(NSPredicate(format: "identifier == 'scheduleEvent' AND label CONTAINS 'vs Canyon Comets'")).firstMatch
        XCTAssertTrue(appears(game, timeout: 15))
        // The seed's cancelled practice (always the day after the rolling game) still shows, marked
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'scheduleEvent' AND label CONTAINS 'Cancelled'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["scheduleAdd"].exists)
        snapshot("73 Coach schedule")

        game.tap()
        XCTAssertTrue(appears(app.staticTexts["No reply yet"], timeout: 15))
        XCTAssertTrue(app.staticTexts["Halftime snacks"].exists)
        snapshot("74 Event page")

        addAssignAndDeleteAJob()

        // Answer for the last player still waiting
        let waiting = app.buttons.matching(NSPredicate(format: "identifier == 'answerFor' AND label ENDSWITH 'now no reply'"))
        XCTAssertTrue(appears(waiting.firstMatch))
        let last = waiting.element(boundBy: waiting.count - 1)
        let name = last.label.replacingOccurrences(of: "Answer for ", with: "").replacingOccurrences(of: ", now no reply", with: "")
        last.tap()
        let maybe = app.buttons["Maybe"].firstMatch
        XCTAssertTrue(appears(maybe))
        maybe.tap()
        XCTAssertTrue(appears(app.buttons["Answer for \(name), now Maybe"]))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Answered by'")).firstMatch.exists)

        // Remind opens with who's waiting; nothing is sent
        app.buttons["remindWaiting"].tap()
        XCTAssertTrue(appears(app.navigationBars["Remind"]))
        XCTAssertTrue(appears(app.switches.firstMatch))
        snapshot("75 Remind")
        // Send asks first, as the web does
        app.buttons["sendReminder"].tap()
        let ask = app.alerts.firstMatch
        XCTAssertTrue(appears(ask))
        XCTAssertTrue(ask.label.hasPrefix("Send to "))
        ask.buttons["Cancel"].tap()
        app.buttons["Cancel"].tap()
    }

    /// A job: add it, put the first family on it, then delete it
    @MainActor private func addAssignAndDeleteAJob() {
        app.buttons["addJob"].tap()
        let title = app.textFields["jobTitle"]
        XCTAssertTrue(appears(title))
        title.tap()
        title.typeText("Bring the cones")
        app.buttons["saveJob"].tap()
        XCTAssertTrue(appears(app.staticTexts["Bring the cones"]))
        XCTAssertTrue(app.staticTexts["1 spot open"].exists)
        // Put the first family on it: the spot fills and they're listed with a way off
        app.buttons["Bring the cones options"].tap()
        let putOn = app.buttons["Put someone on it"].firstMatch
        XCTAssertTrue(appears(putOn))
        putOn.tap()
        let someone = app.buttons.matching(NSPredicate(format: "label ENDSWITH \"'s family\"")).firstMatch
        XCTAssertTrue(appears(someone))
        let who = someone.label
        someone.tap()
        XCTAssertTrue(appears(app.buttons["Take \(who) off Bring the cones"]))
        snapshot("76 Job assigned")
        app.buttons["Bring the cones options"].tap()
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(appears(delete))
        delete.tap()
        let confirm = app.alerts.buttons["Delete"]
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Bring the cones"].waitForNonExistence(timeout: 10))
    }
}
