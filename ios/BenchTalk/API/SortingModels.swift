import Foundation

// Emails to sort and coaches' notes on a family (messages.email-sorting,
// docs/api/v1/README.md): GET /teams/:teamId/emails-to-sort and
// /teams/:teamId/family-notes.

nonisolated struct EmailsToSort: Decodable, Sendable, Equatable {
    var emails: [Email]
    let families: [Family]
    let words: Words

    struct Email: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        /// The sender's name, or their address
        let from: String
        let fromEmail: String
        let subject: String?
        /// The start of what they wrote, quoted text left out
        let preview: String
        let receivedAt: Date
        /// False: SPF/DKIM/DMARC didn't pass, so it could be anyone
        let verified: Bool
        let autoReply: Bool
    }

    struct Family: Decodable, Sendable, Equatable, Hashable {
        let email: String
        let label: String
    }

    struct Words: Decodable, Sendable, Equatable {
        let intro: String
        let pick: String
        let empty: String
        let noFamilies: String
    }

    enum CodingKeys: String, CodingKey { case emails, families, words }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        emails = try container.decodeIfPresent(Lossy<Email>.self, forKey: .emails)?.items ?? []
        families = try container.decodeIfPresent(Lossy<Family>.self, forKey: .families)?.items ?? []
        words = try container.decode(Words.self, forKey: .words)
    }
}

/// POST /teams/:teamId/emails-to-sort/:emailId
nonisolated struct SortEmailBody: Encodable, Sendable {
    let action: String
    let familyEmail: String?

    static func move(to familyEmail: String) -> Self { Self(action: "move", familyEmail: familyEmail) }
    static let ignore = Self(action: "ignore", familyEmail: nil)
}

nonisolated struct EmailSorted: Decodable, Sendable {
    /// Move: your private thread with the family, where the email now is
    let conversationId: String?
}

nonisolated struct FamilyNotes: Decodable, Sendable, Equatable {
    /// The email the notes are kept under
    let family: String
    let notes: [Note]
    /// The longest note kept
    let max: Int
    let words: Words

    struct Note: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let body: String
        let createdAt: Date
        let authorName: String
        /// Yours, so you can delete it
        let mine: Bool
    }

    struct Words: Decodable, Sendable, Equatable {
        let title: String
        let empty: String
        let placeholder: String
    }

    enum CodingKeys: String, CodingKey { case family, notes, max, words }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        family = try container.decode(String.self, forKey: .family)
        notes = try container.decodeIfPresent(Lossy<Note>.self, forKey: .notes)?.items ?? []
        max = try container.decodeIfPresent(Int.self, forKey: .max) ?? 2000
        words = try container.decode(Words.self, forKey: .words)
    }
}

nonisolated struct NewFamilyNote: Encodable, Sendable {
    let family: String
    let body: String
}
