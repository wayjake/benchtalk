import Foundation

// GET /family/conversations and the /conversations calls, as in
// docs/api/v1/README.md ("Messages") and its fixtures. The server decides who
// can post, reply, delete and report, and writes the words at the top of a
// thread (app/utils/conversation-json.ts); the app shows what it's told.

nonisolated enum ConversationKind: String, UnknownCaseDecodable {
    case team, direct, group, channel, unknown
}

nonisolated enum StaffRole: String, UnknownCaseDecodable {
    case coach
    case assistantCoach = "assistant-coach"
    case teamManager = "team-manager"
    case unknown

    /// The badge beside a staff member's name.
    var label: String? {
        switch self {
        case .coach: "Coach"
        case .assistantCoach: "Asst. coach"
        case .teamManager: "Team manager"
        case .unknown: nil
        }
    }
}

// MARK: The Messages list

nonisolated struct ConversationList: Decodable, Sendable, Equatable {
    let conversations: [ConversationRow]

    enum CodingKeys: String, CodingKey { case conversations }

    init(conversations: [ConversationRow]) { self.conversations = conversations }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        conversations = try container.decodeIfPresent(Lossy<ConversationRow>.self, forKey: .conversations)?.items ?? []
    }
}

nonisolated struct ConversationRow: Decodable, Sendable, Equatable, Identifiable {
    /// Null for a staff member the family hasn't written to yet: open it with `start`.
    let id: String?
    let kind: ConversationKind
    let teamId: String
    let teamName: String
    let title: String
    let subtitle: String
    let staffRole: StaffRole?
    let audience: String?
    let lastMessageAt: Date?
    let lastMessagePreview: String?
    /// Opening a thread reads it, so the list clears this without a reload.
    var unread: Int
    let start: Start?
    /// Staff lists: a family not on the app yet, reached by email. Nil from an older server.
    let emailOnly: Bool?

    struct Start: Decodable, Sendable, Equatable {
        let teamId: String
        let staffId: String
    }

    var rowId: String { id ?? "start-\(start?.staffId ?? title)" }

    /// A channel's title is its bare name.
    var shownTitle: String { kind == .channel ? "# \(title)" : title }

    /// The team chat and channels; the rest are direct messages and groups.
    var isChannel: Bool { kind == .team || kind == .channel }
}

/// A staff member's Messages list (GET /teams/:teamId/conversations)
nonisolated struct StaffConversationList: Decodable, Sendable, Equatable {
    let conversations: [ConversationRow]
    /// Emails that came in for no clear family (EmailsToSortView)
    let emailsToSort: Int
    /// Reports no staff member has handled yet (ReportsView)
    let openReports: Int
    let webPaths: WebPaths
    /// Read-only channels this person can see, listed apart; opening one offers Unarchive
    let archivedChannels: [ArchivedChannel]

    struct ArchivedChannel: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
    }

    struct WebPaths: Decodable, Sendable, Equatable {
        let messages: String?
        let newChannel: String?
    }

    enum CodingKeys: String, CodingKey { case conversations, emailsToSort, openReports, webPaths, archivedChannels }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        conversations = try container.decodeIfPresent(Lossy<ConversationRow>.self, forKey: .conversations)?.items ?? []
        emailsToSort = try container.decodeIfPresent(Int.self, forKey: .emailsToSort) ?? 0
        openReports = (try? container.decodeIfPresent(Int.self, forKey: .openReports)) ?? 0
        webPaths = (try? container.decodeIfPresent(WebPaths.self, forKey: .webPaths)) ?? WebPaths(messages: nil, newChannel: nil)
        archivedChannels = try container.decodeIfPresent(Lossy<ArchivedChannel>.self, forKey: .archivedChannels)?.items ?? []
    }
}

nonisolated struct ConversationOpened: Decodable, Sendable {
    let id: String
}

// MARK: One conversation

nonisolated struct ConversationHeader: Decodable, Sendable, Equatable {
    let id: String
    let kind: ConversationKind
    let teamId: String
    let teamName: String
    let title: String
    let subtitle: String
    let emptyText: String
    let placeholder: String
    /// Why nothing can be sent here, shown instead of the box.
    let readOnly: String?
    /// "Only staff post here", shown instead of the box; replies in threads still work.
    let postNote: String?
    let staffRole: StaffRole?
    let canPost: Bool
    let canReply: Bool
    /// The reactions people can pick.
    let reactions: [String]
    /// `staff` or `parent`: which side of the conversation this person is on. Nil from an older server.
    let side: String?
    /// Staff in a private thread: where an email copy of a message goes. Nil for everyone else.
    let delivery: Delivery?
    /// Staff in a private thread: whose coach notes these are, and how many. Nil for everyone else, and from servers before 0.20.0.
    let family: Family?

    struct Family: Decodable, Sendable, Equatable {
        /// The email the family's notes are kept under
        let email: String
        let notes: Int
    }

    struct Delivery: Decodable, Sendable, Equatable {
        /// The family's address; nil when there's none to send to
        let email: String?
        /// On the app with notifications on, so they'd see it without the email
        let pushReady: Bool
        let emailConfigured: Bool

        /// Whether the Email switch shows at all
        var canEmail: Bool { email != nil && emailConfigured }
    }

    var isStaff: Bool { side == "staff" }
}

