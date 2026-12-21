import XCTest

/// The coach Finances tab (finances.overview, finances.record-payment) against
/// the demo team, as Sam. It records the seed's Venmo payment from Carlos
/// Rivera and confirms Jordan Kim's "I sent a payment" (then undoes it), and
/// records a cash payment on Ava Lopez's page and undoes it. Receipts go to the
/// test server's stand-in for email. Reseed before running it twice.
final class CoachFinancesUITests: BenchTalkUITestCase {
    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        return element.exists
    }

    @MainActor private func openFinances() {
        signIn("coach@demo.benchtalk.app", family: false)
        let tab = app.tabBars.buttons["Finances"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        // The save-password prompt can arrive late and swallow the tap: try until the totals show
        let balance = app.descendants(matching: .any)["figure-balance"]
        for _ in 0..<3 where !balance.exists {
            clearPrompt()
            tab.tap()
            _ = appears(balance, timeout: 8)
        }
        XCTAssertTrue(balance.exists)
    }

    @MainActor private func bannerSays(_ text: String) -> Bool {
        let banner = app.staticTexts["financesBanner"]
        let end = Date().addingTimeInterval(20)
        while Date() < end {
            if banner.exists && banner.label.contains(text) { return true }
            _ = banner.waitForExistence(timeout: 1)
        }
        return false
    }

    @MainActor func testRecordingAndConfirmingPayments() {
        openFinances()
        snapshot("97 Finances")

        // The Venmo email was matched to the Riveras: Record it
        let record = app.buttons["recordIt-Carlos Rivera"]
        XCTAssertTrue(appears(record))
        XCTAssertTrue(app.staticTexts["A parent in this family is named Carlos Rivera. Check it's them. The family gets a receipt by email."].exists)
        record.tap()
        XCTAssertTrue(bannerSays("Recorded. Receipt emailed to carlos.rivera@example.com"))
        XCTAssertFalse(app.buttons["recordIt-Carlos Rivera"].exists)

        // Jordan says they sent $60: confirm what arrived
        let confirm = app.buttons["confirmClaim-Jordan Kim"]
        XCTAssertTrue(scrollTo(confirm))
        confirm.tap()
        let amount = app.textFields["arrivedAmount"]
        XCTAssertTrue(appears(amount))
        XCTAssertEqual(amount.value as? String, "60.00")
        snapshot("97b Confirm it arrived")
        app.buttons["confirmArrived"].tap()
        XCTAssertTrue(bannerSays("Recorded. Receipt emailed to"))
        XCTAssertFalse(app.buttons["confirmClaim-Jordan Kim"].exists)

        // Undo it from Recent activity: it stays, crossed out
        let undo = app.buttons["undo-Payment for Mia Kim"]
        XCTAssertTrue(scrollTo(undo))
        undo.tap()
        app.buttons["confirmUndo"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Undid a payment from \(today())"], timeout: 15))
        XCTAssertFalse(app.buttons["undo-Payment for Mia Kim"].exists)
        snapshot("97c Undone")
    }

    @MainActor func testRecordingACashPaymentOnAFamilysPage() {
        openFinances()
        let ava = app.buttons["person-Ava Lopez"]
        XCTAssertTrue(scrollTo(ava))
        ava.tap()
        let record = app.buttons["recordPayment"]
        XCTAssertTrue(appears(record, timeout: 15))
        snapshot("98 Ava's finances")

        record.tap()
        let amount = app.textFields["paymentAmount"]
        XCTAssertTrue(appears(amount))
        // It starts at what they owe: type $20 instead
        amount.tap()
        let typed = (amount.value as? String) ?? ""
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count) + "20")
        app.buttons["method-Cash"].tap()
        XCTAssertTrue(app.switches["sibling-Ruby Lopez"].exists, "Ruby is Ava's sister, ticked while she owes")
        snapshot("98b Record a payment")
        app.buttons["recordPaymentButton"].tap()
        XCTAssertTrue(bannerSays("Recorded."))

        let undo = app.buttons["undo-Payment · Cash"]
        XCTAssertTrue(scrollTo(undo))
        undo.tap()
        app.buttons["confirmUndo"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Undone"], timeout: 15))
        snapshot("98c Undone")
    }

    private func today() -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
