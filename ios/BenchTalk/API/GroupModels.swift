import Foundation

// Group chats and channels (messages.groups): the New message picker, and who's
// in a group or channel (docs/api/v1/README.md, "Group chats").

/// Someone a family can start a conversation with. Families are keyed by an
/// opaque hash, never an email.
nonisolated struct PickerOption: Decodable, Sendable, Equatable, Identifiable {
    enum Kind: String, UnknownCaseDecodable { case staff, family, unknown }

    let key: String
    let kind: Kind
    let name: String
    /// "Ava & Ruby's family"; empty for staff
    let detail: String
    let role: StaffRole?
    /// A family on the app; one that isn't sees a group once they join
    let onApp: Bool
    /// An adult team's player
    let player: Bool
    var id: String { key }

    private enum CodingKeys: String, CodingKey { case key, kind, name, detail, role, onApp, player }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .unknown
        name = try container.decode(String.self, forKey: .name)
        detail = try container.decodeIfPresent(String.self, forKey: .detail) ?? ""
        role = try container.decodeIfPresent(StaffRole.self, forKey: .role)
        onApp = try container.decodeIfPresent(Bool.self, forKey: .onApp) ?? true
        player = try container.decodeIfPresent(Bool.self, forKey: .player) ?? false
    }
}

/// GET /family/people
nonisolated struct PeopleToMessage: Decodable, Sendable, Equatable {
    let teamId: String
    let people: [PickerOption]

    private enum CodingKeys: String, CodingKey { case teamId, people }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        teamId = try container.decode(String.self, forKey: .teamId)
        people = try container.decodeIfPresent(Lossy<PickerOption>.self, forKey: .people)?.items ?? []
    }
}

nonisolated enum NewMessage {
    /// What picking these people opens, as the server decides it (groups.ts
    /// opensPrivateThread): one person on the other side and no name is the
    /// private thread. For a family that's a staff member; for staff, a family.
    static func opensPrivateThread(_ picked: [PickerOption], name: String, staff: Bool = false) -> Bool {
        picked.count == 1 && picked[0].kind == (staff ? .family : .staff) && name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    static let maxName = 60

    /// The options matching a search, by name or by the kids' names
    static func matching(_ options: [PickerOption], _ query: String) -> [PickerOption] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return options }
        return options.filter { option in
            let text = "\(option.name) \(option.detail)".lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }
}

nonisolated struct StaffStartBody: Encodable, Sendable {
    let keys: [String]
    let name: String?
}

/// A message to send. `email` is left out unless it's true, as before it existed.
nonisolated struct SendBody: Encodable, Sendable {
    let body: String
    let clientId: String
    let replyTo: String?
    let email: Bool?
}

nonisolated struct StartBody: Encodable, Sendable {
    let teamId: String
    let keys: [String]
    let name: String?
}

/// Someone in a group or a picked-people channel
nonisolated struct GroupMember: Decodable, Sendable, Equatable, Identifiable {
    /// The member row, used to remove them
    let id: String
    let userId: String?
    let name: String
    let detail: String
    let role: StaffRole?
    /// A family not on the app yet: they'll see it once they join
    let pending: Bool
    let you: Bool
    let organizer: Bool

    private enum CodingKeys: String, CodingKey { case id, userId, name, detail, role, pending, you, organizer }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        userId = try container.decodeIfPresent(String.self, forKey: .userId)
        name = try container.decode(String.self, forKey: .name)
        detail = try container.decodeIfPresent(String.self, forKey: .detail) ?? ""
        role = try container.decodeIfPresent(StaffRole.self, forKey: .role)
        pending = try container.decodeIfPresent(Bool.self, forKey: .pending) ?? false
        you = try container.decodeIfPresent(Bool.self, forKey: .you) ?? false
        organizer = try container.decodeIfPresent(Bool.self, forKey: .organizer) ?? false
    }
}

/// GET /conversations/:id/people: a group chat or a channel, as the people
/// panel shows it. `left` is true once you've left it.
nonisolated struct ConversationPeople: Decodable, Sendable, Equatable {
    let kind: ConversationKind
    let name: String?
    let topic: String?
    let summary: String?
    let staffOnlyPosts: Bool
    let archived: Bool
    let members: [GroupMember]
    let canManage: Bool
    let canLeave: Bool
    let addable: [PickerOption]
    let left: Bool

    private enum CodingKeys: String, CodingKey {
        case kind, name, topic, summary, staffOnlyPosts, archived, members, canManage, canLeave, addable, left
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        left = try container.decodeIfPresent(Bool.self, forKey: .left) ?? false
        kind = try container.decodeIfPresent(ConversationKind.self, forKey: .kind) ?? .unknown
        name = try container.decodeIfPresent(String.self, forKey: .name)
        topic = try container.decodeIfPresent(String.self, forKey: .topic)
        summary = try container.decodeIfPresent(String.self, forKey: .summary)
        staffOnlyPosts = try container.decodeIfPresent(Bool.self, forKey: .staffOnlyPosts) ?? false
        archived = try container.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        members = try container.decodeIfPresent(Lossy<GroupMember>.self, forKey: .members)?.items ?? []
        canManage = try container.decodeIfPresent(Bool.self, forKey: .canManage) ?? false
        canLeave = try container.decodeIfPresent(Bool.self, forKey: .canLeave) ?? false
        addable = try container.decodeIfPresent(Lossy<PickerOption>.self, forKey: .addable)?.items ?? []
    }

    var organizer: GroupMember? { members.first(where: \.organizer) }
}

nonisolated struct PeopleChange: Encodable, Sendable {
    enum Action: String, Encodable, Sendable { case rename, add, remove, leave }
    let action: Action
    var name: String?
    var keys: [String]?
    var memberId: String?
}
