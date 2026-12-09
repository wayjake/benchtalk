import XCTest

/// The family Finances tab against the demo team. The claim it sends is
/// cancelled again, but reseed first anyway.
final class FinancesUITests: BenchTalkUITestCase {
    @MainActor private func openFinances() {
        let tab = app.tabBars.buttons["Finances"]
        let title = app.staticTexts["What you owe the team, what you've paid, and anything coming back to you."]
        for _ in 0..<4 where !title.exists {
            clearPrompt()
            tab.tap()
            _ = title.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(appears(title))
    }

    /// Maria owes for both girls: the amount, Venmo with it filled in, Zelle to
    /// copy, invoices, then "I sent a payment" and Cancel.
    @MainActor func testFamilySeesWhatTheyOweAndSaysTheyPaid() {
        signIn("maria.lopez@example.com")
        openFinances()
        XCTAssertTrue(appears(app.staticTexts["owed"]))
        XCTAssertEqual(app.staticTexts["owed"].label, "$166.00")
        let venmo = app.links["payVenmo"].exists ? app.links["payVenmo"] : app.buttons["payVenmo"]
        XCTAssertTrue(venmo.exists)
        XCTAssertEqual(venmo.label, "Pay $166.00 on Venmo")
        XCTAssertTrue(app.buttons["Copy @rockets-team"].exists)
        XCTAssertTrue(app.staticTexts["Or pay with Zelle"].exists)
        snapshot("60 Finances")

        // Invoices: the open one is expanded, the paid one isn't
        app.swipeUp()
        XCTAssertTrue(appears(app.staticTexts["Invoice #12"]))
        XCTAssertTrue(app.staticTexts["$166.00 left"].exists)
        XCTAssertTrue(app.staticTexts["Invoice #1"].exists)
        snapshot("61 Invoices")

        // I sent a payment: $50 on Zelle, then take it back
        app.swipeDown()
        app.swipeDown()
        let sent = app.buttons["sentPayment"]
        XCTAssertTrue(appears(sent))
        sent.tap()
        let amount = app.textFields["claimAmount"]
        XCTAssertTrue(appears(amount))
        XCTAssertEqual(amount.value as? String, "166.00", "Prefilled with what's owed")
        amount.tap()
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "50")
        let zelle = app.buttons["Zelle"]
        XCTAssertTrue(app.buttons["Venmo"].isSelected, "Starts on the team's first account")
        zelle.tap()
        XCTAssertTrue(zelle.isSelected)
        let note = app.textFields["claimNote"]
        note.tap()
        note.typeText("From my partner's account")
        snapshot("62 I sent a payment")
        app.buttons["tellCoach"].tap()

        let waiting = app.staticTexts["You sent $50.00 on Zelle. Waiting for the coach to confirm it arrived."]
        XCTAssertTrue(appears(waiting, timeout: 15))
        snapshot("63 Waiting for the coach")
        app.buttons["Cancel: you sent $50.00 on Zelle"].tap()
        XCTAssertTrue(waiting.waitForNonExistence(timeout: 10))

        // History: one payment over both girls is a row each
        app.swipeUp()
        app.swipeUp()
        let history = app.buttons["showHistory"]
        XCTAssertTrue(appears(history))
        history.tap()
        app.swipeUp()
        XCTAssertTrue(appears(app.staticTexts["You paid · Venmo · Ruby"]))
        XCTAssertGreaterThanOrEqual(app.staticTexts.matching(identifier: "You paid · Venmo · Ava").count, 1)
        snapshot("64 History")
    }

    /// Jordan already said they sent a payment: it waits, with Cancel.
    @MainActor func testAPaymentWaitingForTheCoach() {
        signIn("jordan.kim@example.com")
        openFinances()
        let waiting = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You sent ' AND label ENDSWITH 'Waiting for the coach to confirm it arrived.'")).firstMatch
        XCTAssertTrue(appears(waiting))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cancel: you sent'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["sentPayment"].exists, "Still owes more than they said they sent")
    }
}
