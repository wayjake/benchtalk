import XCTest
@testable import BenchTalk

/// The Messages fixtures as the app reads them, and how pages of messages fit together.
final class MessagesTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    @MainActor func testTheList() throws {
        let list = try JSONDecoder.api.decode(ConversationList.self, from: fixture("family-conversations"))
        let rows = list.conversations
        XCTAssertEqual(rows.first?.kind, .team)
        XCTAssertEqual(rows.first?.title, "Team chat")
        XCTAssertGreaterThan(rows.first?.unread ?? 0, 0)

        // A channel's title is its bare name; the app adds the #
        let channel = try XCTUnwrap(rows.first { $0.kind == .channel })
        XCTAssertEqual(channel.shownTitle, "# \(channel.title)")
        XCTAssertTrue(channel.isChannel)

        // A staff member not written to yet: no id, and how to start
        let unstarted = try XCTUnwrap(rows.first { $0.id == nil })
        XCTAssertNotNil(unstarted.start)
        XCTAssertEqual(unstarted.staffRole, .assistantCoach)
        XCTAssertEqual(rows.first { $0.kind == .direct && $0.id != nil }?.staffRole?.label, "Coach")
    }

    @MainActor func testTheTeamChat() throws {
        let page = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages"))
        XCTAssertEqual(page.conversation.title, "Team chat")
        XCTAssertTrue(page.conversation.canPost)
        XCTAssertEqual(page.conversation.reactions.count, 6)

        // The announcement, not answered yet: Got it shows
        let announcement = try XCTUnwrap(page.messages.first { $0.announcement != nil })
        XCTAssertEqual(announcement.announcement?.ask, .ack)
        XCTAssertTrue(announcement.announcement?.wantsGotIt == true)

        // Replies and reactions under the first message
        let root = try XCTUnwrap(page.messages.first { $0.thread != nil })
        XCTAssertEqual(root.thread?.count, 2)
        XCTAssertFalse(root.reactions.isEmpty)
        XCTAssertNotNil(root.createdAt, "SQLite times decode")
        XCTAssertTrue(root.canReport)
        XCTAssertFalse(root.canDelete)
    }

    @MainActor func testWritesAnswerWithTheMessage() throws {
        let acked = try JSONDecoder.api.decode(MessageUpdated.self, from: fixture("message-acknowledged"))
        XCTAssertEqual(acked.message?.announcement?.acknowledged, true)
        XCTAssertFalse(acked.message?.announcement?.wantsGotIt ?? true)

        let sent = try XCTUnwrap(JSONDecoder.api.decode(MessageUpdated.self, from: fixture("message-sent")).message)
        XCTAssertTrue(sent.mine)
        XCTAssertNotNil(sent.parentId, "A reply under the announcement")
        XCTAssertNotNil(sent.clientId)

        let replies = try JSONDecoder.api.decode(ThreadReplies.self, from: fixture("conversation-replies"))
        XCTAssertEqual(replies.replies.count, replies.root.thread?.count)
        XCTAssertTrue(replies.replies.allSatisfy { $0.parentId == replies.root.id })
    }

    @MainActor func testUnknownKindsAndCardsDontBreakAMessage() throws {
        let json = #"""
        {"id":"m9","parentId":null,"clientId":null,"sender":{"id":null,"name":"Lin","role":"head-coach"},"mine":false,"body":"Hi",
         "createdAt":"2026-12-03 15:40:00","deleted":false,"viaEmail":true,"announcement":{"id":"a","subject":"S","ask":"poll","acknowledged":false},
         "eventNotice":{"kind":"moved"},"taskNotice":null,"reactions":[{"emoji":"❤️"}],"thread":null,"canDelete":false,"canReport":true,"poll":{}}
        """#
        let message = try JSONDecoder.api.decode(Message.self, from: Data(json.utf8))
        XCTAssertEqual(message.sender.role, .unknown)
        XCTAssertNil(message.sender.role?.label)
        XCTAssertEqual(message.announcement?.ask, .unknown)
        XCTAssertFalse(message.announcement?.wantsGotIt ?? true)
        XCTAssertNil(message.eventNotice, "A card the app can't read is left off")
        XCTAssertTrue(message.reactions.isEmpty)
        XCTAssertEqual(message.body, "Hi")
    }

    // MARK: Pages

    private func message(_ id: String) throws -> Message {
        let json = #"{"id":"\#(id)","sender":{"id":"u","name":"Sam"},"body":"\#(id)"}"#
        return try JSONDecoder.api.decode(Message.self, from: Data(json.utf8))
    }

    func testTheNewestPageReplacesFromItsFirstMessageOn() throws {
        let loaded = try ["01a1", "01a2", "01a3", "01a4"].map(message)
        // A reload: 01a3 was deleted meanwhile, 01a5 is new; the older page stays
        let page = try ["01a2", "01a4", "01a5"].map(message)
        XCTAssertEqual(MessageMerge.newest(page, over: loaded).map(\.id), ["01a1", "01a2", "01a4", "01a5"])
        XCTAssertEqual(MessageMerge.newest([], over: loaded).map(\.id), [], "An empty conversation is empty")
    }

    func testASentMessageKeepsEverything() throws {
        let loaded = try ["01a1", "01a2"].map(message)
        XCTAssertEqual(MessageMerge.newest([try message("01a3")], over: loaded, keepingAll: true).map(\.id), ["01a1", "01a2", "01a3"])
        // A retry the server already had comes back once
        XCTAssertEqual(MessageMerge.newest([try message("01a2")], over: loaded, keepingAll: true).map(\.id), ["01a1", "01a2"])
    }

    func testAnOlderPageGoesInFront() throws {
        let loaded = try ["01b1", "01b2"].map(message)
        let older = try ["01a8", "01a9", "01b1"].map(message)
        XCTAssertEqual(MessageMerge.older(older, before: loaded).map(\.id), ["01a8", "01a9", "01b1", "01b2"])
    }

    func testIdsCompareAsText() throws {
        // UUIDv7s: text order is time order, and "01b0" comes after "01a9"
        XCTAssertEqual(MessageMerge.newest(try ["01b0"].map(message), over: try ["01a9"].map(message), keepingAll: true).map(\.id), ["01a9", "01b0"])
    }
}
