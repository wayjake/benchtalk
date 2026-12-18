import Foundation

// The staff Roster (roster.players, docs/api/v1/README.md):
// GET /teams/:teamId/players, the add and edit player forms, saving, ending a
// guest's time, removing, and a player's photo. The server sends the words and
// the rules (who's a guest, past guests, the format's positions).

nonisolated struct TeamRoster: Decodable, Sendable, Equatable {
    let players: [RosterPlayer]
    /// Guests whose last day is over: their families no longer see the team
    let pastGuests: [RosterPlayer]
    /// The web Roster, where importing from a file stays
    let importPath: String
    let words: Words

    struct Words: Decodable, Sendable, Equatable {
        let empty: String
        let pastGuests: String
    }
}

nonisolated struct RosterPlayer: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let jerseyNumber: Int?
    let description: String?
    let photoUrl: URL?
    /// Abbreviations, like "GK"
    let positions: [String]
    /// "Guest until Sun, Dec 27", "Guest, ended Dec 10", or nil for a regular player
    let guestLabel: String?
}

/// The Add and Edit player forms: the player (nil when adding) and the choices.
nonisolated struct PlayerForm: Decodable, Sendable, Equatable {
    let player: Player?
    /// An adult team: the player's own email and an emergency contact, no family
    let adult: Bool
    let positionGroups: [PositionGroup]
    /// Where a new guest's last day starts (YYYY-MM-DD)
    let suggestedGuestUntil: String
    let today: String
    let words: Words

    nonisolated enum GuestStatus: String, Decodable, Sendable, Equatable {
        case regular, guest, archived, unknown

        init(from decoder: any Decoder) throws {
            self = GuestStatus(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
        }
    }

    struct Player: Decodable, Sendable, Equatable {
        let id: String
        let name: String
        let jerseyNumber: Int?
        let description: String?
        let photoUrl: URL?
        let positions: [String]
        let guestUntil: String?
        let guestStatus: GuestStatus
        let guestLabel: String?
        /// Adult teams only
        let contacts: PlayerContacts?
    }

    struct PositionGroup: Decodable, Sendable, Equatable, Identifiable {
        let label: String
        let positions: [Position]
        var id: String { label }
    }

    struct Position: Decodable, Sendable, Equatable, Identifiable {
        let abbreviation: String
        let name: String
        var id: String { abbreviation }
    }

    struct Words: Decodable, Sendable, Equatable {
        let guest: String
        let lastDay: String
        /// Shown on a past guest: how to bring them back
        let archived: String?
        /// Beside End guest access now, on a current guest only
        let endGuest: String?
        let notes: String
        let positions: String
    }
}

/// An adult player's own email and phone, and one emergency contact. Empty strings when unknown.
nonisolated struct PlayerContacts: Codable, Sendable, Equatable {
    var email: String
    var phone: String
    var emergencyName: String
    var emergencyPhone: String
    var emergencyEmail: String

    static let empty = PlayerContacts(email: "", phone: "", emergencyName: "", emergencyPhone: "", emergencyEmail: "")
}

/// What happens to the photo when the player is saved.
nonisolated enum PhotoChange: Sendable, Equatable {
    case keep
    case remove
    /// The address the file host answered with
    case set(URL)
}

/// POST /players and PUT /players/:id. Every field the form shows is sent;
/// `photoUrl` is left out to keep the photo and null to remove it, and
/// `contacts` is sent only on an adult team.
nonisolated struct PlayerBody: Encodable, Sendable, Equatable {
    let name: String
    let jerseyNumber: Int?
    let description: String?
    let positions: [String]
    /// YYYY-MM-DD makes them a guest until then; nil a regular player
    let guestUntil: String?
    let photo: PhotoChange
    let contacts: PlayerContacts?

    private enum Keys: String, CodingKey {
        case name, jerseyNumber, description, positions, guestUntil, photoUrl, contacts
    }

    func encode(to encoder: any Encoder) throws {
        var out = encoder.container(keyedBy: Keys.self)
        try out.encode(name, forKey: .name)
        try out.encode(jerseyNumber, forKey: .jerseyNumber)
        try out.encode(description, forKey: .description)
        try out.encode(positions, forKey: .positions)
        try out.encode(guestUntil, forKey: .guestUntil)
        switch photo {
        case .keep: break
        case .remove: try out.encodeNil(forKey: .photoUrl)
        case .set(let url): try out.encode(url.absoluteString, forKey: .photoUrl)
        }
        if let contacts { try out.encode(contacts, forKey: .contacts) }
    }
}

/// A player added or saved: their roster row, and for a youth guest the web's
/// Edit family page (their family is usually invited straight away).
nonisolated struct PlayerSaved: Decodable, Sendable, Equatable {
    let player: RosterPlayer
    let familyPath: String?
}

/// POST /players/photo: where to send the photo.
nonisolated struct PlayerPhotoTarget: Decodable, Sendable, Equatable {
    let upload: UploadTarget
}

/// The file host's answer to an upload: `ufsUrl` is the file's address.
nonisolated struct UploadedFile: Decodable, Sendable, Equatable {
    let ufsUrl: URL
}
