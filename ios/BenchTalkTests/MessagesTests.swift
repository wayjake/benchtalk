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

    // MARK: Read receipts

    @MainActor func testReceiptsFromTheFixture() throws {
        let page = try JSONDecoder.api.decode(ConversationPage.self, from: fixture("conversation-messages"))
        let receipts = try XCTUnwrap(page.receipts)
        XCTAssertEqual(receipts.kind, .team)
        let first = try XCTUnwrap(page.messages.first)
        let readers = receipts.readers(of: first.id, senderId: first.sender.id)
        XCTAssertEqual(readers.map(\.name), ["Jordan Kim"], "The sender never counts as a reader")
        XCTAssertNotNil(readers.first?.at, "Read at the first mark that reached it")
        // A message from Sam after his marker: only Jordan has read it
        let last = try XCTUnwrap(page.messages.last)
        XCTAssertEqual(receipts.readers(of: last.id, senderId: last.sender.id).map(\.name), ["Jordan Kim"])
    }

    private func receipts(_ json: String) throws -> ReadReceipts {
        try JSONDecoder.api.decode(ReadReceipts.self, from: Data(json.utf8))
    }

    func testReadersAndWhenTheyRead() throws {
        let summary = try receipts(#"""
        {"kind":"group","participants":4,"readers":[
          {"userId":"a","name":"Ann","upTo":"01a5","marks":[{"upTo":"01a2","at":"2026-12-14 18:00:00"},{"upTo":"01a5","at":"2026-12-14 19:00:00"}]},
          {"userId":"b","name":"Bo","upTo":"01a3","marks":[]},
          {"userId":"c","name":"Cy","upTo":"01a1","marks":[{"upTo":"01a1","at":"2026-12-14 17:00:00"}]}]}
        """#)
        // 01a3: Ann (her 19:00 mark is the first at or past it) and Bo (no time); not Cy
        let readers = summary.readers(of: "01a3", senderId: "x")
        XCTAssertEqual(readers.map(\.name), ["Bo", "Ann"], "No time sorts first, as on the web")
        XCTAssertNil(readers[0].at)
        let ann = try XCTUnwrap(readers[1].at)
        XCTAssertEqual(Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: ann).hour, 19)
        XCTAssertEqual(summary.readers(of: "01a3", senderId: "a").map(\.name), ["Bo"], "Never the sender")
        XCTAssertTrue(summary.readers(of: "01a6", senderId: "x").isEmpty, "Newer than every marker")
    }

    func testWhereReceiptsShow() throws {
        let direct = try receipts(#"{"kind":"direct","participants":2,"readers":[]}"#)
        let mine = try JSONDecoder.api.decode(Message.self, from: Data(#"{"id":"01a1","sender":{"id":"me","name":"Me"},"mine":true,"body":"Hi"}"#.utf8))
        let theirs = try message("01a2")
        XCTAssertTrue(direct.applies(to: mine))
        XCTAssertFalse(direct.applies(to: theirs), "A private thread has one other reader: only your own messages say anything")
        let team = try receipts(#"{"kind":"team","participants":9,"readers":[]}"#)
        XCTAssertTrue(team.applies(to: theirs), "Seen by, on anyone's message")
        let alone = try receipts(#"{"kind":"group","participants":1,"readers":[]}"#)
        XCTAssertFalse(alone.applies(to: mine), "Nobody else on the app could read it")
        let deleted = try JSONDecoder.api.decode(Message.self, from: Data(#"{"id":"01a3","sender":{"id":"me","name":"Me"},"mine":true,"body":"","deleted":true}"#.utf8))
        XCTAssertFalse(team.applies(to: deleted))
        let unknown = try receipts(#"{"kind":"broadcast","participants":3}"#)
        XCTAssertEqual(unknown.kind, .unknown)
    }

    func testReadTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15)))
        func day(_ number: Int) throws -> Date { try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: number, hour: 11, minute: 15))) }
        XCTAssertTrue(MessageFormat.readTime(try day(14), now: now, calendar: calendar).hasPrefix("today at "))
        XCTAssertTrue(MessageFormat.readTime(try day(13), now: now, calendar: calendar).hasPrefix("yesterday at "))
        XCTAssertFalse(MessageFormat.readTime(try day(10), now: now, calendar: calendar).hasPrefix("Dec"), "A weekday this week")
        XCTAssertTrue(MessageFormat.readTime(try day(1), now: now, calendar: calendar).hasPrefix("Dec 1 at "))
    }
}
