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
        XCTAssertFalse(channel.canManage, "A family doesn't manage a channel")
        XCTAssertNil(channel.audience, "Nor is told its settings")
        XCTAssertTrue(channel.audiences.isEmpty)
        let left = try JSONDecoder.api.decode(ConversationPeople.self, from: Data(#"{"left":true}"#.utf8))
        XCTAssertTrue(left.left)
    }

    @MainActor func testAChannelAsStaffManageIt() throws {
        let channel = try JSONDecoder.api.decode(ConversationPeople.self, from: fixture("channel-people-staff"))
        XCTAssertTrue(channel.canManage)
        XCTAssertEqual(channel.audience, "families")
        XCTAssertNotNil(channel.audienceLabel)
        XCTAssertEqual(channel.audiences.map(\.value), ["everyone", "staff", "families", "private"])
        XCTAssertTrue(channel.audiences.allSatisfy { $0.picks == ($0.value == "families" || $0.value == "private") })
        XCTAssertFalse(channel.addable.isEmpty, "Staff get families to add")
        XCTAssertTrue(channel.addable.allSatisfy { $0.kind == .family }, "A 'families' channel adds families only")
        XCTAssertFalse(channel.members.isEmpty)
    }

    @MainActor func testTheNewChannelForm() throws {
        let form = try JSONDecoder.api.decode(ChannelForm.self, from: fixture("team-channels"))
        XCTAssertEqual(form.audiences.count, 4)
        XCTAssertEqual(form.audiences.first { $0.familiesOnly }?.value, "families")
        XCTAssertEqual(form.limits.name, 60)
        XCTAssertEqual(form.limits.topic, 140)
        let body = NewChannelBody(name: "carpool", topic: "", audience: "families", staffOnlyPosts: false, keys: ["f:abc"])
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(body), encoding: .utf8))
        XCTAssertTrue(json.contains(#""staffOnlyPosts":false"#))
        let save = PeopleChange(action: .save, name: "carpool", topic: "", audience: "private", staffOnlyPosts: true)
        let saved = try XCTUnwrap(String(data: JSONEncoder().encode(save), encoding: .utf8))
        XCTAssertTrue(saved.contains(#""action":"save""#) && saved.contains(#""audience":"private""#))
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
