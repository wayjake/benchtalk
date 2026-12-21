import XCTest
@testable import BenchTalk

/// The staff Tasks screens (tasks.staff): the fixtures, the filter chips and
/// what the app sends.
final class StaffTasksTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    private func object(_ value: some Encodable) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    func testTheDemoBoard() throws {
        let board = try JSONDecoder.api.decode(TeamTasks.self, from: fixture("team-tasks"))
        XCTAssertFalse(board.adult)
        XCTAssertEqual(board.toConfirm, 4)
        XCTAssertEqual(board.tasks.count, 3)
        let fee = try XCTUnwrap(board.tasks.first { $0.title == "Pay the $85 uniform fee" })
        XCTAssertTrue(fee.coachConfirms)
        XCTAssertEqual(fee.due?.text, "Due Dec 5")
        XCTAssertEqual(fee.waiting, 4)
        XCTAssertEqual(fee.progress, Double(fee.done) / Double(fee.assigned), accuracy: 0.001)
        XCTAssertEqual(board.words.capitalFamilies, "Families")

        let lopez = try XCTUnwrap(board.families.first)
        XCTAssertEqual(lopez.label, "Maria Lopez")
        XCTAssertEqual(lopez.message.map(\.button), ["Message"])
        let ava = try XCTUnwrap(lopez.players.first { $0.name == "Ava Lopez" })
        XCTAssertEqual(ava.marks.map(\.taskId), board.tasks.map(\.id), "A mark per task, in the board's order")
        XCTAssertTrue(ava.marks.contains { $0.state == .waiting })
    }

    func testOneTask() throws {
        let detail = try JSONDecoder.api.decode(TaskDetail.self, from: fixture("team-task"))
        XCTAssertEqual(detail.startFilter, "confirm", "Something waits on a coach")
        XCTAssertEqual(detail.filters.map(\.value), ["confirm", "open", "done", "all"])
        XCTAssertEqual(detail.rows(for: "confirm").map(\.state), [.waiting])
        XCTAssertEqual(detail.rows(for: "done").count, 1)
        XCTAssertEqual(detail.rows(for: "all").count, detail.rows.count)
        let grace = try XCTUnwrap(detail.rows.first { $0.confirmed })
        XCTAssertEqual(grace.coachDone?.text, "Confirmed by Dana Wells")
        XCTAssertNotNil(grace.coachDone?.at, "SQLite's time reads as a date")
        XCTAssertNotNil(grace.familyDone)
    }

    func testAStateFromALaterServerReadsAsOpen() throws {
        let json = #"{"taskId":"t1","state":"snoozed","confirmed":false,"via":null,"label":"Snoozed"}"#
        let mark = try JSONDecoder.api.decode(TaskMark.self, from: Data(json.utf8))
        XCTAssertEqual(mark.state, .unknown)
        let detailJSON = #"{"task":{"id":"t1","title":"T"},"summary":{"assigned":1,"done":0,"waiting":0,"open":1},"rows":[{"playerId":"p1","name":"Ava","jerseyNumber":null,"family":null,"state":"snoozed","confirmed":false,"via":null,"status":"?","familyDone":null,"coachDone":null,"note":null}]}"#
        let detail = try JSONDecoder.api.decode(TaskDetail.self, from: Data(detailJSON.utf8))
        XCTAssertEqual(detail.rows(for: "open").count, 1)
    }

    func testANewTaskSendsWhoItsForAndClearsWhatsEmpty() throws {
        let body = TaskBody(title: "Bring a bottle", details: nil, link: nil, dueDate: "2026-12-30", perFamily: false, coachConfirms: true, everyone: false, playerIds: ["p1"])
        let sent = try object(body)
        XCTAssertEqual(sent["everyone"] as? Bool, false)
        XCTAssertEqual(sent["playerIds"] as? [String], ["p1"])
        // Sent as null, so an edit clears them
        XCTAssertTrue(sent["details"] is NSNull)
        XCTAssertTrue(sent["link"] is NSNull)
        XCTAssertEqual(sent["dueDate"] as? String, "2026-12-30")
    }

    func testAnEditLeavesWhoItsForOut() throws {
        let body = TaskBody(title: "T", details: "D", link: nil, dueDate: nil, perFamily: true, coachConfirms: false, everyone: nil, playerIds: nil)
        let sent = try object(body)
        XCTAssertNil(sent["everyone"])
        XCTAssertNil(sent["playerIds"])
        XCTAssertTrue(sent["dueDate"] is NSNull)
    }

    func testMessageAndRemind() throws {
        let message = try JSONDecoder.api.decode(TaskMessage.self, from: fixture("team-task-message"))
        XCTAssertTrue(message.draft?.hasPrefix("Hi Maria!") == true)
        let form = try JSONDecoder.api.decode(RemindForm.self, from: fixture("team-tasks-remind"))
        XCTAssertFalse(form.families.isEmpty)
        XCTAssertEqual(form.defaults.subject, "Still to do")
        XCTAssertNotNil(form.redirectedTo, "Outside production")
        let reminded = try JSONDecoder.api.decode(TasksReminded.self, from: fixture("team-tasks-reminded"))
        XCTAssertEqual(reminded.message, "Messaged 2 families.")
        let change = try object(TaskPlayersBody(change: .unconfirm, playerIds: ["p1"]))
        XCTAssertEqual(change["change"] as? String, "unconfirm")
    }
}
