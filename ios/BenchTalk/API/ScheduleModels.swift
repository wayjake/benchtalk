import Foundation

// GET /family/schedule, PUT /rsvps and the job spot calls, as in
// docs/api/v1/README.md ("Family schedule") and its fixtures. The server
// decides who can answer, what changed and which jobs this family can take
// (app/utils/family-schedule.ts); the app shows what it's told.

nonisolated struct FamilySchedule: Decodable, Sendable, Equatable {
    /// The server's today, "YYYY-MM-DD": Today and Tomorrow come from it, not the phone.
    let today: String
    let kids: [ScheduleKid]
    let guestTeams: [GuestTeam]
    let tournaments: [Tournament]
    var events: [ScheduleEvent]
    /// The game shown as Next game, chosen by the server: the first one not
    /// cancelled and not over, so a game today moves on once it ends.
    let nextGameKey: String?

    var nextGame: ScheduleEvent? { nextGameKey.flatMap { key in events.first { $0.key == key } } }

    struct GuestTeam: Decodable, Sendable, Equatable {
        let teamId: String
        let teamName: String
        let lastDay: String
    }

    enum CodingKeys: String, CodingKey { case today, kids, guestTeams, tournaments, events, nextGameKey }

    init(today: String, kids: [ScheduleKid], guestTeams: [GuestTeam], tournaments: [Tournament], events: [ScheduleEvent], nextGameKey: String?) {
        self.today = today
        self.kids = kids
        self.guestTeams = guestTeams
        self.tournaments = tournaments
        self.events = events
        self.nextGameKey = nextGameKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decode(String.self, forKey: .today)
        kids = try container.decodeIfPresent(Lossy<ScheduleKid>.self, forKey: .kids)?.items ?? []
        guestTeams = try container.decodeIfPresent(Lossy<GuestTeam>.self, forKey: .guestTeams)?.items ?? []
        tournaments = try container.decodeIfPresent(Lossy<Tournament>.self, forKey: .tournaments)?.items ?? []
        events = try container.decodeIfPresent(Lossy<ScheduleEvent>.self, forKey: .events)?.items ?? []
        // A server from before 2026-12-19 doesn't send it: the first game not cancelled, as before
        nextGameKey = container.contains(.nextGameKey)
            ? try container.decodeIfPresent(String.self, forKey: .nextGameKey)
            : events.first { $0.type == .game && !$0.cancelled }?.key
    }
}

nonisolated struct ScheduleKid: Decodable, Sendable, Equatable, Identifiable {
    let playerId: String
    let name: String
    let teamId: String
    let teamCode: String?
    let teamName: String
    let teamKind: TeamKind?
    let guestUntil: String?

    var id: String { "\(playerId):\(teamId)" }
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

nonisolated struct Tournament: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let teamId: String
    let name: String
    let startDate: String
    let endDate: String
    let location: String?
    let notes: String?
    /// How many of the schedule's games are in it.
    let games: Int?
}

nonisolated enum EventType: String, UnknownCaseDecodable, Encodable {
    case game, practice, unknown
}

nonisolated enum RSVPStatus: String, UnknownCaseDecodable, Encodable, CaseIterable {
    case yes, maybe, no, unknown

    /// The three a person can pick.
    static let choices: [RSVPStatus] = [.yes, .maybe, .no]

    var label: String {
        switch self {
        case .yes: "Going"
        case .maybe: "Maybe"
        case .no: "Can't go"
        case .unknown: "Answered"
        }
    }
}

