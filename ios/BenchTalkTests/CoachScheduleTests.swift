import XCTest
@testable import BenchTalk

/// The coach Schedule and event page: their fixtures, and what an unknown
/// row or a missing field does.
final class CoachScheduleTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheSchedule() throws {
        let schedule = try JSONDecoder.api.decode(TeamSchedule.self, from: fixture("team-schedule"))
        XCTAssertFalse(schedule.upcoming.isEmpty)
        XCTAssertFalse(schedule.past.isEmpty)
        XCTAssertNotNil(schedule.webPaths.addGame)

        let events = schedule.upcoming.compactMap { item -> TeamSchedule.Event? in
            if case .event(let event) = item { return event }
            return nil
        }
        let tournaments = schedule.upcoming.compactMap { item -> TeamSchedule.Tournament? in
            if case .tournament(let tournament) = item { return tournament }
            return nil
        }
        XCTAssertEqual(tournaments.count, 1)
        let game = try XCTUnwrap(events.first { $0.type == .game })
        XCTAssertEqual(game.tournament?.name, tournaments.first?.name)
        XCTAssertNotNil(game.coachNotes)
        XCTAssertEqual(game.expenses.first?.cents, 8500)
        XCTAssertNotNil(game.lineupPath)
        XCTAssertEqual(game.jobs.first?.summary, "Halftime snacks: 1 open")
        // A cancelled practice has no RSVPs to count
        XCTAssertTrue(events.filter(\.cancelled).allSatisfy { $0.rsvps == nil })
    }

    func testAnUnknownKindOfRowIsLeftOut() throws {
        let json = #"""
        {"today":"2026-12-15","upcoming":[
          {"kind":"somethingNew","somethingNew":{"id":"x"}},
          {"kind":"tournament","tournament":{"id":"t","name":"Cup","startDate":"2026-12-20","endDate":"2026-12-21","location":null,"games":0,
           "webPath":"/dashboard/team/abc/tournaments/t"}}
        ],"past":[]}
        """#
        let schedule = try JSONDecoder.api.decode(TeamSchedule.self, from: Data(json.utf8))
        XCTAssertEqual(schedule.upcoming.map(\.id), ["tournament-t"])
        XCTAssertNil(schedule.webPaths.addGame)
    }

    func testTheEventPage() throws {
        let page = try JSONDecoder.api.decode(StaffEvent.self, from: fixture("team-event"))
        XCTAssertEqual(page.event.type, .game)
        XCTAssertTrue(page.canAnswer)
        XCTAssertFalse(page.players.isEmpty)
        XCTAssertFalse(page.jobs.isEmpty)
        XCTAssertTrue(page.assignable.contains { $0.kind == .family })
        XCTAssertTrue(page.assignable.contains { $0.kind == .staff })
        XCTAssertTrue(page.webPath.hasPrefix("/dashboard/team/"))
        XCTAssertNil(page.message)
    }

    func testAReminderAnswerCarriesItsMessage() throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture("team-event")) as? [String: Any])
        object["message"] = "Reminded 2 people."
        let page = try JSONDecoder.api.decode(StaffEvent.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(page.message, "Reminded 2 people.")
    }

    func testNoReplyIsNil() throws {
        let json = #"{"id":"p","name":"Ava","jerseyNumber":null,"status":null,"answeredBy":null,"onApp":false}"#
        let player = try JSONDecoder.api.decode(StaffEvent.Player.self, from: Data(json.utf8))
        XCTAssertNil(player.status)
    }

    func testRemind() throws {
        let reminder = try JSONDecoder.api.decode(EventReminder.self, from: fixture("team-event-remind"))
        XCTAssertTrue(reminder.open)
        XCTAssertFalse(reminder.families.isEmpty)
        XCTAssertFalse(reminder.subject.isEmpty)
        let done = try JSONDecoder.api.decode(Reminded.self, from: fixture("team-event-reminded"))
        XCTAssertEqual(done.messaged, 1)
    }

    func testAJobIsSentAsTheWebFormSendsIt() throws {
        let fields = JobFields(title: "Snacks", details: nil, timing: "during", mode: "volunteer", spots: 2)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(fields)) as? [String: Any])
        XCTAssertEqual(object["title"] as? String, "Snacks")
        XCTAssertEqual(object["spots"] as? Int, 2)
        XCTAssertNil(object["details"] as? String)
    }
}
