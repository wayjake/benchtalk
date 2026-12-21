import SwiftUI
import XCTest
@testable import BenchTalk

/// Invoices (finances.invoices): the fixture, what the app sends, and where Insert puts a placeholder.
final class InvoiceTests: XCTestCase {
    func testTheDemoInvoices() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "team-finances-invoices", withExtension: "json", subdirectory: "fixtures"))
        let page = try JSONDecoder.api.decode(InvoicesPage.self, from: Data(contentsOf: url))
        XCTAssertFalse(page.drafts.isEmpty)
        XCTAssertEqual(page.totalCents, page.drafts.reduce(0) { $0 + $1.totalCents })
        XCTAssertTrue(page.drafts.allSatisfy { $0.to.hasPrefix("To ") || $0.noEmail || !$0.emailed })
        XCTAssertFalse(page.sent.isEmpty)
        XCTAssertTrue(page.sent.allSatisfy { ["success", "warning", "neutral"].contains($0.tone) })
        XCTAssertTrue(page.invoiceEmail.placeholders.contains { $0.token == "{pay_link}" })
        XCTAssertTrue(page.receiptEmail.placeholders.contains { $0.token == "{amount}" })
        XCTAssertTrue(page.receiptEmail.previewFor.isEmpty, "A receipt previews with the latest payment")
    }

    func testSendingTakesAListAndPreviewOneFamily() throws {
        let send = try JSONSerialization.jsonObject(with: JSONEncoder().encode(InvoiceAction.send(["players:a"], key: "k1"))) as? [String: Any]
        XCTAssertEqual(send?["action"] as? String, "send")
        XCTAssertEqual(send?["family"] as? [String], ["players:a"])
        XCTAssertEqual(send?["sendKey"] as? String, "k1")
        XCTAssertNil(send?["subject"], "The app sends with the saved email")

        let preview = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(InvoiceAction.preview(.receipt, subject: "S", body: "B", family: "players:a"))
        ) as? [String: Any]
        XCTAssertEqual(preview?["email"] as? String, "receipt")
        XCTAssertEqual(preview?["family"] as? String, "players:a")

        let save = try JSONSerialization.jsonObject(with: JSONEncoder().encode(InvoiceAction.save(.receipt, subject: "", body: ""))) as? [String: Any]
        XCTAssertEqual(save?["action"] as? String, "saveReceiptEmail")
        XCTAssertEqual(save?["subject"] as? String, "")
    }

    @MainActor func testInsertGoesWhereTheCursorIs() {
        let text = "Hi ,\nThanks"
        var selection: TextSelection? = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: 3))
        let made = InvoiceEmailView.inserting("{players}", into: text, at: &selection)
        XCTAssertEqual(made, "Hi {players},\nThanks")
        guard case let .selection(range)? = selection?.indices else { return XCTFail("The cursor moves past it") }
        XCTAssertEqual(made.distance(from: made.startIndex, to: range.lowerBound), 12)

        var none: TextSelection?
        XCTAssertEqual(InvoiceEmailView.inserting("{coach}", into: "Thanks,\n", at: &none), "Thanks,\n{coach}", "No cursor yet: at the end")
    }
}
