import XCTest

/// The lineup planner (lineups.planner) against the demo team, as Sam, on the
/// seed's rolling game (whose lineup starts empty, as CoachUITests expects).
/// It puts Mia in goal, benches her, copies the quarter, marks Ava absent for
/// the first quarter only, then brings Ava back and clears the lineup, so the
/// game is left as the seed made it.
final class CoachLineupUITests: BenchTalkUITestCase {
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func scrollUpTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            app.swipeDown()
        }
        return element.exists
    }

    @MainActor private func menuItem(_ title: String) {
        let menu = app.buttons["lineupMenu"]
        XCTAssertTrue(appears(menu))
        menu.tap()
        let item = app.buttons[title]
        XCTAssertTrue(appears(item), "\(title) in the menu")
        item.tap()
    }

    @MainActor func testPlanAQuarterAndClearIt() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10))
        clearPrompt()
        let open = app.buttons["nextGameLineup"]
        XCTAssertTrue(appears(open, timeout: 15))
        open.tap()

        // An empty lineup: every position waits for a player
        let keeper = app.buttons["position-1"]
        XCTAssertTrue(appears(keeper, timeout: 15))
        XCTAssertTrue(keeper.label.hasPrefix("GK, empty"), keeper.label)
        snapshot("100 Lineup empty")

        // Tap the goal, pick Mia
        keeper.tap()
        let mia = app.buttons["pick-Mia Kim"]
        XCTAssertTrue(appears(mia))
        snapshot("101 Pick a keeper")
        mia.tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'position-1' AND label CONTAINS 'Mia Kim'")).firstMatch))
        XCTAssertTrue(app.staticTexts["1 of 4 quarters"].exists)
        snapshot("102 Mia in goal")

        // Copy the quarter into Q2: two quarters planned
        menuItem("Copy Q1 into Q2")
        XCTAssertTrue(appears(app.staticTexts["2 of 4 quarters"]))

        // Mia's menu: to the bench
        let miaRow = app.buttons["player-Mia Kim"]
        XCTAssertTrue(scrollTo(miaRow))
        miaRow.tap()
        app.buttons["Bench"].tap()
        XCTAssertTrue(appears(app.staticTexts["players-bench"]))

        // Ava absent for the first quarter only
        let ava = app.buttons["player-Ava Lopez"]
        XCTAssertTrue(scrollTo(ava))
        ava.tap()
        app.buttons["Absent or injured…"].tap()
        XCTAssertTrue(appears(app.buttons["saveOut"]))
        for quarter in 2...4 {
            let toggle = app.switches["outQuarter-\(quarter)"]
            XCTAssertTrue(appears(toggle))
            if (toggle.value as? String) == "1" { toggle.switches.firstMatch.tap() }
        }
        snapshot("103 Absent for Q1")
        app.buttons["saveOut"].tap()
        XCTAssertTrue(appears(app.staticTexts["players-out"]))
        snapshot("104 Bench and out")

        // Q2 shows what changes going into it
        XCTAssertTrue(scrollUpTo(app.segmentedControls["quarterPicker"]))
        app.segmentedControls["quarterPicker"].buttons.element(boundBy: 1).tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier == 'position-1' AND label CONTAINS 'Mia Kim'")).firstMatch))
        snapshot("105 Second quarter")
        app.segmentedControls["quarterPicker"].buttons.element(boundBy: 0).tap()

        // Back as the seed left it: Ava back, then Clear lineup
        let avaAgain = app.buttons["player-Ava Lopez"]
        XCTAssertTrue(scrollTo(avaAgain))
        avaAgain.tap()
        app.buttons["Back for Q1"].tap()
        XCTAssertTrue(scrollUpTo(app.buttons["lineupMenu"]))
        menuItem("Clear lineup")
        let confirm = app.alerts.buttons["Clear lineup"]
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(appears(app.staticTexts["Not started"]))
        XCTAssertFalse(app.staticTexts["players-out"].exists, "Nobody out any more")
    }
}
