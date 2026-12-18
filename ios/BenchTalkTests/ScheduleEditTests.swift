import XCTest
@testable import BenchTalk

/// Adding and editing the schedule (schedule.staff): the forms' fixtures, and
/// what the app sends, in the server's words whatever the phone's settings.
final class ScheduleEditTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheGameForms() throws {
        let edit = try JSONDecoder.api.decode(GameForm.self, from: fixture("team-game-form"))
        XCTAssertNotNil(edit.id)
        XCTAssertEqual(edit.values.homeAway, "home")
        XCTAssertNotNil(edit.values.coachNotes)
        XCTAssertNotNil(edit.notify?.hint)
        // The team default comes first and follows the default (nil); then none (0)
        XCTAssertNil(edit.arriveOptions.first?.minutes)
        XCTAssertEqual(edit.arriveOptions[1].minutes, 0)

        let fresh = try JSONDecoder.api.decode(GameForm.self, from: fixture("team-game-form-new"))
        XCTAssertNil(fresh.id)
        XCTAssertNil(fresh.notify)
        // From a tournament's page: in it, on its first day
        let cup = try XCTUnwrap(fresh.tournaments.first)
        XCTAssertEqual(fresh.values.tournamentId, cup.id)
        XCTAssertEqual(fresh.values.date, cup.startDate)
    }

    func testThePracticeForms() throws {
        let fresh = try JSONDecoder.api.decode(PracticeForm.self, from: fixture("team-practice-form-new"))
        XCTAssertNil(fresh.id)
        XCTAssertEqual(fresh.series?.repeatKind, "weekly")
        XCTAssertEqual(fresh.series?.weekdays, [2, 4])
        XCTAssertNil(fresh.statusChange)

        let edit = try JSONDecoder.api.decode(PracticeForm.self, from: fixture("team-practice-form"))
        XCTAssertTrue(edit.weekly)
        XCTAssertNil(edit.series)
        // The seed's practice is cancelled: the sheet restores it, and no change notice is offered
        XCTAssertTrue(edit.cancelled)
        XCTAssertEqual(edit.statusChange?.to, "scheduled")
        XCTAssertEqual(edit.statusChange?.title, "Practice is back on")
        XCTAssertNil(edit.notify)
    }

    func testTheTournamentPage() throws {
        let page = try JSONDecoder.api.decode(TournamentPage.self, from: fixture("team-tournament"))
        XCTAssertFalse(page.games.isEmpty)
        XCTAssertTrue(page.games.allSatisfy { $0.title.hasPrefix("vs ") })
        XCTAssertTrue(page.webPath.contains("/tournaments/"))
        XCTAssertNil(page.note)
    }

    func testDaysAndTimesAreWrittenTheServersWay() throws {
        let day = try XCTUnwrap(FormDates.day("2027-03-06"))
        XCTAssertEqual(FormDates.iso(day), "2027-03-06")
        let time = try XCTUnwrap(FormDates.time("17:05", on: day))
        XCTAssertEqual(FormDates.hhmm(time), "17:05")
        XCTAssertNil(FormDates.time("5pm"))
        XCTAssertNil(FormDates.text("  \n "))
        XCTAssertEqual(FormDates.text(" Field 2 "), "Field 2")
    }

    func testFollowingTheTeamDefaultSendsNoArrival() throws {
        let body = GameBody(opponent: "Eagles", date: "2027-03-06", homeAway: "home", arriveMinutes: nil)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
        XCTAssertNil(json["arriveMinutes"])
        XCTAssertNil(json["notifyFamilies"])
        let none = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(GameBody(opponent: "Eagles", date: "2027-03-06", homeAway: "home", arriveMinutes: 0))) as? [String: Any])
        XCTAssertEqual(none["arriveMinutes"] as? Int, 0)
        let practice = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(NewPracticeBody(repeat: "weekly", startDate: "2027-03-01", weekdays: [2, 4]))) as? [String: Any])
        XCTAssertEqual(practice["repeat"] as? String, "weekly")
        XCTAssertEqual(practice["weekdays"] as? [Int], [2, 4])
    }
}
