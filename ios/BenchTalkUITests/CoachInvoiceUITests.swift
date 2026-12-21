import XCTest

/// Invoices (finances.invoices) against the demo team, as Sam: the End of
/// season party's shares are ready for 11 families; send just Chloe's, then
/// change the invoice email's subject, see it in the preview, and put the
/// default back; and from the Lopez family's page, send just theirs and email
/// it again. Reseed before running it twice; other tests changing the demo's
/// shares first only changes amounts and numbers, which it doesn't check.
final class CoachInvoiceUITests: BenchTalkUITestCase {
    @MainActor private func onScreen(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return !frame.isEmpty && frame.minY > 80 && frame.maxY < app.frame.maxY - 260
    }

    /// A text that starts this way, whatever number or amount follows (other tests change them)
    @MainActor private func starting(_ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    @MainActor private func scrollTo(_ element: XCUIElement) -> Bool {
        for _ in 0..<16 where !onScreen(element) {
            // The save-password prompt can arrive late and block swipes
            clearPrompt()
            app.swipeUp(velocity: .slow)
        }
        return onScreen(element)
    }

    /// Finances, then its Ready to invoice row, near the top (the save-password prompt can swallow the first taps)
    @MainActor private func openInvoices() {
        signIn("coach@demo.benchtalk.app", family: false)
        let tab = app.tabBars.buttons["Finances"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        let ready = app.buttons["readyToInvoice"]
        let send = app.buttons["sendInvoices"]
        for _ in 0..<3 where !send.exists {
            clearPrompt()
            tab.tap()
            if appears(ready, timeout: 8) {
                if !onScreen(ready) { app.swipeDown(velocity: .slow) }
                ready.tap()
            }
            _ = appears(send, timeout: 10)
        }
        XCTAssertTrue(send.exists)
    }

    @MainActor func testSendingOneFamilysInvoice() {
        openInvoices()
        XCTAssertTrue(appears(app.buttons["draft-Chloe Nguyen"]))
        snapshot("99f Invoices")
        // Everyone starts picked: pick none, then just Chloe
        app.buttons["pickAllInvoices"].tap()
        XCTAssertTrue(appears(app.staticTexts["No one picked"]))
        app.buttons["draft-Chloe Nguyen"].tap()
        XCTAssertTrue(appears(starting("1 invoice · $")))
        app.buttons["sendInvoices"].tap()
        let confirm = app.buttons["confirmSend"]
        XCTAssertTrue(appears(confirm))
        app.buttons["confirmSend"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Sent 1 invoice."], timeout: 30))
        XCTAssertFalse(app.buttons["draft-Chloe Nguyen"].exists, "Sent, so no longer ready")
        // The newest sent invoice is Chloe's, first under Sent, with its pay link
        let sent = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'invoice-'")).firstMatch
        XCTAssertTrue(scrollTo(sent))
        sent.tap()
        XCTAssertTrue(appears(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'copyPayLink-'")).firstMatch))
        snapshot("99g Sent invoice")
    }

    @MainActor func testEditingTheInvoiceEmail() {
        openInvoices()
        let row = app.buttons["email-invoice"]
        XCTAssertTrue(scrollTo(row))
        row.tap()
        let subject = app.textFields["emailSubject"]
        XCTAssertTrue(appears(subject, timeout: 15))
        // The preview starts with the first family
        XCTAssertTrue(appears(starting("Riverside Rockets: invoice #"), timeout: 15))
        // Near the start of the subject (wherever the tap puts the cursor), then Insert adds the team's name at its end
        subject.tap()
        XCTAssertTrue(appears(app.keyboards.firstMatch) || subject.value(forKey: "hasKeyboardFocus") as? Bool == true)
        subject.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.5)).tap()
        subject.typeText("For {family}: ")
        app.buttons["insert-team"].tap()
        let changed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label ENDSWITH %@", "For Ava & Ruby Lopez: ", "Riverside Rockets")).firstMatch
        XCTAssertTrue(appears(changed, timeout: 15), "The preview follows the words")
        app.buttons["keyboardDone"].tap()
        snapshot("99h Invoice email")
        app.buttons["saveEmail"].tap()
        XCTAssertTrue(appears(app.staticTexts["Saved"], timeout: 15))

        // Back to the default, saved too
        app.navigationBars.buttons["More"].tap()
        let reset = app.buttons["Back to the default"].firstMatch
        XCTAssertTrue(appears(reset))
        reset.tap()
        XCTAssertTrue(appears(starting("Riverside Rockets: invoice #"), timeout: 15))
        app.buttons["saveEmail"].tap()
        XCTAssertTrue(appears(app.staticTexts["Saved"], timeout: 15))
    }

    @MainActor func testSendingAFamilysInvoiceFromTheirPage() {
        signIn("coach@demo.benchtalk.app", family: false)
        let tab = app.tabBars.buttons["Finances"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        let ava = app.buttons["person-Ava Lopez"]
        for _ in 0..<3 where !ava.exists {
            clearPrompt()
            tab.tap()
            _ = appears(ava, timeout: 8)
        }
        XCTAssertTrue(scrollTo(ava))
        ava.tap()
        let send = app.buttons["sendFamily"]
        XCTAssertTrue(appears(send, timeout: 15))
        XCTAssertTrue(scrollTo(send))
        send.tap()
        app.buttons["confirmSendFamily"].firstMatch.tap()
        XCTAssertTrue(appears(app.staticTexts["Sent their invoice."], timeout: 30))
        // Their newest, first under Invoices, can go to them again
        let again = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'resend-'")).firstMatch
        XCTAssertTrue(scrollTo(again))
        again.tap()
        app.buttons["confirmResend"].firstMatch.tap()
        XCTAssertTrue(appears(starting("Emailed invoice #"), timeout: 30))
    }
}
