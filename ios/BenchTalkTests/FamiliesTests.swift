import XCTest
@testable import BenchTalk

/// The staff Families screen (roster.families): the fixtures and what the app
/// sends when it invites or saves a household.
final class FamiliesTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    private func object(_ value: some Encodable) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    func testTheDemoFamilies() throws {
        let families = try JSONDecoder.api.decode(TeamFamilies.self, from: fixture("team-families"))
        XCTAssertFalse(families.adult)
        XCTAssertTrue(families.isOwner)
        XCTAssertTrue(families.missing.isEmpty)
        XCTAssertNil(families.inviteAll, "Everyone has had an invite")
        XCTAssertTrue(families.words.summary.hasPrefix("9 of 12"))

        let lopez = try XCTUnwrap(families.households.first { $0.email == "maria.lopez@example.com" })
        XCTAssertEqual(lopez.name, "Ava Lopez & Ruby Lopez")
        XCTAssertEqual(lopez.players.count, 2)
        let maria = try XCTUnwrap(lopez.parents.first)
        XCTAssertEqual(maria.badge, ToneText(text: "On the app", tone: "success"))
        XCTAssertNil(maria.invite, "On the app: nothing to invite")
        XCTAssertEqual(maria.role?.current, "parent", "The owner can give her a team role")
        XCTAssertEqual(maria.role?.choices.map(\.value), ["parent", "coach", "assistant-coach", "team-manager"])

        let johan = try XCTUnwrap(families.households.flatMap(\.parents).first { $0.email == "johan.l@example.com" })
        XCTAssertEqual(johan.invite, InviteButton(label: "Resend", primary: false))
        XCTAssertNotNil(johan.inviteUrl, "A pending invite's link can be shared")
        XCTAssertNotNil(johan.invitedAt)
        XCTAssertNil(johan.role, "Not on the app yet")
    }

    func testOneFamily() throws {
        let family = try JSONDecoder.api.decode(FamilyDetail.self, from: fixture("team-family"))
        XCTAssertEqual(family.label, "Lopez (Ava, Ruby)")
        XCTAssertEqual(family.parentNames, "Maria Lopez")
        XCTAssertEqual(family.notes.count, 2)
        XCTAssertEqual(family.notes.email, "maria.lopez@example.com")
        XCTAssertFalse(family.key.isEmpty, "Message starts the thread with this")
        XCTAssertFalse(family.key.contains("@"), "Keys never carry the email")
        let game = try XCTUnwrap(family.upcoming.first)
        XCTAssertEqual(game.title, "vs Canyon Comets")
        XCTAssertEqual(game.answers.map(\.text), ["Ava: No answer", "Ruby: No answer"])
        XCTAssertEqual(family.announcements.count, 1)
    }

    func testTheHouseholdForms() throws {
        let kim = try JSONDecoder.api.decode(HouseholdForm.self, from: fixture("team-family-household"))
        XCTAssertFalse(kim.isNew)
        XCTAssertEqual(kim.guardians.map(\.name), ["Jordan Kim", "Alex Kim"])
        XCTAssertTrue(kim.guardians.allSatisfy(\.onApp))
        XCTAssertEqual(kim.playerIds.count, 1)
        XCTAssertNotNil(kim.words.deleteHint)
        XCTAssertEqual(Set(kim.newGuardianRoleHints.keys), ["parent", "coach", "assistant-coach", "team-manager"])

        let new = try JSONDecoder.api.decode(HouseholdForm.self, from: fixture("team-family-household-new"))
        XCTAssertTrue(new.isNew)
        XCTAssertTrue(new.guardians.isEmpty)
        XCTAssertEqual(new.playerIds.count, 1, "Started from a player")
        XCTAssertNil(new.words.deleteHint)
        XCTAssertNotNil(FormDates.day(new.suggestedGuestUntil))

        let saved = try JSONDecoder.api.decode(HouseholdSaved.self, from: fixture("team-family-household-saved"))
        XCTAssertEqual(saved.emails, ["elena.reyes@example.com"])
        XCTAssertNotNil(saved.message)

        let invited = try JSONDecoder.api.decode(InvitesSent.self, from: fixture("team-families-invite"))
        XCTAssertEqual(invited.outcomes.first?.result, "link-only")
        XCTAssertNotNil(invited.outcomes.first?.url)
    }

    func testInvitingOneOrEveryone() throws {
        let one = try object(InviteBody.one("a@example.com"))
        XCTAssertEqual(one as NSDictionary, ["email": "a@example.com"])
        let all = try object(InviteBody.everyone)
        XCTAssertEqual(all as NSDictionary, ["all": true])
    }

    func testSavingAHousehold() throws {
        let body = FamilyHouseholdBody(
            guardians: [
                .init(originalEmail: "a@example.com", name: "Ann", email: "a@example.com", phone: "", remove: false, role: nil),
                .init(originalEmail: nil, name: "Ben", email: "b@example.com", phone: "555", remove: false, role: "assistant-coach"),
            ],
            playerIds: ["p1"],
            guests: [.init(playerId: "p1", guest: true, lastDay: "2026-12-27")],
            invite: true
        )
        let json = try object(body)
        XCTAssertEqual(json["invite"] as? Bool, true)
        XCTAssertEqual(json["playerIds"] as? [String], ["p1"])
        let guardians = try XCTUnwrap(json["guardians"] as? [[String: Any]])
        XCTAssertTrue(guardians[0]["originalEmail"] as? String == "a@example.com")
        XCTAssertNil(guardians[0]["role"], "A non-owner's save leaves roles alone")
        XCTAssertNil(guardians[1]["originalEmail"], "A new one has none")
        XCTAssertEqual(guardians[1]["role"] as? String, "assistant-coach")
        let guests = try XCTUnwrap(json["guests"] as? [[String: Any]])
        XCTAssertEqual(guests.first?["lastDay"] as? String, "2026-12-27")
    }
}
