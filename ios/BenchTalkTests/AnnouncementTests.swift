import XCTest
@testable import BenchTalk

/// Coach Announcements: the list, the compose form, the tracker, and what a
/// send puts on the wire.
final class AnnouncementTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheList() throws {
        let list = try JSONDecoder.api.decode(AnnouncementList.self, from: fixture("team-announcements"))
        let cup = try XCTUnwrap(list.announcements.first { $0.subject.hasPrefix("Winter Kickoff Cup") })
        XCTAssertEqual(cup.ask, "ack")
        XCTAssertEqual(cup.respondedLabel, "\(cup.responded) of \(cup.total) responded")
        XCTAssertNotNil(list.webPath)
    }

    func testTheComposeForm() throws {
        let form = try JSONDecoder.api.decode(AnnouncementCompose.self, from: fixture("announcement-compose"))
        XCTAssertEqual(form.asks.map(\.value), ["none", "ack", "reply"])
        XCTAssertEqual(form.limits.subject, 150)
        XCTAssertTrue(form.families.contains { !$0.onApp }, "Emma's family isn't on the app")
        XCTAssertEqual(form.words.count(1), "1 family")
        XCTAssertEqual(form.words.count(3), "3 families")
    }

    func testWhereItGoes() throws {
        let form = try JSONDecoder.api.decode(AnnouncementCompose.self, from: fixture("announcement-compose"))
        let everyone = form.families.count
        XCTAssertTrue(AnnouncementCopy.audienceNote(picked: everyone, everyone: everyone, words: form.words)?.contains("team chat") == true)
        XCTAssertTrue(AnnouncementCopy.audienceNote(picked: 1, everyone: everyone, words: form.words)?.contains("privately") == true)
        XCTAssertNil(AnnouncementCopy.audienceNote(picked: 0, everyone: everyone, words: form.words))
        XCTAssertEqual(AnnouncementCopy.reach([], words: form.words), "No families selected.")
        let onApp = form.families.filter(\.onApp)
        XCTAssertTrue(AnnouncementCopy.reach(onApp, words: form.words).contains("also in the app with a notification"))
    }

    func testTheTracker() throws {
        let tracker = try JSONDecoder.api.decode(AnnouncementTracker.self, from: fixture("announcement-tracker"))
        XCTAssertTrue(tracker.sentByMe)
        XCTAssertTrue(tracker.shared, "The seed's announcement went to every family")
        XCTAssertNotNil(tracker.remind, "The sender can remind who hasn't answered")
        XCTAssertEqual(tracker.filters.first?.value, "needs")
        // Filters as the web's: Needs you is only the rows that need you
        let needs = tracker.recipients.filter { $0.matches("needs") }
        XCTAssertTrue(needs.allSatisfy(\.needsYou))
        XCTAssertEqual(tracker.recipients.filter { $0.matches("all") }.count, tracker.recipients.count)
        // A team chat copy opens the replies under it
        let row = try XCTUnwrap(tracker.recipients.first)
        XCTAssertTrue(row.inTeamChat)
        XCTAssertNotNil(row.conversationId)
        XCTAssertNotNil(row.messageId)
        XCTAssertFalse(row.timeline.isEmpty)
    }

    func testARowsSecondLine() throws {
        let tracker = try JSONDecoder.api.decode(AnnouncementTracker.self, from: fixture("announcement-tracker"))
        let quiet = try XCTUnwrap(tracker.recipients.first { $0.needsYouReason != nil && $0.lastReply == nil })
        XCTAssertEqual(RecipientRow.subtitle(quiet, words: tracker.words), quiet.needsYouReason)
        if let replied = tracker.recipients.first(where: { $0.lastReply != nil }) {
            XCTAssertTrue(RecipientRow.subtitle(replied, words: tracker.words).hasPrefix("“"))
        }
        let gotIt = try XCTUnwrap(tracker.recipients.first { $0.acknowledgedAt != nil && $0.lastReply == nil && $0.needsYouReason == nil })
        XCTAssertTrue(RecipientRow.subtitle(gotIt, words: tracker.words).hasPrefix("Got it from"))
    }

    func testASendWithNoAnswerIsNeverSentAgain() {
        XCTAssertTrue(ComposeAnnouncementView.unclear(.offline))
        XCTAssertTrue(ComposeAnnouncementView.unclear(.server(APIError(status: 504, code: .serverError, message: "", storeURL: nil))))
        XCTAssertFalse(ComposeAnnouncementView.unclear(.server(APIError(status: 400, code: .badRequest, message: "", storeURL: nil))))
        XCTAssertFalse(ComposeAnnouncementView.unclear(.server(APIError(status: 503, code: .serverError, message: "", storeURL: nil))), "Email not set up: nothing went out")
    }

    func testTheDraftOnTheWire() throws {
        let draft = AnnouncementDraft(subject: "Picture day", body: "Saturday at 8", ask: "ack", familyEmails: ["a@example.com"])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any]
        XCTAssertEqual(Set(json?.keys ?? [:].keys), ["subject", "body", "ask", "familyEmails"])
    }
}
