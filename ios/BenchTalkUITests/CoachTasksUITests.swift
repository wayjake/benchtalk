import XCTest

/// Tasks (tasks.staff) against the demo team, as Sam. Confirming puts back
/// what it changed; the new task test makes its own task and deletes it. The
/// Remind test only sends a test, which the test server's stand-in for email
/// accepts without sending anything.
final class CoachTasksUITests: BenchTalkUITestCase {
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<10 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func openTasks() {
        signIn("coach@demo.benchtalk.app", family: false)
        let teamTab = app.tabBars.buttons["Team"]
        XCTAssertTrue(teamTab.waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until the row shows
        let row = app.buttons["teamTasks"]
        for _ in 0..<3 where !row.exists {
            clearPrompt()
            teamTab.tap()
            _ = appears(row, timeout: 8)
        }
        row.tap()
    }

    @MainActor func testConfirmingFromTheBoardAndMessagingAFamily() {
        openTasks()
        let fee = app.buttons["task-Pay the $85 uniform fee"]
        XCTAssertTrue(appears(fee, timeout: 15))
        XCTAssertTrue(fee.label.contains("4 to confirm"), fee.label)
        snapshot("96 Tasks")

        app.segmentedControls["tasksSection"].buttons["By family"].tap()
        let mark = app.buttons["mark-Ava Lopez-Pay the $85 uniform fee"]
        XCTAssertTrue(appears(mark))
        XCTAssertTrue(mark.label.contains("needs a coach to confirm"), mark.label)
        snapshot("96b Tasks by family")

        // Confirm it, then take it back: the board comes back from the server each time
        mark.tap()
        XCTAssertTrue(waitFor(mark, labelContaining: "Done and confirmed"), mark.label)
        mark.tap()
        XCTAssertTrue(waitFor(mark, labelContaining: "needs a coach to confirm"), mark.label)

        // Message opens Maria's thread on the Messages tab with her open tasks in the box
        app.buttons["messageFamily-Maria Lopez"].tap()
        let composer = app.descendants(matching: .any)["composer"]
        XCTAssertTrue(appears(composer, timeout: 15))
        XCTAssertTrue(app.tabBars.buttons["Messages"].isSelected)
        XCTAssertTrue((composer.value as? String)?.hasPrefix("Hi Maria!") == true, String(describing: composer.value))
        snapshot("96c Message drafted")
    }

    @MainActor func testANewTasksPageThenDeletingIt() {
        openTasks()
        let new = app.buttons["newTask"]
        XCTAssertTrue(appears(new, timeout: 15))
        new.tap()
        let title = app.textFields["taskTitle"]
        XCTAssertTrue(appears(title))
        title.tap()
        title.typeText("Bring a labelled water bottle")
        app.switches["taskCoachConfirms"].switches.firstMatch.tap()
        let who = app.segmentedControls["taskWho"]
        XCTAssertTrue(scrollTo(who))
        who.buttons.element(boundBy: 1).tap()
        let ava = app.buttons["Ava Lopez"]
        XCTAssertTrue(scrollTo(ava))
        ava.tap()
        snapshot("97 New task")
        app.buttons["saveTask"].tap()

        let card = app.buttons["task-Bring a labelled water bottle"]
        XCTAssertTrue(appears(card, timeout: 15))
        card.tap()
        let row = app.descendants(matching: .any)["taskRow-Ava Lopez"]
        XCTAssertTrue(appears(row, timeout: 15))
        app.buttons["confirm-Ava Lopez"].tap()
        XCTAssertTrue(appears(app.buttons["takeBack-Ava Lopez"], timeout: 10))

        app.buttons["note-Ava Lopez"].tap()
        let note = app.alerts.textFields.firstMatch
        XCTAssertTrue(appears(note))
        note.typeText("Brought it Tuesday")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(appears(app.buttons["note-Ava Lopez"]))
        XCTAssertTrue(app.buttons["note-Ava Lopez"].label.contains("Brought it Tuesday"))
        snapshot("97b A task")

        let delete = app.buttons["deleteTask"]
        XCTAssertTrue(scrollTo(delete))
        delete.tap()
        app.buttons["confirmDeleteTask"].firstMatch.tap()
        XCTAssertTrue(appears(app.buttons["task-Pay the $85 uniform fee"], timeout: 15))
        XCTAssertFalse(app.buttons["task-Bring a labelled water bottle"].exists)
    }

    @MainActor func testRemindSendsATest() {
        openTasks()
        let remind = app.buttons["remindTasks"]
        XCTAssertTrue(appears(remind, timeout: 15))
        remind.tap()
        let lopez = app.buttons["remind-Lopez (Ava, Ruby)"]
        XCTAssertTrue(appears(lopez, timeout: 15))
        XCTAssertTrue(lopez.isSelected, "Everyone starts picked")
        snapshot("98 Remind")
        let test = app.buttons["testReminder"]
        XCTAssertTrue(scrollTo(test))
        test.tap()
        XCTAssertTrue(appears(app.staticTexts["Test sent to your inbox. It's how families will see it."], timeout: 20))
        app.buttons["Cancel"].tap()
    }

    @MainActor private func waitFor(_ element: XCUIElement, labelContaining text: String, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
