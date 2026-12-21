import Foundation

// The lineup planner (lineups.planner, docs/api/v1/README.md):
// GET and POST /teams/:teamId/games/:gameId/lineup. The server sends the rules:
// the format's formations and where each position stands, each quarter's
// formation, who is on the field, on the bench or out, the counts, and what
// changes from one quarter to the next. Every edit answers with the planner as
// it is now.

nonisolated struct LineupPage: Decodable, Sendable, Equatable {
    let game: Game
    let format: String
    let formations: [Formation]
    /// "Ready", "Not started" or "2 of 4 quarters"
    let progress: String
    let players: [Player]
    let quarters: [Quarter]
    /// The public link for families while one is live (24 hours)
    let shareUrl: URL?
    /// The planner on the web, for the AI assistant and Game day
    let webPath: String

    struct Game: Decodable, Sendable, Equatable {
        let id: String
        let title: String
        let opponent: String?
        let date: String
        let time: String?
        let field: String?
        let homeAway: HomeAway?
        let cancelled: Bool
    }

    struct Formation: Decodable, Sendable, Equatable, Identifiable {
        let index: Int
        let key: String
        let name: String
        let positions: [Position]
        var id: Int { index }
    }

    struct Position: Decodable, Sendable, Equatable, Identifiable {
        let number: Int
        /// 0 to 100 across the field (`x`)
        let across: Double
        /// 0 to 100 down the field (`y`); the team's goal is at the bottom
        let down: Double
        let abbreviation: String
        var id: Int { number }

        enum CodingKeys: String, CodingKey {
            case number, abbreviation
            case across = "x"
            case down = "y"
        }
    }

    struct Player: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let jerseyNumber: Int?
        let photoUrl: URL?
        /// Preferred, like "GK"
        let positions: [String]
        let quartersOn: Int
        let quartersBench: Int
        let quartersOut: Int
    }

    struct Quarter: Decodable, Sendable, Equatable, Identifiable {
        let quarter: Int
        /// An index into `formations`
        let formation: Int
        let field: [Spot]
        let bench: [String]
        let out: [Out]
        /// Nil for the first quarter
        let changes: Changes?
        var id: Int { quarter }

        struct Spot: Decodable, Sendable, Equatable {
            let position: Int
            let playerId: String
        }

        struct Out: Decodable, Sendable, Equatable {
            let playerId: String
            let reason: OutReason
        }

        struct Changes: Decodable, Sendable, Equatable {
            let comingOn: [Move]
            let goingOff: [Move]
            let moving: [Move]

            var isEmpty: Bool { comingOn.isEmpty && goingOff.isEmpty && moving.isEmpty }

            /// One change: `position` for coming on (where to) and going off (where from); `from` and `to` for moving.
            struct Move: Decodable, Sendable, Equatable {
                let playerId: String
                let position: Int?
                let from: Int?
                let to: Int?
            }
        }
    }

    func quarter(_ number: Int) -> Quarter? { quarters.first { $0.quarter == number } }
    func player(_ id: String) -> Player? { players.first { $0.id == id } }
    func formation(of quarter: Quarter) -> Formation? { formations.first { $0.index == quarter.formation } }

    /// Abbreviation of a position on a quarter's formation, or "#n"
    func label(_ position: Int?, in quarter: Quarter) -> String {
        guard let position else { return "" }
        return formation(of: quarter)?.positions.first { $0.number == position }?.abbreviation ?? "#\(position)"
    }

    /// Where each player is in a quarter
    func place(of playerId: String, in quarter: Quarter) -> Place {
        if let out = quarter.out.first(where: { $0.playerId == playerId }) { return .out(out.reason) }
        if let spot = quarter.field.first(where: { $0.playerId == playerId }) { return .field(spot.position) }
        if quarter.bench.contains(playerId) { return .bench }
        return .unplaced
    }

    /// Players not on the field, the bench or out this quarter, by name
    func unplaced(in quarter: Quarter) -> [Player] {
        players.filter { place(of: $0.id, in: quarter) == .unplaced }
    }

    /// Quarters with anyone on the field
    var plannedQuarters: Set<Int> { Set(quarters.filter { !$0.field.isEmpty }.map(\.quarter)) }
}

nonisolated enum OutReason: String, UnknownCaseDecodable {
    case absent, injured, unknown

    var label: String {
        switch self {
        case .absent: "Absent"
        case .injured: "Injured"
        case .unknown: "Out"
        }
    }
}

nonisolated enum Place: Equatable, Sendable {
    case field(Int)
    case bench
    case out(OutReason)
    case unplaced
}

/// One change to the lineup, as the server reads it. Leave out what an action doesn't use.
nonisolated struct LineupEdit: Encodable, Sendable, Equatable {
    var action: String
    var quarter: Int?
    var playerId: String?
    var position: Int?
    var quarters: [Int]?
    var reason: String?
    var formation: Int?
    var from: Int?
    var to: Int?

    static func assign(_ playerId: String, to position: Int, quarter: Int) -> Self {
        .init(action: "assign", quarter: quarter, playerId: playerId, position: position)
    }
    static func bench(_ playerId: String, quarter: Int) -> Self { .init(action: "bench", quarter: quarter, playerId: playerId) }
    static func unplace(_ playerId: String, quarter: Int) -> Self { .init(action: "unplace", quarter: quarter, playerId: playerId) }
    static func out(_ playerId: String, quarters: [Int], reason: OutReason) -> Self {
        .init(action: "out", playerId: playerId, quarters: quarters.sorted(), reason: reason.rawValue)
    }
    static func back(_ playerId: String, quarter: Int) -> Self { .init(action: "back", quarter: quarter, playerId: playerId) }
    static func formation(_ index: Int, quarter: Int) -> Self { .init(action: "formation", quarter: quarter, formation: index) }
    static func copy(from: Int, to: Int) -> Self { .init(action: "copy", from: from, to: to) }
    static let clear = Self(action: "clear")
    static let share = Self(action: "share")
}
