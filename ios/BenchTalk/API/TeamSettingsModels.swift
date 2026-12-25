import Foundation

// A team's Settings (settings.team, settings.staff), GET /teams/:teamId/settings,
// with the web page's sentences (docs/api/v1/README.md, "Team settings").

nonisolated struct TeamSettings: Decodable, Sendable, Equatable {
    let isOwner: Bool
    let details: Details
    let arrival: Arrival
    let kind: Kind
    let staff: Staff
    /// The owner's pending staff invites; empty for anyone else
    let invites: [PendingInvite]
    /// The owner's Add to the team staff; nil for anyone else
    let invite: InviteForm?
    let archive: Archive
    let webPath: String

    struct Details: Decodable, Sendable, Equatable {
        let name: String
        let ageGroup: String?
        /// "Age group", or "Division" on an adult team
        let ageGroupLabel: String
        let placeholders: Placeholders
        let season: String?
        let region: String?
        let teamNumber: String?
        /// False on adult teams: no region or team number
        let league: Bool
        let format: String
        let hint: String
    }

    struct Placeholders: Decodable, Sendable, Equatable {
        let ageGroup: String
        let season: String
        let region: String
        let teamNumber: String
    }

    struct Arrival: Decodable, Sendable, Equatable {
        /// nil = no arrival time
        let gameMinutes: Int?
        let practiceMinutes: Int?
        /// The first is nil, "No arrival time"
        let choices: [Choice]
        let intro: String
        let hint: String
    }

    struct Choice: Decodable, Sendable, Equatable, Hashable {
        let minutes: Int?
        let label: String
    }

    struct Kind: Decodable, Sendable, Equatable {
        let current: TeamKind
        let choices: [KindChoice]
        let canChange: Bool
        let note: String
    }

    struct KindChoice: Decodable, Sendable, Equatable, Identifiable {
        let id: TeamKind
        let label: String
        let hint: String
    }

    struct Staff: Decodable, Sendable, Equatable {
        let intro: String
        let members: [Member]
        let ownerNote: String
        let roles: [Role]
    }

    struct Member: Decodable, Sendable, Equatable, Identifiable {
        let userId: String
        let name: String
        /// nil when the name is the email
        let email: String?
        let role: String
        let roleLabel: String
        let isOwner: Bool
        let isMe: Bool
        /// The owner changes everyone's role but their own
        let canChange: Bool

        var id: String { userId }
    }

    struct Role: Decodable, Sendable, Equatable, Identifiable, Hashable {
        let id: String
        let label: String
    }

    struct PendingInvite: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let email: String?
        let role: String
        let roleLabel: String
        let url: String
        /// "Expires Dec 28"
        let expires: String
    }

    struct InviteForm: Decodable, Sendable, Equatable {
        let intro: String
        let emailConfigured: Bool
    }

    struct Archive: Decodable, Sendable, Equatable {
        let archived: Bool
        let title: String
        let text: String
        let canChange: Bool
        let note: String?
    }
}

/// What a change did: the page as it is now, a sentence to show, and an invite made
nonisolated struct TeamSettingsActed: Decodable, Sendable {
    let page: TeamSettings
    let message: String
    let invite: StaffInviteMade?
}

nonisolated struct StaffInviteMade: Decodable, Sendable, Equatable {
    let email: String
    let url: String
    /// When false, share the link yourself
    let emailed: Bool
    let message: String
}

nonisolated struct TeamSettingsAction: Encodable, Sendable, Equatable {
    let action: String
    var name: String?
    var ageGroup: String?
    var season: String?
    var region: String?
    var teamNumber: String?
    var gameArriveMinutes: Int?
    var practiceArriveMinutes: Int?
    var kind: String?
    var email: String?
    var role: String?
    var userId: String?
    var inviteId: String?

    static func details(name: String, ageGroup: String, season: String, region: String, teamNumber: String) -> Self {
        Self(action: "updateTeam", name: name, ageGroup: ageGroup, season: season, region: region, teamNumber: teamNumber)
    }

    /// nil is no arrival time (left out of the JSON, which the server reads as none)
    static func arrival(game: Int?, practice: Int?) -> Self {
        Self(action: "arriveDefaults", gameArriveMinutes: game, practiceArriveMinutes: practice)
    }

    static func kind(_ kind: TeamKind) -> Self { Self(action: "setKind", kind: kind.rawValue) }
    static func invite(email: String, role: String) -> Self { Self(action: "invite", email: email, role: role) }
    static func revoke(_ inviteId: String) -> Self { Self(action: "revokeInvite", inviteId: inviteId) }
    static func setRole(_ userId: String, _ role: String) -> Self { Self(action: "setRole", role: role, userId: userId) }
    static func remove(_ userId: String) -> Self { Self(action: "removeMember", userId: userId) }
    static func archive(_ archive: Bool) -> Self { Self(action: archive ? "archive" : "unarchive") }
}