nonisolated struct ConversationPage: Decodable, Sendable {
    let conversation: ConversationHeader
    let messages: [Message]
    let hasOlder: Bool
    /// Who has read how far; nil from a server too old to send it
    let receipts: ReadReceipts?

    enum CodingKeys: String, CodingKey { case conversation, messages, hasOlder, receipts }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        conversation = try container.decode(ConversationHeader.self, forKey: .conversation)
        messages = try container.decodeIfPresent(Lossy<Message>.self, forKey: .messages)?.items ?? []
        hasOlder = try container.decodeIfPresent(Bool.self, forKey: .hasOlder) ?? false
        receipts = try? container.decodeIfPresent(ReadReceipts.self, forKey: .receipts)
    }
}

/// Read receipts, as on the web (utils/read-receipts.ts): one summary per
/// conversation, from which each message's readers are worked out. Ids are
/// UUIDv7s, so comparing them as text compares when they were sent.
nonisolated struct ReadReceipts: Decodable, Sendable, Equatable {
    enum Kind: String, UnknownCaseDecodable { case team, direct, group, channel, unknown }

    let kind: Kind
    /// People on the app in it, you included; under 2 means nobody else can read
    let participants: Int
    let readers: [Reader]

    struct Reader: Decodable, Sendable, Equatable {
        let userId: String
        let name: String
        /// Has read every message up to this id
        let upTo: String
        /// Each move of their marker, oldest first
        let marks: [Mark]

        private enum CodingKeys: String, CodingKey { case userId, name, upTo, marks }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            userId = try container.decode(String.self, forKey: .userId)
            name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Someone"
            upTo = try container.decode(String.self, forKey: .upTo)
            marks = try container.decodeIfPresent(Lossy<Mark>.self, forKey: .marks)?.items ?? []
        }
    }

    struct Mark: Decodable, Sendable, Equatable {
        let upTo: String
        let at: Date
    }

    /// Someone who has read a message; `at` is nil when they read it before read times were kept
    struct MessageReader: Sendable, Equatable, Identifiable {
        let userId: String
        let name: String
        let at: Date?
        var id: String { userId }
    }

    private enum CodingKeys: String, CodingKey { case kind, participants, readers }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .unknown
        participants = try container.decodeIfPresent(Int.self, forKey: .participants) ?? 0
        readers = try container.decodeIfPresent(Lossy<Reader>.self, forKey: .readers)?.items ?? []
    }

    /// Whether a message says anything about who read it: only where someone
    /// else on the app could, and in a private thread only your own messages
    /// (it has one other reader).
    func applies(to message: Message) -> Bool {
        participants > 1 && !message.deleted && (kind != .direct || message.mine)
    }

    /// Who has read this message, earliest first. The sender never counts.
    func readers(of messageId: String, senderId: String?) -> [MessageReader] {
        readers
            .filter { $0.upTo >= messageId && $0.userId != senderId }
            .map { reader in
                MessageReader(userId: reader.userId, name: reader.name, at: reader.marks.first { $0.upTo >= messageId }?.at)
            }
            .sorted { ($0.at ?? .distantPast) < ($1.at ?? .distantPast) }
    }
}

nonisolated struct ThreadReplies: Decodable, Sendable {
    let conversation: ConversationHeader
    let root: Message
    let replies: [Message]

    enum CodingKeys: String, CodingKey { case conversation, root, replies }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        conversation = try container.decode(ConversationHeader.self, forKey: .conversation)
        root = try container.decode(Message.self, forKey: .root)
        replies = try container.decodeIfPresent(Lossy<Message>.self, forKey: .replies)?.items ?? []
    }
}

/// A send, reaction, Got it or delete answers with the message as it is now
/// (null once a deleted message is gone).
nonisolated struct MessageUpdated: Decodable, Sendable {
    let message: Message?
}

