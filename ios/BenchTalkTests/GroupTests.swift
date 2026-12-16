import XCTest
@testable import BenchTalk

/// Group chats: the picker and people fixtures, and what a pick opens.
final class GroupTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    private func option(_ kind: String, _ name: String, detail: String = "") throws -> PickerOption {
        let json = #"{"key":"\#(kind == "staff" ? "u" : "f"):\#(name)","kind":"\#(kind)","name":"\#(name)","detail":"\#(detail)"}"#
        return try JSONDecoder.api.decode(PickerOption.self, from: Data(json.utf8))
    }

    @MainActor func testThePicker() throws {
        let answer = try JSONDecoder.api.decode(PeopleToMessage.self, from: fixture("family-people"))
        XCTAssertEqual(answer.people.first?.kind, .staff, "Staff first")
        XCTAssertEqual(answer.people.first?.role, .coach)
        let family = try XCTUnwrap(answer.people.first { $0.kind == .family })
        XCTAssertTrue(family.key.hasPrefix("f:"), "Families are keyed by a hash")
        XCTAssertFalse(family.detail.isEmpty)
        XCTAssertTrue(answer.people.contains { !$0.onApp }, "A family not on the app yet is still offered")
    }

    @MainActor func testAGroupAndAChannel() throws {
        let group = try JSONDecoder.api.decode(ConversationPeople.self, from: fixture("group-people"))
        XCTAssertEqual(group.kind, .group)
        XCTAssertTrue(group.canManage)
        XCTAssertEqual(group.organizer?.you, true)
        XCTAssertFalse(group.addable.isEmpty, "The organizer gets people to add")
        let channel = try JSONDecoder.api.decode(ConversationPeople.self, from: fixture("channel-people"))
        XCTAssertEqual(channel.kind, .channel)
        XCTAssertFalse(channel.canLeave, "Everyone on the team reads it")
        XCTAssertTrue(channel.staffOnlyPosts)
        let left = try JSONDecoder.api.decode(ConversationPeople.self, from: Data(#"{"left":true}"#.utf8))
        XCTAssertTrue(left.left)
    }

    func testWhatAPickOpens() throws {
        let sam = try option("staff", "Sam Ortega")
        let lin = try option("family", "Lin Chen", detail: "Harper's family")
        XCTAssertTrue(NewMessage.opensPrivateThread([sam], name: ""), "One coach: the private thread")
        XCTAssertFalse(NewMessage.opensPrivateThread([sam], name: "Snacks"), "A name asks for a group")
        XCTAssertFalse(NewMessage.opensPrivateThread([lin], name: ""), "A family as a parent is a group")
        XCTAssertFalse(NewMessage.opensPrivateThread([sam, lin], name: " "))
        // Staff: one family is the private thread, one staff member a group
        XCTAssertTrue(NewMessage.opensPrivateThread([lin], name: "", staff: true))
        XCTAssertFalse(NewMessage.opensPrivateThread([sam], name: "", staff: true))
        XCTAssertFalse(NewMessage.opensPrivateThread([lin], name: "Carpool", staff: true))
    }

    func testSearchByNameOrKids() throws {
        let options = [try option("staff", "Sam Ortega"), try option("family", "Lin Chen", detail: "Harper's family")]
        XCTAssertEqual(NewMessage.matching(options, "harp").map(\.name), ["Lin Chen"], "Found by a kid's name")
        XCTAssertEqual(NewMessage.matching(options, "sam ort").map(\.name), ["Sam Ortega"])
        XCTAssertEqual(NewMessage.matching(options, "  ").count, 2)
    }
}
