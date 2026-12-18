import XCTest
@testable import BenchTalk

/// The staff Reports page (messages.reports): the fixture, what each report
/// allows, the Messages list's count, and what the app sends.
final class ReportsTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheDemoReports() throws {
        let reports = try JSONDecoder.api.decode(TeamReports.self, from: fixture("team-reports"))
        // Newest first: Sami's message Dana reported, then Sami reported as a person
        XCTAssertEqual(reports.open.map(\.byline), [
            "Message by Sami Haddad · reported by Dana Wells",
            "About Sami Haddad · reported by Thao Nguyen",
        ])
        let message = reports.open[0]
        XCTAssertTrue(message.canRemove)
        XCTAssertNil(message.reviewNote)
        XCTAssertEqual(message.dismissLabel, "Dismiss")
        XCTAssertNotNil(message.excerpt)
        // A person can't be removed, only marked handled
        let person = reports.open[1]
        XCTAssertTrue(person.canResolve)
        XCTAssertFalse(person.canRemove)
        XCTAssertEqual(person.dismissLabel, "Mark handled")
        XCTAssertNil(person.excerpt)
        XCTAssertEqual(reports.handled.map(\.statusLabel), ["Dismissed"])
        XCTAssertFalse(reports.handled[0].removed)
    }

    func testAReportAboutStaffHasNoButtons() throws {
        let json = """
        {"open":[{"id":"r1","kind":"message","reason":"safety","reasonLabel":"A child may be at risk","urgent":true,
          "byline":"Message by Sam Ortega · reported by Jordan Kim","excerpt":"Hi","details":null,"createdAt":"2026-12-10 18:00:00",
          "canResolve":false,"reviewNote":"This report is about you, so BenchTalk reviews it.",
          "canRemove":false,"removeLabel":"Remove it","dismissLabel":"Dismiss","later":1},
          {"id":2}],
         "handled":[],
         "words":{"intro":"","emptyTitle":"","empty":"","handled":"Handled","removeConfirm":"?"}}
        """
        let reports = try JSONDecoder.api.decode(TeamReports.self, from: Data(json.utf8))
        // The unreadable row is left out, not the whole page
        XCTAssertEqual(reports.open.count, 1)
        XCTAssertFalse(reports.open[0].canResolve)
        XCTAssertEqual(reports.open[0].reviewNote, "This report is about you, so BenchTalk reviews it.")
        XCTAssertTrue(reports.open[0].urgent)
    }

    func testTheMessagesListCountsThem() throws {
        let list = try JSONDecoder.api.decode(StaffConversationList.self, from: fixture("team-conversations"))
        XCTAssertEqual(list.openReports, 2)
        // A server from before 0.21.0 sends none
        let old = try JSONDecoder.api.decode(StaffConversationList.self, from: Data(#"{"conversations":[],"emailsToSort":0}"#.utf8))
        XCTAssertEqual(old.openReports, 0)
    }

    func testWhatTheAppSends() throws {
        let remove = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ResolveReportBody.remove)) as? [String: String]
        XCTAssertEqual(remove, ["action": "remove"])
        let dismiss = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ResolveReportBody.dismiss)) as? [String: String]
        XCTAssertEqual(dismiss, ["action": "dismiss"])
    }
}