nonisolated struct Message: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let parentId: String?
    let clientId: String?
    let sender: Sender
    let mine: Bool
    let body: String
    let createdAt: Date?
    let deleted: Bool
    let viaEmail: Bool
    let announcement: Announcement?
    let eventNotice: EventNotice?
    let taskNotice: TaskNotice?
    var reactions: [Reaction]
    let thread: ThreadSummary?
    let canDelete: Bool
    let canReport: Bool
    /// Your own message's email copy: where it went, or why it didn't. Nil for anyone else's.
    let email: EmailCopy?

    struct EmailCopy: Decodable, Sendable, Equatable {
        let sentTo: String?
        let error: String?
    }

    struct Sender: Decodable, Sendable, Equatable {
        /// Null for an email reply from a family not on the app.
        let id: String?
        let name: String
        let role: StaffRole?

        var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    }

    struct Announcement: Decodable, Sendable, Equatable {
        let id: String
        let subject: String
        let ask: Ask
        let acknowledged: Bool

        enum Ask: String, UnknownCaseDecodable {
            case none, ack, reply, unknown
        }

        /// Got it shows until the family has answered.
        var wantsGotIt: Bool { ask == .ack && !acknowledged }
    }

    struct Reaction: Decodable, Sendable, Equatable, Hashable {
        let emoji: String
        let count: Int
        let mine: Bool
        let names: [String]
    }

    struct ThreadSummary: Decodable, Sendable, Equatable {
        let count: Int
        let lastAt: Date?
        let names: [String]
    }

    enum CodingKeys: String, CodingKey {
        case id, parentId, clientId, sender, mine, body, createdAt, deleted, viaEmail
        case announcement, eventNotice, taskNotice, reactions, thread, canDelete, canReport, email
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        parentId = try container.decodeIfPresent(String.self, forKey: .parentId)
        clientId = try container.decodeIfPresent(String.self, forKey: .clientId)
        sender = try container.decode(Sender.self, forKey: .sender)
        mine = try container.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try? container.decodeIfPresent(Date.self, forKey: .createdAt)
        deleted = try container.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
        viaEmail = try container.decodeIfPresent(Bool.self, forKey: .viaEmail) ?? false
        // A card the app can't read is left off; the message still shows.
        announcement = try? container.decodeIfPresent(Announcement.self, forKey: .announcement)
        eventNotice = try? container.decodeIfPresent(EventNotice.self, forKey: .eventNotice)
        taskNotice = try? container.decodeIfPresent(TaskNotice.self, forKey: .taskNotice)
        reactions = try container.decodeIfPresent(Lossy<Reaction>.self, forKey: .reactions)?.items ?? []
        thread = try? container.decodeIfPresent(ThreadSummary.self, forKey: .thread)
        canDelete = try container.decodeIfPresent(Bool.self, forKey: .canDelete) ?? false
        canReport = try container.decodeIfPresent(Bool.self, forKey: .canReport) ?? false
        email = try? container.decodeIfPresent(EmailCopy.self, forKey: .email)
    }
}

/// A schedule change's card (app/utils/event-notice.ts): the event before and after.
nonisolated struct EventNotice: Decodable, Sendable, Equatable {
    let kind: Kind
    let eventType: EventType
    /// Games: "vs Eagles". Practices: null.
    let title: String?
    let before: Snapshot?
    let after: Snapshot
    let laterInSeries: Int?

    enum Kind: String, UnknownCaseDecodable {
        case changed, cancelled, restored, unknown
    }

    struct Snapshot: Decodable, Sendable, Equatable {
        let date: String
        let start: String?
        let end: String?
        let location: String?
        let arriveBy: String?
    }
}

/// A task reminder's card (app/utils/task-notice.ts).
nonisolated struct TaskNotice: Decodable, Sendable, Equatable {
    let items: [Item]
    let more: Int

    struct Item: Decodable, Sendable, Equatable {
        let taskId: String
        let title: String
        let dueDate: String?
        let kidNames: [String]
    }

    enum CodingKeys: String, CodingKey { case items, more }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent(Lossy<Item>.self, forKey: .items)?.items ?? []
        more = try container.decodeIfPresent(Int.self, forKey: .more) ?? 0
    }
}

// MARK: Report and block (POST /reports, /blocks)

nonisolated enum ReportReason: String, CaseIterable, Sendable, Identifiable {
    case harassment, inappropriate, spam, safety, other

    var id: String { rawValue }

    /// REPORT_REASON_LABELS in app/utils/moderation.ts.
    var label: String {
        switch self {
        case .harassment: "Bullying or harassment"
        case .inappropriate: "Sexual or violent content, or hate"
        case .spam: "Spam or a scam"
        case .safety: "A child may be at risk"
        case .other: "Something else"
        }
    }
}
