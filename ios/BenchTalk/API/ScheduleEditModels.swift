import Foundation

// Adding and editing games, practices and tournaments (schedule.staff):
// /teams/:teamId/games, /practices and /tournaments (docs/api/v1/README.md).
// Each form's GET says what it starts with and its choices; the server checks
// the fields with the web form's rules and answers a refusal with the message
// to show.

/// One choice for how early families should arrive. `minutes` nil follows the
/// team's default, 0 is none.
nonisolated struct ArriveOption: Decodable, Sendable, Equatable, Hashable, Identifiable {
    let minutes: Int?
    let label: String
    var id: String { minutes.map(String.init) ?? "default" }
}

/// "Notify families about this change": the line under the switch
nonisolated struct NotifyBox: Decodable, Sendable, Equatable {
    let hint: String
}

/// GET /teams/:teamId/games/new and /games/:gameId
nonisolated struct GameForm: Decodable, Sendable, Equatable {
    struct Values: Decodable, Sendable, Equatable {
        let opponent: String?
        let date: String?
        let time: String?
        let homeAway: String?
        let field: String?
        let familyNotes: String?
        let coachNotes: String?
        let arriveMinutes: Int?
        let tournamentId: String?
    }

    struct TournamentChoice: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let startDate: String
        let endDate: String
        let dates: String
    }

    struct Limits: Decodable, Sendable, Equatable {
        let familyNotes: Int?
    }

    /// nil for a new game
    let id: String?
    let values: Values
    let cancelled: Bool
    let arriveOptions: [ArriveOption]
    /// Not over yet, plus the one it's in. Empty: no picker.
    let tournaments: [TournamentChoice]
    /// Editing a game that isn't cancelled
    let notify: NotifyBox?
    let limits: Limits?
}

/// POST /teams/:teamId/games and PATCH /games/:gameId: the whole form
nonisolated struct GameBody: Encodable, Sendable, Equatable {
    var opponent: String
    var date: String
    var time: String?
    var homeAway: String
    var field: String?
    var familyNotes: String?
    var coachNotes: String?
    /// nil follows the team default
    var arriveMinutes: Int?
    var tournamentId: String?
    var notifyFamilies: Bool?
}

/// GET /teams/:teamId/practices/new and /practices/:practiceId
nonisolated struct PracticeForm: Decodable, Sendable, Equatable {
    struct Values: Decodable, Sendable, Equatable {
        let date: String
        let startTime: String?
        let endTime: String?
        let location: String?
        let notes: String?
        let arriveMinutes: Int?
    }

    /// What a new practice starts as
    struct Series: Decodable, Sendable, Equatable {
        let repeatKind: String
        /// 0 = Sunday
        let weekdays: [Int]
        let endDate: String
        let max: Int?

        enum CodingKeys: String, CodingKey {
            case repeatKind = "repeat"
            case weekdays, endDate, max
        }
    }

    /// The Cancel (or Restore) sheet
    struct StatusChange: Decodable, Sendable, Equatable {
        /// "cancelled" or "scheduled"
        let to: String
        let title: String
        let body: String
        let notifyByDefault: Bool
        let hint: String
        let summary: String
    }

    struct Limits: Decodable, Sendable, Equatable {
        let location: Int?
        let notes: Int?
        let noticeTitle: Int?
        let noticeBody: Int?
    }

    /// nil for a new practice
    let id: String?
    let values: Values
    let series: Series?
    let cancelled: Bool
    let weekly: Bool
    /// The later practices in its series; 0: don't offer the series choices
    let laterInSeries: Int
    let arriveOptions: [ArriveOption]
    let notify: NotifyBox?
    let statusChange: StatusChange?
    let limits: Limits?
}

/// POST /teams/:teamId/practices
nonisolated struct NewPracticeBody: Encodable, Sendable, Equatable {
    /// "once" or "weekly"
    var `repeat`: String
    var startDate: String
    var endDate: String?
    var weekdays: [Int]?
    var startTime: String?
    var endTime: String?
    var location: String?
    var notes: String?
    var arriveMinutes: Int?
}

/// PATCH /teams/:teamId/practices/:practiceId: the whole form
nonisolated struct PracticeBody: Encodable, Sendable, Equatable {
    var date: String
    var startTime: String?
    var endTime: String?
    var location: String?
    var notes: String?
    var arriveMinutes: Int?
    var applyToSeries: Bool?
    var notifyFamilies: Bool?
}

/// POST /teams/:teamId/practices/:practiceId/status
nonisolated struct PracticeStatusBody: Encodable, Sendable, Equatable {
    /// "cancelled" or "scheduled"
    var status: String
    var notify: Bool
    var title: String?
    var body: String?
}

nonisolated struct PracticesCreated: Decodable, Sendable, Equatable {
    let ids: [String]
    let count: Int
}

nonisolated struct PracticesDeleted: Decodable, Sendable, Equatable {
    let deleted: Int
}

nonisolated struct Created: Decodable, Sendable, Equatable {
    let id: String
}

/// GET /teams/:teamId/tournaments/:id, and PATCH's answer with `note`
nonisolated struct TournamentPage: Decodable, Sendable, Equatable {
    struct Tournament: Decodable, Sendable, Equatable {
        let id: String
        let name: String
        let startDate: String
        let endDate: String
        let dates: String
        let location: String?
        /// What families see
        let notes: String?
    }

    struct Game: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let title: String
        let opponent: String?
        let date: String
        let time: String?
        let location: String?
        let cancelled: Bool
    }

    let tournament: Tournament
    let games: [Game]
    /// How many files are attached; they're on the web page
    let files: Int
    let webPath: String
    /// After an edit: games that left it because they aren't on its days any more
    let note: String?

    enum CodingKeys: String, CodingKey { case tournament, games, files, webPath, note }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tournament = try values.decode(Tournament.self, forKey: .tournament)
        games = try values.decodeIfPresent(Lossy<Game>.self, forKey: .games)?.items ?? []
        files = try values.decodeIfPresent(Int.self, forKey: .files) ?? 0
        webPath = try values.decode(String.self, forKey: .webPath)
        note = try values.decodeIfPresent(String.self, forKey: .note)
    }
}

/// POST /teams/:teamId/tournaments and PATCH /tournaments/:id
nonisolated struct TournamentBody: Encodable, Sendable, Equatable {
    var name: String
    var startDate: String
    var endDate: String?
    var location: String?
    var notes: String?
}

nonisolated struct Deleted: Decodable, Sendable, Equatable {
    let deleted: Bool
}

/// The server's days and times ("2026-12-05", "09:30") as the pickers' Dates
/// and back: calendar days and wall-clock times where the phone is, written
/// with a fixed calendar and digits whatever the phone's settings.
nonisolated enum FormDates {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = .current
        return calendar
    }()

    static func day(_ iso: String?) -> Date? {
        iso.flatMap { APIDate.day($0, calendar: calendar) }
    }

    static func iso(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "17:30" as today at 5:30 PM
    static func time(_ hhmm: String?, on day: Date = .now) -> Date? {
        guard let hhmm else { return nil }
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }

    static func hhmm(_ date: Date) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Text a form sends: trimmed, nil when empty
    static func text(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
