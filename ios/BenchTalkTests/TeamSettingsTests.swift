import XCTest
@testable import BenchTalk

/// A team's Settings (settings.team, settings.staff): the fixture, and what the app sends.
final class TeamSettingsTests: XCTestCase {
    func testTheDemoTeamsSettings() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "team-settings", withExtension: "json", subdirectory: "fixtures"))
        let page = try JSONDecoder.api.decode(TeamSettings.self, from: Data(contentsOf: url))
        XCTAssertTrue(page.isOwner)
        XCTAssertNil(page.arrival.choices.first?.minutes, "No arrival time comes first")
        XCTAssertEqual(page.staff.members.filter(\.isOwner).count, 1)
        XCTAssertFalse(page.staff.members.first(where: \.isOwner)?.canChange ?? true, "The owner's own role stays put")
        XCTAssertEqual(page.staff.roles.map(\.id), ["coach", "assistant-coach", "team-manager"])
        XCTAssertNotNil(page.invite, "The owner can invite")
        XCTAssertFalse(page.invites.isEmpty)
        XCTAssertEqual(page.kind.current, .youth)
    }

    private func json(_ action: TeamSettingsAction) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(action)) as? [String: Any])
    }

    func testNoArrivalTimeIsLeftOut() throws {
        let body = try json(.arrival(game: 30, practice: nil))
        XCTAssertEqual(body["action"] as? String, "arriveDefaults")
        XCTAssertEqual(body["gameArriveMinutes"] as? Int, 30)
        XCTAssertNil(body["practiceArriveMinutes"], "The server reads a missing value as no arrival time")
    }

    func testStaffActionsUseTheWebsFieldNames() throws {
        XCTAssertEqual(try json(.setRole("u1", "team-manager")) as NSDictionary, ["action": "setRole", "userId": "u1", "role": "team-manager"])
        XCTAssertEqual(try json(.remove("u1")) as NSDictionary, ["action": "removeMember", "userId": "u1"])
        XCTAssertEqual(try json(.revoke("i1")) as NSDictionary, ["action": "revokeInvite", "inviteId": "i1"])
        XCTAssertEqual(try json(.invite(email: "a@b.co", role: "coach")) as NSDictionary, ["action": "invite", "email": "a@b.co", "role": "coach"])
        XCTAssertEqual(try json(.archive(false)) as NSDictionary, ["action": "unarchive"])
        XCTAssertEqual(try json(.kind(.adult)) as NSDictionary, ["action": "setKind", "kind": "adult"])
    }
}
