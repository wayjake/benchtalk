import XCTest
@testable import BenchTalk

/// The lineup planner (lineups.planner): the fixture, where each player is in
/// a quarter, and what the app sends for each change.
final class LineupTests: XCTestCase {
    private func page() throws -> LineupPage {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "team-lineup", withExtension: "json", subdirectory: "fixtures"))
        return try JSONDecoder.api.decode(LineupPage.self, from: Data(contentsOf: url))
    }

    func testTheDemoLineup() throws {
        let page = try page()
        XCTAssertEqual(page.format, "9v9")
        XCTAssertEqual(page.quarters.map(\.quarter), [1, 2, 3, 4])
        XCTAssertEqual(page.formations.first?.name, "3-3-2 Balanced")
        let goalkeeper = try XCTUnwrap(page.formations.first?.positions.first)
        XCTAssertEqual(goalkeeper.abbreviation, "GK")
        XCTAssertEqual(goalkeeper.across, 50)
        XCTAssertEqual(goalkeeper.down, 88)
        XCTAssertNil(page.quarters[0].changes, "Nothing changes going into the first quarter")
        XCTAssertNotNil(page.quarters[1].changes)
        XCTAssertNotNil(page.shareUrl)
        XCTAssertTrue(page.webPath.hasSuffix("/lineup"))
        XCTAssertEqual(page.plannedQuarters, [1, 2, 3, 4])
    }

    func testWhereEachPlayerIs() throws {
        let page = try page()
        let first = page.quarters[0]
        let mia = try XCTUnwrap(page.players.first { $0.name == "Mia Kim" })
        XCTAssertEqual(page.place(of: mia.id, in: first), .out(.injured))
        XCTAssertEqual(mia.quartersOut, 1)
        let ava = try XCTUnwrap(page.players.first { $0.name == "Ava Lopez" })
        XCTAssertEqual(page.place(of: ava.id, in: first), .field(3))
        XCTAssertEqual(page.label(3, in: first), "LB")
        XCTAssertEqual(page.label(42, in: first), "#42", "A number the formation doesn't have")
        // Everyone is somewhere: field, bench, out or still to place
        let placed = first.field.count + first.bench.count + first.out.count + page.unplaced(in: first).count
        XCTAssertEqual(placed, page.players.count)
    }

    func testAnUnknownReasonStillDecodes() throws {
        let json = #"{"playerId":"p1","reason":"suspended"}"#
        let out = try JSONDecoder.api.decode(LineupPage.Quarter.Out.self, from: Data(json.utf8))
        XCTAssertEqual(out.reason, .unknown)
        XCTAssertEqual(out.reason.label, "Out")
    }

    func testWhatTheAppSends() throws {
        func body(_ edit: LineupEdit) throws -> [String: AnyHashable] {
            let data = try JSONEncoder().encode(edit)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: AnyHashable])
        }
        XCTAssertEqual(try body(.assign("p1", to: 4, quarter: 2)), ["action": "assign", "playerId": "p1", "position": 4, "quarter": 2])
        XCTAssertEqual(try body(.out("p1", quarters: [4, 2], reason: .injured)), ["action": "out", "playerId": "p1", "quarters": [2, 4], "reason": "injured"])
        XCTAssertEqual(try body(.copy(from: 1, to: 2)), ["action": "copy", "from": 1, "to": 2])
        XCTAssertEqual(try body(.clear), ["action": "clear"])
    }

    func testShortNames() {
        XCTAssertEqual(shortName("Ava Martinez"), "Ava M.")
        XCTAssertEqual(shortName("Ava Maria Martinez"), "Ava M.")
        XCTAssertEqual(shortName("Ava"), "Ava")
    }
}
