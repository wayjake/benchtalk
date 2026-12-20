import XCTest
@testable import BenchTalk

/// The family schedule's words and its RSVP rule, against a stubbed server.
final class ScheduleTests: XCTestCase {
    func testTimes() {
        XCTAssertEqual(ScheduleFormat.time("09:00"), "9:00 AM")
        XCTAssertEqual(ScheduleFormat.time("00:15"), "12:15 AM")
        XCTAssertEqual(ScheduleFormat.time("12:00"), "12:00 PM")
        XCTAssertEqual(ScheduleFormat.time("17:30"), "5:30 PM")
        XCTAssertNil(ScheduleFormat.time(nil))
        XCTAssertNil(ScheduleFormat.time("soon"))
        // As the web writes them: one AM/PM when both ends share it
        XCTAssertEqual(ScheduleFormat.timeRange("17:30", "19:00"), "5:30 – 7:00 PM")
        XCTAssertEqual(ScheduleFormat.timeRange("11:00", "12:30"), "11:00 AM – 12:30 PM")
        XCTAssertEqual(ScheduleFormat.timeRange("17:30", nil), "5:30 PM")
        XCTAssertEqual(ScheduleFormat.eventTime(.game, start: "08:30", end: "10:00"), "8:30 AM")
    }

    func testDays() {
        XCTAssertEqual(ScheduleFormat.weekdayShort("2026-12-12"), "SAT")
        XCTAssertEqual(ScheduleFormat.dayOfMonth("2026-12-12"), "12")
        XCTAssertEqual(ScheduleFormat.longDate("2026-12-12"), "Saturday, December 12")
        XCTAssertEqual(ScheduleFormat.shortDate("2026-12-12"), "Sat, Dec 12")
        XCTAssertEqual(ScheduleFormat.dateSpan("2026-12-12", "2026-12-13"), "Dec 12 – 13")
        XCTAssertEqual(ScheduleFormat.dateSpan("2026-12-31", "2027-01-01"), "Dec 31 – Jan 1")
        XCTAssertEqual(ScheduleFormat.dateSpan("2026-12-12", "2026-12-12"), "Dec 12")
        // From the server's today, whatever the phone's clock says
        XCTAssertEqual(ScheduleFormat.relative("2026-12-08", today: "2026-12-08"), "Today")
        XCTAssertEqual(ScheduleFormat.relative("2026-12-09", today: "2026-12-08"), "Tomorrow")
        XCTAssertNil(ScheduleFormat.relative("2026-12-10", today: "2026-12-08"))
        XCTAssertEqual(ScheduleFormat.timing(.during, .game), "during the game")
        XCTAssertEqual(ScheduleFormat.timing(.after, .practice), "after practice")
    }

