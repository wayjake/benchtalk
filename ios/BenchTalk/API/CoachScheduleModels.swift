import Foundation

// The coach Schedule and event page (schedule.staff, schedule.event,
// schedule.jobs): /teams/:teamId/schedule and /teams/:teamId/events/...
// (docs/api/v1/README.md). The server decides the order, what can still
// change and who a job can go to; the app shows it.

typealias RSVPCounts = TeamHome.Counts

/// GET /teams/:teamId/schedule
nonisolated struct TeamSchedule: Decodable, Sendable, Equatable {
    /// One row of the Schedule: a game or practice, or a tournament above its games.
    enum Item: Sendable, Equatable, Identifiable {
        case event(Event)
        case tournament(Tournament)

        var id: String {
            switch self {
            case .event(let event): event.key
            case .tournament(let tournament): "tournament-\(tournament.id)"
            }
        }
    }

    struct Event: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let type: EventType
        let id: String
        let date: String
        let time: String?
        let endTime: String?
        let title: String
        let location: String?
        let homeAway: TeamHome.HomeAway?
        let arriveBy: String?
        let cancelled: Bool
        let weekly: Bool
        let familyNotes: String?
        /// The coach's own notes: staff only
        let coachNotes: String?
        let tournament: ScheduleEvent.TournamentRef?
        let rsvps: RSVPCounts?
        let jobs: [JobLine]
        let expenses: [Expense]
        let webPath: String
        let editPath: String?
        let lineupPath: String?

        enum CodingKeys: String, CodingKey {
            case key, type, id, date, time, endTime, title, location, homeAway, arriveBy, cancelled, weekly
            case familyNotes, coachNotes, tournament, rsvps, jobs, expenses, webPath, editPath, lineupPath
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            key = try values.decode(String.self, forKey: .key)
            type = try values.decode(EventType.self, forKey: .type)
            id = try values.decode(String.self, forKey: .id)
            date = try values.decode(String.self, forKey: .date)
            time = try values.decodeIfPresent(String.self, forKey: .time)
            endTime = try values.decodeIfPresent(String.self, forKey: .endTime)
            title = try values.decode(String.self, forKey: .title)
            location = try values.decodeIfPresent(String.self, forKey: .location)
            homeAway = try? values.decodeIfPresent(TeamHome.HomeAway.self, forKey: .homeAway)
            arriveBy = try values.decodeIfPresent(String.self, forKey: .arriveBy)
            cancelled = try values.decodeIfPresent(Bool.self, forKey: .cancelled) ?? false
            weekly = try values.decodeIfPresent(Bool.self, forKey: .weekly) ?? false
            familyNotes = try values.decodeIfPresent(String.self, forKey: .familyNotes)
            coachNotes = try values.decodeIfPresent(String.self, forKey: .coachNotes)
            tournament = try? values.decodeIfPresent(ScheduleEvent.TournamentRef.self, forKey: .tournament)
            rsvps = try? values.decodeIfPresent(RSVPCounts.self, forKey: .rsvps)
            jobs = try values.decodeIfPresent(Lossy<JobLine>.self, forKey: .jobs)?.items ?? []
            expenses = try values.decodeIfPresent(Lossy<Expense>.self, forKey: .expenses)?.items ?? []
            webPath = try values.decode(String.self, forKey: .webPath)
            editPath = try values.decodeIfPresent(String.self, forKey: .editPath)
            lineupPath = try values.decodeIfPresent(String.self, forKey: .lineupPath)
        }
    }

    /// "Snacks: Ava's family, 1 open"
    struct JobLine: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let title: String
        let holders: [String]
        let openSpots: Int

        var summary: String {
            var parts = holders
            if openSpots > 0 { parts.append("\(openSpots) open") }
            return "\(title): \(parts.isEmpty ? "nobody yet" : parts.joined(separator: ", "))"
        }
    }

    struct Expense: Decodable, Sendable, Equatable, Identifiable {
        let itemId: String
        let name: String
        let cents: Int
        var id: String { itemId }
    }

    struct Tournament: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let startDate: String
        let endDate: String
        let location: String?
        let games: Int
        let webPath: String
    }

    struct PastGame: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let id: String
        let date: String
        let time: String?
        let title: String
        let location: String?
        let homeAway: TeamHome.HomeAway?
        let coachNotes: String?
        let lineupPath: String?
    }

    struct WebPaths: Decodable, Sendable, Equatable {
        let addGame: String?
        let addPractice: String?
        let addTournament: String?
        let jobsByFamily: String?
    }

    let today: String
    let upcoming: [Item]
    let past: [PastGame]
    let webPaths: WebPaths

    private enum CodingKeys: String, CodingKey { case today, upcoming, past, webPaths }

    /// An item of a kind this version doesn't know is left out.
    private struct RawItem: Decodable {
        enum Kind: String, UnknownCaseDecodable { case event, tournament, unknown }
        let kind: Kind
        let event: Event?
        let tournament: Tournament?

        var item: Item? {
            switch kind {
            case .event: event.map(Item.event)
            case .tournament: tournament.map(Item.tournament)
            case .unknown: nil
            }
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decode(String.self, forKey: .today)
        upcoming = (try container.decodeIfPresent(Lossy<RawItem>.self, forKey: .upcoming)?.items ?? []).compactMap(\.item)
        past = try container.decodeIfPresent(Lossy<PastGame>.self, forKey: .past)?.items ?? []
        webPaths = (try? container.decodeIfPresent(WebPaths.self, forKey: .webPaths))
            ?? WebPaths(addGame: nil, addPractice: nil, addTournament: nil, jobsByFamily: nil)
    }
}

