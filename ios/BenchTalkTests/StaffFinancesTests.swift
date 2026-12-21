import XCTest
@testable import BenchTalk

/// The coach Finances tab (finances.overview, finances.record-payment): the
/// fixtures, and what the app sends for each action.
final class StaffFinancesTests: XCTestCase {
    private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try JSONDecoder.api.decode(T.self, from: Data(contentsOf: url))
    }

    func testTheDemoTab() throws {
        let tab = try fixture("team-finances", as: TeamFinances.self)
        XCTAssertEqual(tab.summary.map(\.id), ["balance", "owed", "staff", "dueBack"])
        XCTAssertEqual(tab.words.capitalFamilies, "Families")
        XCTAssertEqual(tab.toConfirm, tab.received.count + tab.claims.count)
        XCTAssertGreaterThan(tab.toConfirm, 0, "The demo has payments to confirm")
        let payment = try XCTUnwrap(tab.received.first)
        XCTAssertNotNil(payment.familyKey)
        XCTAssertNotNil(payment.matchHint)
        XCTAssertTrue(tab.families.contains { $0.key == payment.familyKey })
        XCTAssertEqual(tab.methods.first?.id, "venmo")
        XCTAssertTrue(tab.webPath.hasSuffix("/finances"))
        XCTAssertTrue(tab.people.contains { $0.type == "staff" })
    }

    func testOnePersonsPage() throws {
        let page = try fixture("team-finances-member", as: MemberFinances.self)
        XCTAssertFalse(page.isStaff)
        XCTAssertFalse(page.shares.isEmpty)
        XCTAssertEqual(page.payment.title, "Record a payment")
        XCTAssertNotNil(page.payment.receipt)
        let invoice = try XCTUnwrap(page.invoices?.sent.first)
        XCTAssertNotNil(invoice.payUrl)
        XCTAssertTrue(page.history.contains { $0.receipt != nil }, "Family payments can have a receipt sent")
        XCTAssertTrue(page.history.contains { !$0.canUndo }, "Shares can't be undone here")
    }

    private func sent(_ action: FinanceAction) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(action)) as? [String: Any])
    }

    func testWhatEachActionSends() throws {
        XCTAssertEqual(try sent(.recordReceived("p1", familyKey: "players:a")) as NSDictionary, ["action": "recordReceived", "paymentId": "p1", "familyKey": "players:a"])
        let claim = try sent(.confirmClaim("c1", amount: "60.00", method: "zelle", day: "2026-12-20", receipt: true, clientKey: "k"))
        XCTAssertEqual(claim["cents"] as? String, "60.00")
        XCTAssertEqual(claim["occurredOn"] as? String, "2026-12-20")
        XCTAssertEqual(claim["receipt"] as? Bool, true)
        // Undo's key comes from the entry, so two taps undo it once
        XCTAssertEqual(try sent(.undo("t1"))["clientKey"] as? String, "ios-undo-t1")
        let payment = try sent(.payment(amount: "200", method: "cash", day: "2026-12-21", siblings: ["player:b"], payerName: nil, memo: "at practice", receipt: false, clientKey: "k2"))
        XCTAssertEqual(payment["sibling"] as? [String], ["player:b"])
        XCTAssertNil(payment["payerName"], "Nothing typed: left out")
        XCTAssertEqual(try sent(.payBack(amount: "10", method: "venmo", day: "2026-12-21", memo: nil, clientKey: "k3"))["action"] as? String, "payBack")
    }

    @MainActor func testDaysAndAmounts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23))!
        XCTAssertEqual(ShortDay.iso(date, calendar: calendar), "2026-12-03")
        XCTAssertEqual(AmountField.cents("85.50"), 8550)
        XCTAssertNil(AmountField.cents("0"))
        XCTAssertNil(AmountField.cents("abc"))
    }
}
