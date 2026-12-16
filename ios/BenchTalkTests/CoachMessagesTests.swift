import XCTest
@testable import BenchTalk

/// The coach's Messages: their list, a private thread seen from the staff
/// side, and what a send puts on the wire.
final class CoachMessagesTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheStaffList() throws {
        let list = try JSONDecoder.api.decode(StaffConversationList.self, from: fixture("team-conversations"))
        XCTAssertEqual(list.conversations.first?.kind, .team)
        XCTAssertTrue(list.conversations.allSatisfy { $0.id != nil && $0.start == nil }, "Staff rows are all conversations already")
        XCTAssertNotNil(list.webPaths.messages)
        XCTAssertEqual(list.emailsToSort, 0)
        XCTAssertEqual(list.archivedChannels.first?.name, "last-season", "Archived channels are listed apart")
        // Every row says whether the family is on the app
        XCTAssertTrue(list.conversations.allSatisfy { $0.emailOnly != nil })
    }

    func testAPrivateThreadFromTheStaffSide() throws {
        let page = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages-staff"))
        XCTAssertTrue(page.conversation.isStaff)
        let delivery = try XCTUnwrap(page.conversation.delivery)
        XCTAssertNotNil(delivery.email)
        XCTAssertFalse(delivery.pushReady)
        // The fixture comes from a server with no email set up: no switch
        XCTAssertFalse(delivery.canEmail)
        // Their own message whose email didn't go out
        let failed = try XCTUnwrap(page.messages.first { $0.email != nil })
        XCTAssertTrue(failed.mine)
        XCTAssertNil(failed.email?.sentTo)
        XCTAssertNotNil(failed.email?.error)
    }

    func testTheFamilySideHasNoStaffParts() throws {
        let page = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages"))
        XCTAssertFalse(page.conversation.isStaff)
        XCTAssertNil(page.conversation.delivery)
        XCTAssertTrue(page.messages.allSatisfy { $0.email == nil })
    }

    func testASendLeavesEmailOutUnlessItsOn() throws {
        let plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SendBody(body: "Hi", clientId: "abcdefgh", replyTo: nil, email: nil))) as? [String: Any]
        XCTAssertEqual(Set(plain?.keys ?? [:].keys), ["body", "clientId"])
        let emailed = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SendBody(body: "Hi", clientId: "abcdefgh", replyTo: nil, email: true))) as? [String: Any]
        XCTAssertEqual(emailed?["email"] as? Bool, true)
    }
}
