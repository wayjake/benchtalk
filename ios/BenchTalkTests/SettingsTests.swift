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
}
