import XCTest
@testable import BenchTalk

/// Money as the web reads and writes it, and the Finances fixture.
final class FinancesTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    /// The same cases as parseCents in app/utils/money.test.ts.
    func testParsingDollars() {
        XCTAssertNil(Money.parse("1.005"), "Three decimals isn't money")
        XCTAssertEqual(Money.parse("1.01"), 101)
        XCTAssertEqual(Money.parse("12.5"), 1250)
        XCTAssertEqual(Money.parse("12."), 1200)
        XCTAssertEqual(Money.parse(".5"), 50)
        XCTAssertEqual(Money.parse("0.07"), 7)
        XCTAssertEqual(Money.parse("$1,234.56"), 123_456)
        XCTAssertEqual(Money.parse(" 85 "), 8500)
        XCTAssertEqual(Money.parse("19.99"), 1999, "19.99 * 100 is 1998.9999999999998 as a float")
        XCTAssertNil(Money.parse("-5"))
        XCTAssertNil(Money.parse("abc"))
        XCTAssertNil(Money.parse(""))
        XCTAssertNil(Money.parse("."))
        XCTAssertNil(Money.parse("1e3"))
        XCTAssertNil(Money.parse("1.2.3"))
        XCTAssertNil(Money.parse("٣"), "Only ASCII digits")
        XCTAssertNil(Money.parse("99999999999999999999"))
    }

    func testACommaForTheDecimalPoint() {
        XCTAssertEqual(Money.parse(Money.normalized("85,50", decimalSeparator: ",")), 8550, "Not $8,550.00")
        XCTAssertEqual(Money.parse(Money.normalized("1.234,56", decimalSeparator: ",")), 123_456)
        XCTAssertEqual(Money.parse(Money.normalized("85.50", decimalSeparator: ".")), 8550)
        XCTAssertEqual(Money.parse(Money.normalized("1,234.56", decimalSeparator: ".")), 123_456)
    }

    func testFormatting() {
        XCTAssertEqual(Money.format(10235), "$102.35")
        XCTAssertEqual(Money.format(123_456_789), "$1,234,567.89")
        XCTAssertEqual(Money.format(0), "$0.00")
        XCTAssertEqual(Money.format(5), "$0.05")
        XCTAssertEqual(Money.format(-500), "-$5.00")
        XCTAssertEqual(Money.plain(10235), "102.35")
        XCTAssertEqual(Money.plain(7), "0.07")
        XCTAssertEqual(Money.signed(-6000), "−$60.00")
        for cents in [0, 1, 99, 100, 101, 1999, 123_456, 9_999_999] {
            XCTAssertEqual(Money.parse(Money.plain(cents)), cents, "Round trip \(cents)")
            XCTAssertEqual(Money.parse(Money.format(cents)), cents, "Round trip \(Money.format(cents))")
        }
    }

    @MainActor func testMariasFinances() throws {
        let finances = try JSONDecoder.api.decode(FamilyFinances.self, from: fixture("family-finances"))
        XCTAssertFalse(finances.multipleTeams)
        XCTAssertEqual(finances.methods.first?.label, "Venmo")
        let team = try XCTUnwrap(finances.teams.first)
        XCTAssertGreaterThan(team.owedCents, 0)
        let venmo = try XCTUnwrap(team.pay.accounts.first(where: \.isVenmo))
        XCTAssertEqual(venmo.payURL?.host(), "venmo.com")
        XCTAssertNil(team.pay.accounts.first(where: \.isZelle)?.payURL, "Zelle has nothing to open")
        let pending = try XCTUnwrap(team.pending.first, "The fixture has a payment waiting for the coach")
        XCTAssertEqual(pending.methodLabel, "Zelle")
        XCTAssertEqual(team.claim?.suggestedCents, team.owedCents - pending.amountCents, "What's owed beyond what they said they sent")
        XCTAssertEqual(Set(team.history.map(\.id)).count, team.history.count, "Rows have their own ids")
        XCTAssertTrue(team.history.contains { $0.amountCents < 0 && $0.text.hasPrefix("You paid") })
        XCTAssertTrue(team.invoices.contains { $0.status == "partPaid" && $0.isOpen })
        XCTAssertTrue(team.shares.contains { $0.kidName == "Ruby" })
    }

    @MainActor func testUnreadableRowsAreLeftOut() throws {
        let json = #"""
        {"teams":[{"teamId":"t","teamName":"Rockets","owedCents":100,
          "pay":{"note":"n","accounts":[{"id":"a","provider":"venmo","handle":"h","payUrl":"javascript:x"},{"id":"b"}]},
          "pending":[{"id":"c","amountCents":"oops"}],"claim":{"oops":1},
          "history":[{"id":"h","text":"You paid","occurredOn":"2026-11-20","amountCents":-100}]}]}
        """#
        let team = try XCTUnwrap(try JSONDecoder.api.decode(FamilyFinances.self, from: Data(json.utf8)).teams.first)
        XCTAssertEqual(team.pay.accounts.map(\.id), ["a"])
        XCTAssertNil(team.pay.accounts[0].payURL, "Only https links open")
        XCTAssertEqual(team.pending, [])
        XCTAssertNil(team.claim)
        XCTAssertEqual(team.history.count, 1)
    }
}
