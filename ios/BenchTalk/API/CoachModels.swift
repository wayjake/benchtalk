import Foundation

// The coach side (Phase 2). Every coach route is /teams/:teamId/... and
// answers 404 for anyone not on that team's staff (docs/api/v1/README.md).

/// GET /teams/:teamId/home (schedule.overview)
nonisolated struct TeamHome: Decodable, Sendable, Equatable {
    struct Team: Decodable, Sendable, Equatable {
        let id: String
        let code: String
        let name: String
        let kind: TeamKind?
    }

    struct Words: Decodable, Sendable, Equatable {
        let family: String
        let families: String
    }

    struct Counts: Decodable, Sendable, Equatable {
        let yes: Int
        let no: Int
        let maybe: Int
        let none: Int
        /// "5 going · 1 maybe · 6 haven't answered"
        var summary: String {
            var parts = ["\(yes) going"]
            if maybe > 0 { parts.append("\(maybe) maybe") }
            if no > 0 { parts.append("\(no) can't") }
            if none > 0 { parts.append("\(none) haven't answered") }
            return parts.joined(separator: " · ")
        }
    }

    enum HomeAway: String, UnknownCaseDecodable { case home, away, unknown }

    struct Game: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let opponent: String?
        let date: String
        let time: String?
        let field: String?
        let homeAway: HomeAway?
        /// "HH:MM" to arrive by (the next game only)
        let arriveBy: String?
        /// The next game only
        let lineup: String?
        let plannedQuarters: [Int]?
        let rsvps: Counts?

        var title: String { opponent.map { "vs \($0)" } ?? "Game" }
    }

    struct Event: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let type: EventType
        let id: String
        let title: String
        let date: String
        let time: String?
        let endTime: String?
        let location: String?
        /// "HH:MM" to arrive by, or nil
        let arriveBy: String?
        let rsvps: Counts?
    }

    struct Player: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let jerseyNumber: Int?
    }

    struct NeedsYou: Decodable, Sendable, Equatable, Identifiable {
        enum Kind: String, UnknownCaseDecodable { case unread, moreUnread, announcement, unmatched, invite, missingEmail, unknown }
        let key: String
        let kind: Kind
        let title: String
        let detail: String?
        /// The conversation or announcement it's about
        let targetId: String?
        /// The same thing on the web, for what the app can't open yet
        let webPath: String
        var id: String { key }

        private enum CodingKeys: String, CodingKey { case key, kind, title, detail, targetId = "id", webPath }

        var systemImage: String {
            switch kind {
            case .unread, .moreUnread: "bubble.left.fill"
            case .announcement: "megaphone.fill"
            case .unmatched: "envelope.fill"
            case .invite: "person.badge.plus"
            case .missingEmail, .unknown: "person.crop.rectangle"
            }
        }
    }

    let team: Team
    let words: Words
    let today: String
    let nextGame: Game?
    let laterGames: [Game]
    let hasPastGames: Bool
    let comingUp: [Event]
    let roster: [Player]
    let needsYou: [NeedsYou]

    private enum CodingKeys: String, CodingKey {
        case team, words, today, nextGame, laterGames, hasPastGames, comingUp, roster, needsYou
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        team = try container.decode(Team.self, forKey: .team)
        words = try container.decodeIfPresent(Words.self, forKey: .words) ?? Words(family: "family", families: "families")
        today = try container.decode(String.self, forKey: .today)
        nextGame = try? container.decodeIfPresent(Game.self, forKey: .nextGame)
        laterGames = try container.decodeIfPresent(Lossy<Game>.self, forKey: .laterGames)?.items ?? []
        hasPastGames = try container.decodeIfPresent(Bool.self, forKey: .hasPastGames) ?? false
        comingUp = try container.decodeIfPresent(Lossy<Event>.self, forKey: .comingUp)?.items ?? []
        roster = try container.decodeIfPresent(Lossy<Player>.self, forKey: .roster)?.items ?? []
        needsYou = try container.decodeIfPresent(Lossy<NeedsYou>.self, forKey: .needsYou)?.items ?? []
    }
}
