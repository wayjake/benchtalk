import Foundation

// The staff Families screen (roster.families, docs/api/v1/README.md):
// GET /teams/:teamId/families, inviting, team roles, one family's page, and
// Add and Edit family on a youth team. The server sends the words and the
// rules (who can be invited, who picks roles, what each role change does).

/// A short label and how it's coloured ("success", "warning", ...)
nonisolated struct ToneText: Decodable, Sendable, Equatable {
    let text: String
    let tone: String
}

nonisolated struct TeamFamilies: Decodable, Sendable, Equatable {
    /// An adult team: each player is invited as themselves and edited on the Roster
    let adult: Bool
    let isOwner: Bool
    let households: [FamilyHousehold]
    /// Players no one can be invited for yet: Add family for them
    let missing: [FamilyPlayer]
    let inviteAll: InviteAll?
    let words: Words

    struct InviteAll: Decodable, Sendable, Equatable {
        let count: Int
        /// "Invite 3 parents"
        let label: String
    }

    struct Words: Decodable, Sendable, Equatable {
        let title: String
        let add: String
        let summary: String
        /// Set when the server can't email: invites have to be shared by hand
        let noEmail: String?
        let emptyTitle: String
        let empty: String
        let missingTitle: String
        let missingHint: String
    }
}

nonisolated struct FamilyPlayer: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
}

/// The parents and guardians of the same players
nonisolated struct FamilyHousehold: Decodable, Sendable, Equatable, Identifiable {
    /// The first parent's email: opens the family's page and Edit family
    let email: String
    /// "Ava Lopez & Ruby Lopez"
    let name: String
    let players: [FamilyPlayer]
    let guestLabel: String?
    let parents: [FamilyParent]

    var id: String { email }
}

nonisolated struct FamilyParent: Decodable, Sendable, Equatable, Identifiable {
    let email: String
    let names: String
    /// Starts your private thread with them
    let key: String
    let status: String
    let badge: ToneText
    let staffRole: Role?
    /// A coach invite they haven't accepted yet
    let staffInvite: Role?
    let invitedAt: Date?
    let note: String?
    let noteTone: String
    /// The invite button ("Invite", "Resend", "Send new link", "Link new kids"), or nil
    let invite: InviteButton?
    let inviteUrl: URL?
    /// The owner's role picker, once they're on the app
    let role: RolePicker?

    var id: String { email }

    struct Role: Decodable, Sendable, Equatable {
        let value: String
        let label: String
    }
}

nonisolated struct InviteButton: Decodable, Sendable, Equatable {
    let label: String
    let primary: Bool
}

nonisolated struct RolePicker: Decodable, Sendable, Equatable {
    let current: String
    let choices: [RoleChoice]
}

nonisolated struct RoleChoice: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let value: String
    let label: String
    var id: String { value }
}

nonisolated struct InviteBody: Encodable, Sendable {
    let email: String?
    let all: Bool?

    static func one(_ email: String) -> InviteBody { InviteBody(email: email, all: nil) }
    static let everyone = InviteBody(email: nil, all: true)

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        if let email { try container.encode(email, forKey: .email) }
        if let all { try container.encode(all, forKey: .all) }
    }

    private enum Keys: String, CodingKey { case email, all }
}

nonisolated struct InvitesSent: Decodable, Sendable, Equatable {
    let summary: String
    let outcomes: [Outcome]

    struct Outcome: Decodable, Sendable, Equatable {
        let email: String
        /// sent, link-only, linked or no-players
        let result: String
        let url: URL?
    }
}

nonisolated struct RoleBody: Encodable, Sendable {
    let email: String
    let role: String
}

nonisolated struct RoleChanged: Decodable, Sendable, Equatable {
    let message: String
}

/// One family's page: the web's family panel
nonisolated struct FamilyDetail: Decodable, Sendable, Equatable {
    let email: String
    let label: String
    let key: String
    /// Nil on an adult team, where the player is the contact
    let parentNames: String?
    let players: [Player]
    let badge: ToneText
    /// How a message reaches them
    let reach: String
    let invite: InviteButton?
    let inviteUrl: URL?
    let upcoming: [Upcoming]
    let announcements: [Announcement]
    let notes: Notes
    let words: Words

    struct Player: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let notLinked: Bool
    }

    struct Upcoming: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let type: String
        let id: String
        let title: String
        /// YYYY-MM-DD
        let date: String
        /// HH:MM, or nil
        let time: String?
        let answers: [Answer]
    }

    struct Answer: Decodable, Sendable, Equatable {
        let playerId: String
        let text: String
        let tone: String
    }

    struct Announcement: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let subject: String
        let createdAt: Date
        let badge: ToneText
    }

    struct Notes: Decodable, Sendable, Equatable {
        /// The email the notes are kept under (GET /teams/:teamId/family-notes?family=)
        let email: String
        let count: Int
    }

    struct Words: Decodable, Sendable, Equatable {
        let family: String
        let upcoming: String
        let noUpcoming: String
        let noAnnouncements: String
    }
}

/// Add family and Edit family (youth teams)
nonisolated struct HouseholdForm: Decodable, Sendable, Equatable {
    let isNew: Bool
    let isOwner: Bool
    let guardians: [Guardian]
    /// What each role means for a new parent or guardian
    let newGuardianRoleHints: [String: String]
    let playerIds: [String]
    /// Other parents of some of these players, edited on their own
    let related: [Related]
    let roster: [RosterRow]
    let roles: [RoleChoice]
    /// Where a new guest's last day starts (YYYY-MM-DD)
    let suggestedGuestUntil: String
    let today: String
    let words: Words

    struct Guardian: Decodable, Sendable, Equatable {
        let originalEmail: String
        let name: String
        let email: String
        let phone: String
        let badge: ToneText
        let onApp: Bool
        /// A staff role, or "parent"
        let role: String
        /// The team's owner is always on the staff
        let roleLocked: Bool
        let roleHints: [String: String]
        /// Not invited, or the invite expired: Save and invite has someone to send to
        let needsInvite: Bool
        let staffInvitePending: Bool
    }

    struct Related: Decodable, Sendable, Equatable {
        let email: String
        let name: String
    }

    struct RosterRow: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let guestUntil: String?
        let guestLabel: String?
    }

    struct Words: Decodable, Sendable, Equatable {
        let title: String
        let description: String
        let save: String
        let saveInvite: String
        let onAppEmail: String
        let playersHint: String
        let related: String
        /// What Remove family does, or nil when adding
        let deleteHint: String?
    }
}

nonisolated struct FamilyHouseholdBody: Encodable, Sendable, Equatable {
    var guardians: [Guardian]
    var playerIds: [String]
    var guests: [Guest]
    var invite: Bool

    struct Guardian: Encodable, Sendable, Equatable {
        /// Nil for a new one
        let originalEmail: String?
        let name: String
        let email: String
        let phone: String
        let remove: Bool
        /// Only the owner's counts; nil leaves their role as it is
        let role: String?
    }

    struct Guest: Encodable, Sendable, Equatable {
        let playerId: String
        let guest: Bool
        let lastDay: String
    }
}

nonisolated struct HouseholdSaved: Decodable, Sendable, Equatable {
    let emails: [String]
    /// What happened to roles and invites, or nil
    let message: String?
}