    func testTournamentsSitAboveTheirFirstDay() throws {
        let json = #"""
        {"today":"2026-12-08","kids":[],"guestTeams":[],
         "tournaments":[{"id":"cup","teamId":"t","name":"Cup","startDate":"2026-12-12","endDate":"2026-12-13","games":1}],
         "events":[
          {"key":"practice-1","type":"practice","id":"1","teamId":"t","date":"2026-12-10","title":"Practice","cancelled":false,"canAnswer":true},
          {"key":"game-2","type":"game","id":"2","teamId":"t","date":"2026-12-12","title":"vs Rays","cancelled":false,"canAnswer":true}
         ]}
        """#
        let schedule = try JSONDecoder.api.decode(FamilySchedule.self, from: Data(json.utf8))
        XCTAssertEqual(ScheduleItem.list(schedule, leaving: nil).map(\.id), ["practice-1", "tournament-cup", "game-2"])
        // The next game shows on its own above the list
        XCTAssertEqual(ScheduleItem.list(schedule, leaving: "game-2").map(\.id), ["practice-1", "tournament-cup"])
    }

    func testNextGameIsTheServersPick() throws {
        let events = #"""
          {"key":"game-1","type":"game","id":"1","teamId":"t","date":"2026-12-08","time":"09:30","title":"vs Rays","cancelled":false,"canAnswer":true},
          {"key":"game-2","type":"game","id":"2","teamId":"t","date":"2026-12-12","title":"vs Comets","cancelled":false,"canAnswer":true}
        """#
        func decode(_ tail: String) throws -> FamilySchedule {
            try JSONDecoder.api.decode(FamilySchedule.self, from: Data(#"{"today":"2026-12-08","kids":[],"guestTeams":[],"tournaments":[],"events":[\#(events)]\#(tail)}"#.utf8))
        }
        // This morning's game is over, so the server names the next one
        XCTAssertEqual(try decode(#","nextGameKey":"game-2""#).nextGame?.key, "game-2")
        XCTAssertNil(try decode(#","nextGameKey":null"#).nextGame)
        // A server that doesn't send it: the first game, as before
        XCTAssertEqual(try decode("").nextGame?.key, "game-1")
    }

    // MARK: RSVP against a stubbed server

    private let schedule = #"""
    {"today":"2026-12-08","kids":[{"playerId":"p1","name":"Ava Lopez","teamId":"t","teamName":"Rockets","teamKind":"youth"}],
     "guestTeams":[],"tournaments":[],
     "events":[{"key":"game-g1","type":"game","id":"g1","teamId":"t","date":"2026-12-12","title":"vs Rays","cancelled":false,"canAnswer":true,
       "players":[{"playerId":"p1","answer":{"status":"maybe","byMe":false,"byName":"Chris"}}],"changes":[],"jobs":[]}]}
    """#

    @MainActor private func model(tokens: MemoryTokenStore) -> (AppModel, ScheduleModel) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        let api = APIClient(
            client: ClientInfo(version: "0.2.0", build: "2", apiBase: URL(string: "https://stub.test")!),
            tokens: tokens,
            session: URLSession(configuration: configuration)
        )
        let defaults = UserDefaults(suiteName: "ScheduleTests-\(UUID().uuidString)")!
        defaults.set(true, forKey: AppModel.Keys.installed)
        let app = AppModel(api: api, tokens: tokens, defaults: defaults)
        return (app, ScheduleModel(app: app))
    }

    @MainActor private func answer(_ model: ScheduleModel) -> RSVPAnswer? {
        model.schedule?.events.first?.players.first?.answer
    }

    @MainActor func testAnAnswerShowsAtOnceAndStays() async throws {
        StubServer.routes = ["/api/v1/family/schedule": (200, schedule)]
        let tokens = MemoryTokenStore()
        tokens.save("bt1_good")
        let (_, model) = model(tokens: tokens)
        await model.load()
        XCTAssertEqual(answer(model)?.byName, "Chris")

        StubServer.routes["/api/v1/rsvps"] = (200, #"{"rsvp":{"playerId":"p1","eventType":"game","eventId":"g1","status":"yes"}}"#)
        let event = try XCTUnwrap(model.schedule?.events.first)
        await model.answer(.yes, playerId: "p1", event: event)
        XCTAssertEqual(answer(model), RSVPAnswer(status: .yes, byMe: true, byName: nil))
        XCTAssertNil(model.actionError)
    }

    @MainActor func testARefusedAnswerPutsTheOldOneBack() async throws {
        StubServer.routes = ["/api/v1/family/schedule": (200, schedule)]
        let tokens = MemoryTokenStore()
        tokens.save("bt1_good")
        let (_, model) = model(tokens: tokens)
        await model.load()

        StubServer.routes["/api/v1/rsvps"] = (400, #"{"error":{"code":"bad_request","message":"That event is over or cancelled."}}"#)
        let event = try XCTUnwrap(model.schedule?.events.first)
        await model.answer(.no, playerId: "p1", event: event)
        XCTAssertEqual(answer(model)?.status, .maybe)
        XCTAssertEqual(model.actionError, "That event is over or cancelled.")
    }

    @MainActor func testSignedOutFromTheScheduleToo() async {
        StubServer.routes = ["/api/v1/family/schedule": (401, #"{"error":{"code":"unauthorized","message":"Sign in again."}}"#)]
        let tokens = MemoryTokenStore()
        tokens.save("bt1_revoked")
        let (app, model) = model(tokens: tokens)
        await model.load()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertNil(tokens.read())
    }
}
