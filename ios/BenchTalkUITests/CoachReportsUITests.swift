import XCTest

/// Reports (messages.reports) against the demo team, as Sam. Everything it
/// acts on is in Dana's private thread with the Haddad family, which no other
/// test opens: it removes Sami's message (wiped for everyone) and marks the
/// report about Sami handled, so reseed before running it again.
final class CoachReportsUITests: BenchTalkUITestCase {
    @MainActor func testRemoveAndMarkHandled() {
        signIn("coach@demo.benchtalk.app", family: false)
        XCTAssertTrue(app.tabBars.buttons["Messages"].waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until Messages shows
        let row = app.buttons["openReports"]
        for _ in 0..<3 where !row.exists {
            clearPrompt()
            app.tabBars.buttons["Messages"].tap()
            _ = appears(row, timeout: 8)
        }
        XCTAssertTrue(row.exists, "The seed has two open reports")
        XCTAssertTrue(row.label.contains("2 reports"), row.label)
        row.tap()

        // Newest first: Sami's message Dana reported, then Sami as a person
        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Message by Sami Haddad · reported by Dana Wells'")).firstMatch
        XCTAssertTrue(appears(message, timeout: 15))
        XCTAssertTrue(app.staticTexts["You people have no idea what you're doing. Learn to coach or quit."].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'About Sami Haddad'")).firstMatch.exists)
        XCTAssertEqual(app.buttons.matching(identifier: "removeReported").count, 1, "A person can't be removed, only marked handled")
        XCTAssertTrue(app.buttons["Mark handled"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "handledReport").firstMatch.exists, "The seed's dismissed report")
        snapshot("88 Reports")

        // Remove it asks first, then it's handled: Removed
        app.buttons["removeReported"].tap()
        // iOS lists the dialog's button more than once: take the first
        let confirm = app.buttons.matching(identifier: "confirmRemove").firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        let removed = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'handledReport' AND label CONTAINS 'Removed'")).firstMatch
        XCTAssertTrue(appears(removed, timeout: 15))
        XCTAssertFalse(app.staticTexts["You people have no idea what you're doing. Learn to coach or quit."].exists)

        // Mark handled: nothing left to look at
        app.buttons["Mark handled"].tap()
        XCTAssertTrue(appears(app.descendants(matching: .any)["noReports"], timeout: 15))
        snapshot("89 Reports handled")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["openReports"].waitForNonExistence(timeout: 15), "Handled, so the row goes")
    }
}
