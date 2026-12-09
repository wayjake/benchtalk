import XCTest

/// The family To do tab against the demo team. Changes demo data: reseed first.
final class TodoUITests: BenchTalkUITestCase {
    @MainActor private func openTodo() {
        let tab = app.tabBars.buttons["To do"]
        let title = app.staticTexts["Forms, fees and anything else the coaches need from your family."]
        for _ in 0..<4 where !title.exists {
            clearPrompt()
            tab.tap()
            _ = title.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(title))
    }

    /// Show done sits at the bottom of the card, where the floating tab bar
    /// can take the tap: scroll it up first, and tap until it says Hide done.
    @MainActor private func revealDone(_ button: XCUIElement) {
        for _ in 0..<3 where button.label != "Hide done" {
            app.swipeUp()
            button.tap()
            _ = app.buttons["Hide done"].waitForExistence(timeout: 2)
        }
        XCTAssertEqual(button.label, "Hide done")
    }

    /// Maria has two kids: a task per kid shows twice, a per-family one once.
    /// Done on a task the coach confirms waits for them; Undo takes it back.
    @MainActor func testFamilyChecksTasksOff() {
        signIn("maria.lopez@example.com")
        let badge = app.tabBars.buttons.matching(NSPredicate(format: "label == 'To do' AND value == '3 items'")).firstMatch
        XCTAssertTrue(appears(badge), "The badge shows before the tab is opened")
        openTodo()
        XCTAssertTrue(appears(app.staticTexts["3 open"]))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Pay the $85 uniform fee").count, 2, "Once per kid")
        snapshot("50 To do")

        // A fee the coach confirms: Done waits for them, Undo takes it back
        app.buttons["Done: Pay the $85 uniform fee (Ruby)"].tap()
        let undoFee = app.buttons["Undo: Pay the $85 uniform fee (Ruby)"]
        XCTAssertTrue(appears(undoFee))
        XCTAssertTrue(appears(app.staticTexts["2 open"]))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Waiting for the coach to confirm").count, 2, "Ava's and now Ruby's")
        snapshot("51 Waiting for the coach")
        undoFee.tap()
        XCTAssertTrue(appears(app.buttons["Done: Pay the $85 uniform fee (Ruby)"]))
        XCTAssertTrue(appears(app.staticTexts["3 open"]))

        // Once for the family: done for both girls, and it moves under Show done
        app.buttons["Done: Sign the player code of conduct"].tap()
        XCTAssertTrue(appears(app.staticTexts["2 open"]))
        let showDone = app.buttons["showDone"]
        XCTAssertTrue(appears(showDone))
        XCTAssertEqual(showDone.label, "Show 2 done")
        XCTAssertEqual(app.tabBars.buttons["To do"].value as? String, "2 items")
        revealDone(showDone)
        let undoConduct = app.buttons["Undo: Sign the player code of conduct"]
        XCTAssertTrue(appears(undoConduct))
        snapshot("52 Show done")

        // Saved: still done after pulling to refresh
        app.swipeDown()
        XCTAssertTrue(appears(app.staticTexts["2 open"]))
        XCTAssertTrue(undoConduct.exists)
    }

    /// A coach's confirmation can't be undone by the family.
    @MainActor func testConfirmedTasksHaveNoUndo() {
        signIn("jordan.kim@example.com")
        openTodo()
        XCTAssertTrue(appears(app.staticTexts["1 open"]))
        let showDone = app.buttons["showDone"]
        XCTAssertTrue(appears(showDone))
        revealDone(showDone)
        XCTAssertTrue(appears(app.buttons["Undo: Sign the player code of conduct"]), "Their own check")
        XCTAssertTrue(app.staticTexts["Pay the $85 uniform fee"].exists)
        XCTAssertFalse(app.buttons["Undo: Pay the $85 uniform fee"].exists, "Confirmed by the coach")
        snapshot("53 Confirmed")
    }
}
