import XCTest
@testable import BenchTalk

/// Expenses (finances.expenses): the fixtures, the share maths against the
/// server's, and what the app sends.
final class ExpenseTests: XCTestCase {
    private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try JSONDecoder.api.decode(T.self, from: Data(contentsOf: url))
    }

    func testTheDemoExpense() throws {
        let page = try fixture("team-finances-expense", as: ExpensePage.self)
        XCTAssertEqual(page.figures.map(\.id), ["shares", "collected", "owed", "paidOut"])
        XCTAssertTrue(page.refundable)
        XCTAssertEqual(page.refundableCents, 40_000)
        let shares = try XCTUnwrap(page.shares)
        XCTAssertEqual(shares.unitCents, 9_200, "Invoiced, so a full share is fixed")
        XCTAssertNotNil(shares.note)
        let settle = try XCTUnwrap(page.settle)
        XCTAssertFalse(settle.ready, "Nothing's been paid out in the demo")
        XCTAssertNotNil(settle.message)
        XCTAssertEqual(page.payOut.paidFrom.first?.id, "cash")
        XCTAssertNotNil(page.refundFamilies)
        XCTAssertFalse(page.edit.totalEditable)
        XCTAssertNotNil(page.edit.totalLocked)
        XCTAssertTrue(page.history.allSatisfy { !$0.canUndo }, "Invoicing can't be undone here")
    }

    func testNewExpenseOptions() throws {
        let options = try fixture("team-finances-expense-new", as: NewExpenseOptions.self)
        XCTAssertEqual(options.categories.count, 5)
        XCTAssertEqual(options.defaultCategory, "tournament")
        XCTAssertTrue(options.members.contains { $0.key.hasPrefix("staff:") && !$0.ticked }, "Staff start unticked")
        XCTAssertTrue(options.members.contains { $0.key.hasPrefix("player:") && $0.ticked })
    }

    /// The same results as shareTargets in app/utils/ledger.ts for these inputs
    func testShareMathMatchesTheServer() {
        XCTAssertEqual(ShareMath.split(totalCents: 110_000, weights: Array(repeating: 2, count: 12), dollar: true, unitCents: nil), Array(repeating: 9_200, count: 12))
        XCTAssertEqual(ShareMath.split(totalCents: 100_000, weights: [2, 2, 2, 1], dollar: false, unitCents: nil), [28_571, 28_571, 28_571, 14_286])
        XCTAssertEqual(ShareMath.split(totalCents: 100_000, weights: [2, 2, 2, 1], dollar: true, unitCents: nil), [28_600, 28_600, 28_600, 14_300])
        XCTAssertEqual(ShareMath.split(totalCents: 12_345, weights: [1, 1, 1], dollar: false, unitCents: nil), [4_115, 4_115, 4_115])
        XCTAssertEqual(
            ShareMath.split(totalCents: 99_999, weights: [2, 1, 2, 1, 2, 2, 1], dollar: false, unitCents: nil),
            [18_182, 9_091, 18_182, 9_091, 18_182, 18_182, 9_091]
        )
        XCTAssertEqual(ShareMath.split(totalCents: 50_000, weights: [2, 1], dollar: true, unitCents: 9_150), [9_200, 4_600], "A fixed share price wins over the total")
        XCTAssertEqual(ShareMath.split(totalCents: nil, weights: [2], dollar: true, unitCents: nil), [])
        XCTAssertEqual(ShareMath.split(totalCents: 10_000, weights: [], dollar: true, unitCents: nil), [])
    }

    private func sent(_ body: ExpenseBody) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    @MainActor
    func testWhoSharesItIsSentAsTheWebsFormIs() throws {
        let members = [
            ShareMember(key: "player:a", name: "Ava", detail: nil, guest: false, ticked: true),
            ShareMember(key: "player:b", name: "Ben", detail: nil, guest: false, ticked: true, half: true),
            ShareMember(key: "staff:s", name: "Sam", detail: nil, guest: false, ticked: false),
        ]
        let rows = members.map(SharePick.init)
        let split = try sent(.action("shares", ShareEditor.fields(rows, mode: "split")))
        XCTAssertEqual(split["action"] as? String, "shares")
        XCTAssertEqual(split["share"] as? [String], ["player:a", "player:b"])
        XCTAssertEqual(split["weight:player:a"] as? Int, 2)
        XCTAssertEqual(split["weight:player:b"] as? Int, 1)
        XCTAssertNil(split["weight:staff:s"])

        var fixed = rows
        fixed[0].amount = "49.50"
        fixed[1].amount = "0"
        XCTAssertNil(ShareEditor.problem(fixed, mode: "fixed"), "Zero is an amount")
        let sentFixed = try sent(ExpenseBody(ShareEditor.fields(fixed, mode: "fixed")))
        XCTAssertEqual(sentFixed["amount:player:a"] as? String, "49.50")
        fixed[1].amount = "abc"
        XCTAssertNotNil(ShareEditor.problem(fixed, mode: "fixed"))
        XCTAssertEqual(ShareEditor.problem(rows.map { var row = $0; row.ticked = false; return row }, mode: "split"), "Pick who shares it.")
    }

    func testEmptyTextIsLeftOut() throws {
        var body = ExpenseBody.action("expense", ["cents": .text("310")])
        body.text("memo", "  ")
        body.text("feeCents", nil)
        body["refundable"] = .flag(true)
        let json = try sent(body)
        XCTAssertNil(json["memo"])
        XCTAssertNil(json["feeCents"])
        XCTAssertEqual(json["refundable"] as? Bool, true)
        XCTAssertEqual(json["cents"] as? String, "310")
    }

    func testGameLabel() {
        XCTAssertTrue(ExpenseGame(id: "g", opponent: nil, gameDate: "2026-12-05").label.hasSuffix("vs TBD"))
    }
}
