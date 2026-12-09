import XCTest
@testable import BenchTalk

/// The To do fixture as the app reads it, and the rules each row follows.
final class TodoTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    @MainActor func testMariasList() throws {
        let list = try JSONDecoder.api.decode(FamilyTodoList.self, from: fixture("family-tasks"))
        XCTAssertEqual(list.today, "2026-12-09")
        XCTAssertFalse(list.multipleTeams)
        let fees = list.tasks.filter { $0.title == "Pay the $85 uniform fee" }
        XCTAssertEqual(fees.count, 2, "Once per kid")
        XCTAssertEqual(Set(fees.map(\.taskId)).count, 1)
        XCTAssertEqual(Set(fees.map(\.id)).count, 2, "Rows have their own ids")
        let conduct = try XCTUnwrap(list.tasks.first { $0.title == "Sign the player code of conduct" })
        XCTAssertEqual(conduct.playerIds.count, 2, "Once for the family")
        XCTAssertEqual(conduct.kidNames, [])
        XCTAssertEqual(conduct.linkLabel, "example.com")
        XCTAssertEqual(list.tasks.filter { $0.state == .open }.count, 3)
    }

    @MainActor func testABadLinkOrStateKeepsTheTask() throws {
        let json = #"""
        {"today":"2026-12-09","tasks":[
          {"taskId":"t1","playerIds":["p1"],"title":"Sign it","link":"javascript:alert(1)","state":"snoozed"},
          {"taskId":"t2","title":"No players"}
        ]}
        """#
        let list = try JSONDecoder.api.decode(FamilyTodoList.self, from: Data(json.utf8))
        XCTAssertEqual(list.tasks.map(\.id), ["t1:p1"], "A row the app can't check off is left out; the id is made when missing")
        XCTAssertNil(list.tasks[0].link, "Only http(s) links")
        XCTAssertEqual(list.tasks[0].state, .open)
    }

    func testDueLabels() {
        XCTAssertEqual(ScheduleFormat.due("2026-12-05", today: "2026-12-09").text, "Due Dec 5")
        XCTAssertTrue(ScheduleFormat.due("2026-12-05", today: "2026-12-09").overdue)
        XCTAssertFalse(ScheduleFormat.due("2026-12-09", today: "2026-12-09").overdue, "Due today isn't overdue")
        XCTAssertEqual(ScheduleFormat.due("2027-01-15", today: "2026-12-09").text, "Due Jan 15, 2027")
    }
}
