import XCTest

/// Expenses (finances.expenses) against the demo team, as Sam: the Winter
/// Kickoff Cup's page, paying out part of it (Settle up then asks to confirm
/// a short payout) and undoing it, and a new expense split between two
/// players with a half share. Reseed before running it twice.
final class CoachExpenseUITests: BenchTalkUITestCase {
    /// On screen and clear of the bottom bar, read from its frame (rows in a sheet can't always say if they're hittable)
    @MainActor private func onScreen(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return !frame.isEmpty && frame.minY > 80 && frame.maxY < app.frame.maxY - 140
    }

    /// Swipes `scroller` (the app, or a sheet's scroll view, which swiping the app doesn't move) until it's in view
    @MainActor private func scrollTo(_ element: XCUIElement, in scroller: XCUIElement? = nil) -> Bool {
        for _ in 0..<16 where !onScreen(element) {
            (scroller ?? app).swipeUp(velocity: .slow)
        }
        return onScreen(element)
    }

    @MainActor private func openFinances() {
        signIn("coach@demo.benchtalk.app", family: false)
        let tab = app.tabBars.buttons["Finances"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        let balance = app.descendants(matching: .any)["figure-balance"]
        for _ in 0..<3 where !balance.exists {
            clearPrompt()
            tab.tap()
            _ = appears(balance, timeout: 8)
        }
        XCTAssertTrue(balance.exists)
    }

    @MainActor private func replace(_ field: XCUIElement, with text: String) {
        field.tap()
        let typed = (field.value as? String) ?? ""
        let placeholder = field.placeholderValue ?? ""
        let count = typed == placeholder ? 0 : typed.count
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count) + text)
    }

    @MainActor func testPayingOutAndUndoingIt() {
        openFinances()
        let cup = app.buttons["expense-Winter Kickoff Cup entry"]
        XCTAssertTrue(scrollTo(cup))
        cup.tap()
        XCTAssertTrue(appears(app.descendants(matching: .any)["expenseFigure-shares"], timeout: 15))
        XCTAssertTrue(app.staticTexts["$1,100.00 split, rounded up"].exists)
        snapshot("99 An expense")

        // Pay out $500 of the $1,100
        app.buttons["expenseAction-payOut"].tap()
        let amount = app.textFields["payOutAmount"]
        XCTAssertTrue(appears(amount))
        // More than the team holds ($540) is refused, in sight above the button
        replace(amount, with: "700")
        app.buttons["recordPayOut"].tap()
        XCTAssertTrue(appears(app.staticTexts["The team doesn't hold that much. If someone paid it themselves, record it as fronted by them."]))
        replace(amount, with: "500")
        app.buttons["method-Check"].tap()
        snapshot("99b Pay out")
        app.buttons["recordPayOut"].tap()
        let row = app.buttons["undo-Paid out for Winter Kickoff Cup entry"]
        XCTAssertTrue(appears(row, timeout: 15))

        // Settling now asks to confirm that's everything it cost
        app.swipeDown()
        let settle = app.buttons["expenseAction-settle"]
        XCTAssertTrue(scrollTo(settle))
        settle.tap()
        XCTAssertTrue(appears(app.switches["confirmPaidOut"]))
        XCTAssertFalse(app.buttons["settleUp"].isEnabled, "Not until the box is ticked")
        snapshot("99c Settle up")
        app.buttons["Cancel"].tap()

        // Undo the payout: it stays, crossed out
        XCTAssertTrue(scrollTo(row))
        row.tap()
        app.buttons["confirmUndo"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Undid a paid out from \(today())"], timeout: 15))
    }

    @MainActor func testANewExpenseWithAHalfShare() {
        openFinances()
        let new = app.buttons["newExpense"]
        // The save-password prompt can arrive late and swallow swipes and taps: try until the form shows
        let name = app.textFields["expenseName"]
        for _ in 0..<3 where !name.exists {
            clearPrompt()
            if scrollTo(new) { new.tap() }
            _ = appears(name, timeout: 10)
        }
        XCTAssertTrue(name.exists)
        name.tap()
        name.typeText("Bus to the cup")
        let total = app.textFields["expenseTotal"]
        total.tap()
        total.typeText("300")
        app.buttons["keyboardDone"].tap()

        // Just Ava, with Chloe on a half share
        let form = app.scrollViews.containing(.textField, identifier: "expenseName").firstMatch
        let noOne = app.buttons["shareNoOne"]
        XCTAssertTrue(scrollTo(app.buttons["share-Chloe Nguyen"], in: form))
        noOne.tap()
        app.buttons["share-Ava Lopez"].tap()
        app.buttons["share-Chloe Nguyen"].tap()
        app.buttons["weight-Chloe Nguyen"].tap()
        app.buttons["Half share"].tap()
        XCTAssertTrue(appears(app.staticTexts["sharesTotal"]))
        XCTAssertEqual(app.staticTexts["sharesTotal"].label, "Shares add up to $300.00")
        snapshot("99d New expense")
        app.buttons["addExpense"].tap()

        // It opens on its page, not invoiced yet
        XCTAssertTrue(appears(app.staticTexts["Bus to the cup"], timeout: 15))
        XCTAssertTrue(appears(app.buttons["expensePerson-Chloe Nguyen"]))
        snapshot("99e The new expense")
    }

    private func today() -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
