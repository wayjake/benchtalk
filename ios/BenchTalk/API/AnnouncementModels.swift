import Foundation

// Coach Announcements (announcements.compose, announcements.tracker):
// /teams/:teamId/announcements... (docs/api/v1/README.md). The server works
// out the wording, the counts and who may remind; the app shows them.

/// What a family was asked for: "none", "ack" (Got it) or "reply"
typealias AnnouncementAsk = String

/// GET /teams/:teamId/announcements
nonisolated struct AnnouncementList: Decodable, Sendable, Equatable {
    let announcements: [Row]
    let webPath: String?

    struct Row: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let subject: String
        let ask: AnnouncementAsk
        let askLabel: String
        let createdAt: Date
        let total: Int
        let responded: Int
        let respondedLabel: String
        let replied: Int
        let failed: Int
        let bounced: Int
    }

    enum CodingKeys: String, CodingKey { case announcements, webPath }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        announcements = try container.decodeIfPresent(Lossy<Row>.self, forKey: .announcements)?.items ?? []
        webPath = try container.decodeIfPresent(String.self, forKey: .webPath)
    }

    init(announcements: [Row], webPath: String?) {
        self.announcements = announcements
        self.webPath = webPath
    }
}

/// The family words for this team: "family"/"families", or "player"/"players"
nonisolated struct FamilyWords: Decodable, Sendable, Equatable {
    let family: String
    let families: String

    func count(_ count: Int) -> String { "\(count) \(count == 1 ? family : families)" }
}

/// GET /teams/:teamId/announcements/new
nonisolated struct AnnouncementCompose: Decodable, Sendable, Equatable {
    let families: [Family]
    let from: String
    let hasOwnAddress: Bool
    let emailConfigured: Bool
    /// Not production: every family's copy goes here (the sender) instead
    let redirectedTo: String?
    let words: FamilyWords
    let asks: [Ask]
    let limits: Limits

    struct Family: Decodable, Sendable, Equatable, Identifiable {
        let email: String
        let label: String
        let onApp: Bool
        var id: String { email }
    }

    struct Ask: Decodable, Sendable, Equatable, Identifiable {
        let value: AnnouncementAsk
        let title: String
        let hint: String
        var id: String { value }
    }

    struct Limits: Decodable, Sendable, Equatable {
        let subject: Int
        let body: Int
    }
}

/// POST /teams/:teamId/announcements (and .../test)
nonisolated struct AnnouncementDraft: Encodable, Sendable, Equatable {
    let subject: String
    let body: String
    let ask: AnnouncementAsk
    let familyEmails: [String]
}

nonisolated struct AnnouncementSent: Decodable, Sendable { let id: String }
nonisolated struct AnnouncementTestSent: Decodable, Sendable { let sentTo: String }
nonisolated struct AnnouncementReminded: Decodable, Sendable { let reminded: Int }
nonisolated struct AnnouncementRetried: Decodable, Sendable {
    let resent: Int
    let stillFailed: Int
}

/// GET /teams/:teamId/announcements/:id
nonisolated struct AnnouncementTracker: Decodable, Sendable, Equatable {
    let announcement: Announcement
    let senderName: String
    let sentByMe: Bool
    /// Went to every family, so it's in the team chat
    let shared: Bool
    let words: FamilyWords
    let summary: Summary
    let filters: [Filter]
    let defaultFilter: String
    var recipients: [Recipient]
    /// Only for the sender: send again to families whose email didn't go
    let retry: Action?
    /// Only for the sender: remind who hasn't done what was asked
    let remind: Action?
    /// Someone else sent it privately: their families' replies are theirs
    let othersNote: String?
    let familiesLabel: String
    let webPath: String?

    struct Announcement: Decodable, Sendable, Equatable {
        let id: String
        let subject: String
        let body: String
        let ask: AnnouncementAsk
        let askLabel: String
        let createdAt: Date
    }

    struct Summary: Decodable, Sendable, Equatable {
        let responded: Int
        let total: Int
        let percent: Int
        let label: String
        let delivered: Int
        /// Nil until any email open is reported (opens aren't tracked everywhere)
        let opened: Int?
        let replied: Int
        /// Only when Got it was asked for
        let acknowledged: Int?
        let failed: Int
        let bounced: Int
        let note: String?
    }

    struct Filter: Decodable, Sendable, Equatable, Identifiable {
        let value: String
        let label: String
        let count: Int
        var id: String { value }
    }

    struct Action: Decodable, Sendable, Equatable {
        let count: Int
        let label: String
    }

    struct Recipient: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let label: String
        let email: String
        /// A test server sent their copy here instead
        let testCopyTo: String?
        let onApp: Bool
        let pushReady: Bool
        let state: String
        let badge: Badge
        let needsYou: Bool
        let needsYouReason: String?
        var needsReply: Bool
        let quiet: Bool
        let replied: Bool
        let acknowledged: Bool
        let lastReply: String?
        let error: String?
        let bounceReason: String?
        let sentAt: Date?
        let remindedAt: Date?
        let acknowledgedAt: Date?
        let acknowledgedBy: String?
        let timeline: [Step]
        /// Your private thread with them, or the team chat; nil for someone else's private copy
        let conversationId: String?
        /// The team chat copy, whose replies are in the thread under it
        let messageId: String?
        let mine: Bool
        let inTeamChat: Bool

        func matches(_ filter: String) -> Bool {
            switch filter {
            case "needs": needsYou
            case "quiet": quiet
            case "replied": replied
            case "ack": acknowledged
            default: true
            }
        }
    }

    struct Badge: Decodable, Sendable, Equatable {
        let text: String
        let tone: String
    }

    struct Step: Decodable, Sendable, Equatable {
        let label: String
        let time: Date
        let problem: Bool

        enum CodingKeys: String, CodingKey {
            case label, problem
            case time = "at"
        }
    }
}

nonisolated struct DoneBody: Encodable, Sendable { let done: Bool }
