import XCTest
@testable import BenchTalk

/// The coach side: Home's fixture, and which team it opens on.
final class CoachTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    @MainActor func testTeamHome() throws {
        let home = try JSONDecoder.api.decode(TeamHome.self, from: fixture("team-home"))
        XCTAssertEqual(home.team.name, "Riverside Rockets")
        let next = try XCTUnwrap(home.nextGame)
        XCTAssertEqual(next.title, "vs \(next.opponent ?? "")")
        XCTAssertNotNil(next.lineup)
        XCTAssertNotNil(next.rsvps)
        XCTAssertEqual(next.arriveBy, "08:30")
        XCTAssertFalse(home.needsYou.isEmpty)
        XCTAssertTrue(home.needsYou.allSatisfy { $0.webPath.hasPrefix("/dashboard/team/\(home.team.code)") })
        XCTAssertTrue(home.needsYou.contains { $0.kind == .unread && $0.targetId != nil })
    }

    func testRSVPSummary() throws {
        let counts = try JSONDecoder.api.decode(TeamHome.Counts.self, from: Data(#"{"yes":5,"no":1,"maybe":0,"none":6}"#.utf8))
        XCTAssertEqual(counts.summary, "5 going · 1 can't · 6 haven't answered")
    }

    func testAnUnknownNeedsYouStillShows() throws {
        let json = #"{"key":"x","kind":"somethingNew","title":"Something new","detail":null,"id":null,"webPath":"/dashboard/team/abc"}"#
        let item = try JSONDecoder.api.decode(TeamHome.NeedsYou.self, from: Data(json.utf8))
        XCTAssertEqual(item.kind, .unknown)
        XCTAssertEqual(item.title, "Something new")
    }

    @MainActor func testTheTeamItOpensOn() throws {
        let me = try JSONDecoder.api.decode(Me.self, from: Data(#"""
        {"user":{"id":"u","email":"c@example.com","name":"Sam Ortega"},"staff":[
          {"id":"t1","code":"aaaaaaa","name":"Rockets"},{"id":"t2","code":"bbbbbbb","name":"Comets"}],"family":[]}
        """#.utf8))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CoachTests-\(UUID().uuidString)"))
        let tokens = MemoryTokenStore()
        let api = APIClient(client: ClientInfo(version: "0.14.0", build: "16", apiBase: URL(string: "https://stub.test")!), tokens: tokens)
        let app = AppModel(api: api, tokens: tokens, defaults: defaults)
        XCTAssertEqual(app.staffTeam(for: me)?.code, "aaaaaaa", "The first team")
        app.lastPick = .staff(teamCode: "bbbbbbb")
        XCTAssertEqual(app.staffTeam(for: me)?.code, "bbbbbbb", "The one picked last")
        app.lastPick = .staff(teamCode: "gone000")
        XCTAssertEqual(app.staffTeam(for: me)?.code, "aaaaaaa", "A team they've left falls back to the first")
    }
}