/// GET /teams/:teamId/events/:type/:id, and what every change there answers with
nonisolated struct StaffEvent: Decodable, Sendable, Equatable {
    struct Event: Decodable, Sendable, Equatable {
        let key: String
        let type: EventType
        let id: String
        let date: String
        let time: String?
        let endTime: String?
        let title: String
        let location: String?
        let homeAway: TeamHome.HomeAway?
        let arriveBy: String?
        let cancelled: Bool
        let notes: String?
        let tournament: ScheduleEvent.TournamentRef?
    }

    struct Player: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let jerseyNumber: Int?
        /// Nil: no reply yet
        let status: RSVPStatus?
        let answeredBy: String?
        let onApp: Bool
    }

    struct Job: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let title: String
        let details: String?
        let timing: EventJob.Timing?
        let mode: EventJob.Mode
        let spots: Int
        let openSpots: Int
        let holders: [Holder]

        struct Holder: Decodable, Sendable, Equatable, Identifiable {
            let signupId: String
            let kind: String
            let label: String
            var id: String { signupId }
        }
    }

    /// Someone a job can go to: a family on the team that day, or staff
    struct Assignee: Decodable, Sendable, Equatable, Identifiable {
        enum Kind: String, UnknownCaseDecodable { case family, staff, unknown }
        let key: String
        let kind: Kind
        let label: String
        var id: String { key }
    }

    let today: String
    let event: Event
    /// Answering for a family and Remind: false once it's past or cancelled
    let canAnswer: Bool
    let canRemindJobs: Bool
    let rsvps: RSVPCounts
    let players: [Player]
    let jobs: [Job]
    let assignable: [Assignee]
    let webPath: String
    /// What a reminder did ("Reminded 2 people."), on the answer to one
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case today, event, canAnswer, canRemindJobs, rsvps, players, jobs, assignable, webPath, message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decode(String.self, forKey: .today)
        event = try container.decode(Event.self, forKey: .event)
        canAnswer = try container.decodeIfPresent(Bool.self, forKey: .canAnswer) ?? false
        canRemindJobs = try container.decodeIfPresent(Bool.self, forKey: .canRemindJobs) ?? false
        rsvps = try container.decodeIfPresent(RSVPCounts.self, forKey: .rsvps) ?? RSVPCounts(yes: 0, no: 0, maybe: 0, none: 0)
        players = try container.decodeIfPresent(Lossy<Player>.self, forKey: .players)?.items ?? []
        jobs = try container.decodeIfPresent(Lossy<Job>.self, forKey: .jobs)?.items ?? []
        assignable = try container.decodeIfPresent(Lossy<Assignee>.self, forKey: .assignable)?.items ?? []
        webPath = try container.decode(String.self, forKey: .webPath)
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

/// A job as staff write it: the web's job form
nonisolated struct JobFields: Encodable, Sendable, Equatable {
    var title: String
    var details: String?
    var timing: String?
    var mode: String
    var spots: Int
}

/// GET /teams/:teamId/events/:type/:id/remind
nonisolated struct EventReminder: Decodable, Sendable, Equatable {
    struct Family: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let label: String
        let waitingNames: [String]
        let onApp: Bool
        var id: String { key }
    }

    let open: Bool
    let families: [Family]
    let unreachable: [String]
    let subject: String
    let body: String
    let emailConfigured: Bool
    let testMode: Bool

    private enum CodingKeys: String, CodingKey { case open, families, unreachable, subject, body, emailConfigured, testMode }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        open = try container.decodeIfPresent(Bool.self, forKey: .open) ?? false
        families = try container.decodeIfPresent(Lossy<Family>.self, forKey: .families)?.items ?? []
        unreachable = try container.decodeIfPresent([String].self, forKey: .unreachable) ?? []
        subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        emailConfigured = try container.decodeIfPresent(Bool.self, forKey: .emailConfigured) ?? false
        testMode = try container.decodeIfPresent(Bool.self, forKey: .testMode) ?? false
    }
}

/// POST /teams/:teamId/events/:type/:id/remind
nonisolated struct RemindBody: Encodable, Sendable {
    let subject: String
    let body: String
    let push: Bool
    let email: Bool
    let families: [String]
}

nonisolated struct Reminded: Decodable, Sendable, Equatable {
    let messaged: Int
    let failed: Int
    let message: String
}
