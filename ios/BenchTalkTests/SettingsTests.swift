import XCTest
@testable import BenchTalk

/// The Settings fixture as the app reads it.
final class SettingsTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    @MainActor func testTheAccount() throws {
        let account = try JSONDecoder.api.decode(Account.self, from: fixture("account"))
        XCTAssertEqual(account.name, "Sam Ortega")
        let team = try XCTUnwrap(account.notifications.first)
        XCTAssertEqual(team.kind, "team")
        XCTAssertTrue(team.locked)
        XCTAssertNil(team.email, "Team announcements never come by email")
        let venmo = try XCTUnwrap(account.notifications.first { $0.kind == "venmo" })
        XCTAssertNotNil(venmo.email, "A staff kind that can come by email")
        XCTAssertEqual(account.calendar?.apple?.scheme, "webcal")
        XCTAssertEqual(account.calendar?.https.pathExtension, "ics")
    }

    @MainActor func testAnUnreadableNotificationIsLeftOut() throws {
        let json = #"""
        {"name":null,"email":"a@b.c","notifications":[{"kind":"chat","label":"Chat"},{"label":"no kind"}],"calendar":{"oops":1}}
        """#
        let account = try JSONDecoder.api.decode(Account.self, from: Data(json.utf8))
        XCTAssertEqual(account.notifications.map(\.kind), ["chat"])
        XCTAssertTrue(account.notifications[0].push, "On unless the server says otherwise")
        XCTAssertFalse(account.notifications[0].locked)
        XCTAssertNil(account.calendar, "A calendar the app can't read is left off")
    }

    @MainActor func testYourFamily() throws {
        let household = try XCTUnwrap(JSONDecoder.api.decode(Households.self, from: fixture("family-household")).households.first)
        XCTAssertEqual(household.kidNames, "Ava & Ruby")
        let you = try XCTUnwrap(household.members.first)
        XCTAssertTrue(you.isYou)
        XCTAssertFalse(you.canRemove, "Nobody removes themselves")
        let luis = try XCTUnwrap(household.members.first { $0.email.hasPrefix("luis") })
        XCTAssertEqual(luis.status, .invited)
        XCTAssertTrue(luis.canRemove)
        XCTAssertFalse(luis.canInvite, "Already invited and not expired")
        let coach = try XCTUnwrap(household.members.first { $0.staff })
        XCTAssertFalse(coach.canRemove, "Staff are the coach's to change")
    }

    @MainActor func testInviteAgainOnlyWhenNoInviteIsWaiting() throws {
        let json = #"""
        {"households":[{"teamId":"t","teamName":"Rockets","kids":[{"id":"k","name":"Mia Kim"}],"members":[
          {"email":"a@x.y","name":"Al Kim","status":"not-invited","isYou":false,"staff":false},
          {"email":"b@x.y","name":"Bo Kim","status":"expired","isYou":false,"staff":false},
          {"email":"c@x.y","name":"Cy Kim","status":"something-new","isYou":false,"staff":false},
          {"email":"d@x.y","name":"Di","status":"expired","isYou":false,"staff":true}]},
          {"teamId":"broken"}]}
        """#
        let answer = try JSONDecoder.api.decode(Households.self, from: Data(json.utf8))
        XCTAssertEqual(answer.households.count, 1, "A household the app can't read is left out")
        let members = answer.households[0].members
        XCTAssertEqual(members.map(\.canInvite), [true, true, false, false])
        XCTAssertEqual(members[2].status, .unknown)
        XCTAssertEqual(answer.households[0].kidNames, "Mia")
    }
}