nonisolated struct ScheduleEvent: Decodable, Sendable, Equatable, Identifiable {
    /// "game-<id>" or "practice-<id>": unique across both kinds.
    let key: String
    let type: EventType
    let id: String
    let teamId: String
    /// "YYYY-MM-DD"
    let date: String
    /// "HH:MM", 24-hour, the field's wall clock.
    let time: String?
    let endTime: String?
    let title: String
    let location: String?
    let homeAway: HomeAway?
    let notes: String?
    let arriveBy: String?
    let cancelled: Bool
    let tournament: TournamentRef?
    /// RSVPs and job spots can still change.
    let canAnswer: Bool
    var players: [EventPlayer]
    let changes: [EventChange]
    var jobs: [EventJob]

    struct TournamentRef: Decodable, Sendable, Equatable {
        let id: String
        let name: String
    }

    enum CodingKeys: String, CodingKey {
        case key, type, id, teamId, date, time, endTime, title, location, homeAway, notes, arriveBy, cancelled, tournament, canAnswer, players, changes, jobs
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        key = try values.decode(String.self, forKey: .key)
        type = try values.decode(EventType.self, forKey: .type)
        id = try values.decode(String.self, forKey: .id)
        teamId = try values.decode(String.self, forKey: .teamId)
        date = try values.decode(String.self, forKey: .date)
        time = try values.decodeIfPresent(String.self, forKey: .time)
        endTime = try values.decodeIfPresent(String.self, forKey: .endTime)
        title = try values.decode(String.self, forKey: .title)
        location = try values.decodeIfPresent(String.self, forKey: .location)
        homeAway = try? values.decodeIfPresent(HomeAway.self, forKey: .homeAway)
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
        arriveBy = try values.decodeIfPresent(String.self, forKey: .arriveBy)
        cancelled = try values.decodeIfPresent(Bool.self, forKey: .cancelled) ?? false
        tournament = try? values.decodeIfPresent(TournamentRef.self, forKey: .tournament)
        canAnswer = try values.decodeIfPresent(Bool.self, forKey: .canAnswer) ?? false
        players = try values.decodeIfPresent(Lossy<EventPlayer>.self, forKey: .players)?.items ?? []
        changes = try values.decodeIfPresent(Lossy<EventChange>.self, forKey: .changes)?.items.filter { $0.field != .unknown } ?? []
        jobs = try values.decodeIfPresent(Lossy<EventJob>.self, forKey: .jobs)?.items ?? []
    }

    /// The earlier value of a detail that changed, if it did.
    func change(_ field: EventChange.Field) -> EventChange? { changes.first { $0.field == field } }
}

nonisolated enum HomeAway: String, UnknownCaseDecodable {
    case home, away, unknown
}

nonisolated struct EventPlayer: Decodable, Sendable, Equatable {
    let playerId: String
    var answer: RSVPAnswer?
}

nonisolated struct RSVPAnswer: Decodable, Sendable, Equatable {
    let status: RSVPStatus
    let byMe: Bool
    /// The first name of whoever answered, when it wasn't this person.
    let byName: String?
}

/// One detail changed since families last planned around it. `was` is the
/// old value; nil means there wasn't one (no place, no arrival time).
nonisolated struct EventChange: Decodable, Sendable, Equatable {
    enum Field: String, UnknownCaseDecodable {
        case date, time, location, arriveBy, unknown
    }
    let field: Field
    let was: String?
    /// For `time`: the old end.
    let wasEnd: String?
}

nonisolated struct EventJob: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let details: String?
    let timing: Timing?
    let mode: Mode
    let spots: Int
    let openSpots: Int
    let holders: [Holder]
    let canTake: Bool
    let canGiveBack: Bool

    enum Timing: String, UnknownCaseDecodable { case before, during, after, unknown }
    enum Mode: String, UnknownCaseDecodable { case volunteer, assigned, unknown }

    struct Holder: Decodable, Sendable, Equatable {
        let signupId: String
        let label: String
        let mine: Bool
    }

    enum CodingKeys: String, CodingKey { case id, title, details, timing, mode, spots, openSpots, holders, canTake, canGiveBack }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        details = try values.decodeIfPresent(String.self, forKey: .details)
        timing = try? values.decodeIfPresent(Timing.self, forKey: .timing)
        mode = (try? values.decode(Mode.self, forKey: .mode)) ?? .unknown
        spots = try values.decodeIfPresent(Int.self, forKey: .spots) ?? 0
        openSpots = try values.decodeIfPresent(Int.self, forKey: .openSpots) ?? 0
        holders = try values.decodeIfPresent(Lossy<Holder>.self, forKey: .holders)?.items ?? []
        canTake = try values.decodeIfPresent(Bool.self, forKey: .canTake) ?? false
        canGiveBack = try values.decodeIfPresent(Bool.self, forKey: .canGiveBack) ?? false
    }

    var mine: Holder? { holders.first(where: \.mine) }
}

// MARK: Answers to the writes

nonisolated struct RSVPSaved: Decodable, Sendable {
    let rsvp: Saved
    struct Saved: Decodable, Sendable {
        let playerId: String
        let eventType: EventType
        let eventId: String
        let status: RSVPStatus
    }
}

nonisolated struct JobUpdated: Decodable, Sendable {
    /// Null when the job was deleted meanwhile.
    let job: EventJob?
}
