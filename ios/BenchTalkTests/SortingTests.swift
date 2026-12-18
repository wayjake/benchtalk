import XCTest
@testable import BenchTalk

/// Emails to sort and family notes (messages.email-sorting): the fixtures, a
/// staff thread's notes key, and what the app sends.
final class SortingTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheEmailsToSort() throws {
        let list = try JSONDecoder.api.decode(EmailsToSort.self, from: fixture("team-emails-to-sort"))
        XCTAssertEqual(list.emails.map(\.from), ["Johan Lindqvist", "Lakeshore Clinic"])
        let johan = try XCTUnwrap(list.emails.first)
        XCTAssertTrue(johan.verified)
        XCTAssertFalse(johan.autoReply)
        XCTAssertEqual(johan.subject, "Emma out Saturday")
        let clinic = try XCTUnwrap(list.emails.last)
        XCTAssertFalse(clinic.verified)
        XCTAssertTrue(clinic.autoReply)
        // Families by label, to pick from
        XCTAssertEqual(list.families.map(\.label), list.families.map(\.label).sorted())
        XCTAssertTrue(list.families.contains { $0.email == "johan.l@example.com" })
        XCTAssertEqual(list.words.pick, "Which family?")
    }

    func testTheNotes() throws {
        let notes = try JSONDecoder.api.decode(FamilyNotes.self, from: fixture("team-family-notes"))
        XCTAssertEqual(notes.family, "maria.lopez@example.com")
        XCTAssertEqual(notes.notes.map(\.mine), [true, false])
        XCTAssertEqual(notes.max, 2000)
        XCTAssertEqual(notes.words.empty, "Nothing yet. Families never see these.")
        // Newest first
        XCTAssertGreaterThan(notes.notes[0].createdAt, notes.notes[1].createdAt)
    }

    func testAStaffThreadSaysWhoseNotes() throws {
        let page = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages-staff"))
        XCTAssertEqual(page.conversation.family, .init(email: "johan.l@example.com", notes: 0))
        // A family's own view has none
        let family = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages"))
        XCTAssertNil(family.conversation.family)
    }

    func testWhatTheAppSends() throws {
        let move = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SortEmailBody.move(to: "a@example.com"))) as? [String: String]
        XCTAssertEqual(move, ["action": "move", "familyEmail": "a@example.com"])
        // Ignore sends no family at all
        let ignore = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SortEmailBody.ignore)) as? [String: String]
        XCTAssertEqual(ignore, ["action": "ignore"])
    }
}
