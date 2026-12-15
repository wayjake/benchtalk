import XCTest

/// The coach side against the demo team (Sam Ortega, Riverside Rockets):
/// Home with the next game and Needs you, then the other tabs.
final class CoachUITests: BenchTalkUITestCase {
    @MainActor func testHomeAndTabs() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Home"].isSelected)
        clearPrompt()

        // The seed's rolling game is always next (scripts/demo/seed.ts)
        XCTAssertTrue(appears(app.staticTexts["vs Canyon Comets"], timeout: 15))
        XCTAssertTrue(app.staticTexts["Lineup: Not started"].exists || app.otherElements["Lineup: Not started"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'haven' AND label CONTAINS 'answered'")).firstMatch.exists)
        // Jordan's unread message to Sam
        let unread = app.buttons.matching(NSPredicate(format: "identifier == 'needsYou' AND label BEGINSWITH 'New from Jordan Kim'")).firstMatch
        XCTAssertTrue(appears(unread))
        XCTAssertFalse(app.buttons["teamSwitcher"].exists, "One team: its name, no switcher")
        snapshot("70 Coach home")

        // The next game opens its event page, and back
        let event = app.buttons["nextGameEvent"]
        XCTAssertTrue(appears(event))
        event.tap()
        XCTAssertTrue(appears(app.staticTexts["No reply yet"], timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(appears(app.buttons["nextGameEvent"]))

        app.swipeUp()
        XCTAssertTrue(appears(app.staticTexts["Roster"]))
        snapshot("71 Coach home, lower")

        clearPrompt()
        app.tabBars.buttons["Team"].tap()
        XCTAssertTrue(appears(app.staticTexts["Families"]))
        XCTAssertTrue(app.staticTexts["Team settings"].exists)
        snapshot("72 Team tab")

        app.tabBars.buttons["Finances"].tap()
        XCTAssertTrue(appears(app.staticTexts["On its way"]))
        XCTAssertTrue(app.links["Open on the web"].exists || app.buttons["Open on the web"].exists)
    }
}
