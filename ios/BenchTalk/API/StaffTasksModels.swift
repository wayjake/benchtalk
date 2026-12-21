import Foundation

// The staff Tasks screens (tasks.staff, docs/api/v1/README.md → Tasks):
// GET /teams/:teamId/tasks, one task's page, New and Edit, confirming,
// Message and Remind. The server sends the words; a family's own list is
// TodoModels.swift.

/// Where one player stands on one task
nonisolated enum MarkState: String, UnknownCaseDecodable {
    /// Nothing yet
    case open
    /// The family checked it; a coach has to confirm
    case waiting
    case done
    /// A state this version doesn't know: shown like open
    case unknown
}

/// "Due Dec 5", red once it's passed
nonisolated struct DueLabel: Decodable, Sendable, Equatable {
    let text: String
    let overdue: Bool
}

nonisolated struct TeamTasks: Decodable, Sendable, Equatable {
    let today: String
    let adult: Bool
    /// Marks waiting on a coach across the team
    let toConfirm: Int
    let tasks: [StaffTask]
    let families: [TaskFamily]
    /// The roster, for picking who a new task is for
    let players: [FamilyPlayer]
    let words: Words

    struct Words: Decodable, Sendable, Equatable {
        /// "family" / "player"
        let family: String
        let families: String
        /// "Family" / "Player", to start a sentence
        let capitalFamily: String
        let capitalFamilies: String

        private enum CodingKeys: String, CodingKey {
            case family, families
            case capitalFamily = "Family"
            case capitalFamilies = "Families"
        }
    }

    private enum CodingKeys: String, CodingKey { case today, adult, toConfirm, tasks, families, players, words }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decodeIfPresent(String.self, forKey: .today) ?? ""
        adult = try container.decodeIfPresent(Bool.self, forKey: .adult) ?? false
        toConfirm = try container.decodeIfPresent(Int.self, forKey: .toConfirm) ?? 0
        tasks = try container.decodeIfPresent(Lossy<StaffTask>.self, forKey: .tasks)?.items ?? []
        families = try container.decodeIfPresent(Lossy<TaskFamily>.self, forKey: .families)?.items ?? []
        players = try container.decodeIfPresent(Lossy<FamilyPlayer>.self, forKey: .players)?.items ?? []
        words = try container.decode(Words.self, forKey: .words)
    }
}

/// A task with how far along everyone is
nonisolated struct StaffTask: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let title: String
    let details: String?
    let link: URL?
    let dueDate: String?
    let due: DueLabel?
    /// Siblings share it: one check covers them all (never on an adult team)
    let perFamily: Bool
    /// Counts as done only once a coach confirms it
    let coachConfirms: Bool
    /// Everyone on the roster, players added later too
    let assignAll: Bool
    let assigned: Int
    let done: Int
    let waiting: Int
    let open: Int

    private enum CodingKeys: String, CodingKey {
        case id, title, details, link, dueDate, due, perFamily, coachConfirms, assignAll, assigned, done, waiting, open
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        details = try container.decodeIfPresent(String.self, forKey: .details).flatMap { $0.isEmpty ? nil : $0 }
        link = StaffTask.webLink(try? container.decodeIfPresent(String.self, forKey: .link))
        dueDate = try? container.decodeIfPresent(String.self, forKey: .dueDate)
        due = try? container.decodeIfPresent(DueLabel.self, forKey: .due)
        perFamily = try container.decodeIfPresent(Bool.self, forKey: .perFamily) ?? false
        coachConfirms = try container.decodeIfPresent(Bool.self, forKey: .coachConfirms) ?? false
        assignAll = try container.decodeIfPresent(Bool.self, forKey: .assignAll) ?? false
        assigned = try container.decodeIfPresent(Int.self, forKey: .assigned) ?? 0
        done = try container.decodeIfPresent(Int.self, forKey: .done) ?? 0
        waiting = try container.decodeIfPresent(Int.self, forKey: .waiting) ?? 0
        open = try container.decodeIfPresent(Int.self, forKey: .open) ?? 0
    }

    /// Only http(s): anything else is left off rather than dropping the task
    static func webLink(_ text: String??) -> URL? {
        guard let text = text ?? nil, let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    var progress: Double { assigned > 0 ? Double(done) / Double(assigned) : 0 }
}

/// Players who share parents, with a mark per task each is on
nonisolated struct TaskFamily: Decodable, Sendable, Equatable, Identifiable {
    let key: String
    /// The parents' names, "Maria Lopez · Jose Lopez"
    let label: String
    let open: Int
    let waiting: Int
    let players: [TaskPlayer]
    /// A Message button per parent with something still open
    let message: [MessageButton]

    var id: String { key }

    struct MessageButton: Decodable, Sendable, Equatable, Identifiable {
        let email: String
        let name: String
        let onApp: Bool
        let open: Int
        /// "Message", or "Message Maria" when there are two
        let button: String
        var id: String { email }
    }
}

nonisolated struct TaskPlayer: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let jerseyNumber: Int?
    /// One per task they're on, in the board's task order
    let marks: [TaskMark]
}

nonisolated struct TaskMark: Decodable, Sendable, Equatable {
    let taskId: String
    let state: MarkState
    let confirmed: Bool
    let via: String?
    /// "Family says done, needs a coach to confirm"
    let label: String
}

// MARK: One task

nonisolated struct TaskDetail: Decodable, Sendable, Equatable {
    let today: String
    let adult: Bool
    let task: StaffTask.Info
    let summary: Summary
    /// "Everyone on the roster, including players added later."
    let scope: String
    let perFamilyNote: String?
    let filters: [Filter]
    let startFilter: String
    let rows: [TaskRow]
    /// Current players not on it, to add
    let unassigned: [FamilyPlayer]

    struct Summary: Decodable, Sendable, Equatable {
        let assigned: Int
        let done: Int
        let waiting: Int
        let open: Int

        var progress: Double { assigned > 0 ? Double(done) / Double(assigned) : 0 }
    }

    struct Filter: Decodable, Sendable, Equatable, Identifiable {
        /// confirm, open, done, all
        let value: String
        let label: String
        let count: Int
        var id: String { value }
    }

    private enum CodingKeys: String, CodingKey { case today, adult, task, summary, scope, perFamilyNote, filters, startFilter, rows, unassigned }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decodeIfPresent(String.self, forKey: .today) ?? ""
        adult = try container.decodeIfPresent(Bool.self, forKey: .adult) ?? false
        task = try container.decode(StaffTask.Info.self, forKey: .task)
        summary = try container.decode(Summary.self, forKey: .summary)
        scope = try container.decodeIfPresent(String.self, forKey: .scope) ?? ""
        perFamilyNote = try container.decodeIfPresent(String.self, forKey: .perFamilyNote)
        filters = try container.decodeIfPresent(Lossy<Filter>.self, forKey: .filters)?.items ?? []
        startFilter = try container.decodeIfPresent(String.self, forKey: .startFilter) ?? "all"
        rows = try container.decodeIfPresent(Lossy<TaskRow>.self, forKey: .rows)?.items ?? []
        unassigned = try container.decodeIfPresent(Lossy<FamilyPlayer>.self, forKey: .unassigned)?.items ?? []
    }

    /// The rows a filter chip shows
    func rows(for filter: String) -> [TaskRow] {
        switch filter {
        case "confirm": rows.filter { $0.state == .waiting }
        case "open": rows.filter { $0.state == .open || $0.state == .unknown }
        case "done": rows.filter { $0.state == .done }
        default: rows
        }
    }
}

nonisolated extension StaffTask {
    /// A task without its counts: one task's page has them in `summary`
    struct Info: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let title: String
        let details: String?
        let link: URL?
        let dueDate: String?
        let due: DueLabel?
        let perFamily: Bool
        let coachConfirms: Bool
        let assignAll: Bool

        private enum CodingKeys: String, CodingKey { case id, title, details, link, dueDate, due, perFamily, coachConfirms, assignAll }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            title = try container.decode(String.self, forKey: .title)
            details = try container.decodeIfPresent(String.self, forKey: .details).flatMap { $0.isEmpty ? nil : $0 }
            link = StaffTask.webLink(try? container.decodeIfPresent(String.self, forKey: .link))
            dueDate = try? container.decodeIfPresent(String.self, forKey: .dueDate)
            due = try? container.decodeIfPresent(DueLabel.self, forKey: .due)
            perFamily = try container.decodeIfPresent(Bool.self, forKey: .perFamily) ?? false
            coachConfirms = try container.decodeIfPresent(Bool.self, forKey: .coachConfirms) ?? false
            assignAll = try container.decodeIfPresent(Bool.self, forKey: .assignAll) ?? false
        }
    }
}

/// One player on one task
nonisolated struct TaskRow: Decodable, Sendable, Equatable, Identifiable {
    let playerId: String
    let name: String
    let jerseyNumber: Int?
    /// Their parents ("Maria Lopez"); nil on an adult team
    let family: String?
    let state: MarkState
    let confirmed: Bool
    let via: String?
    /// The status in words, for when nobody has checked it
    let status: String
    let familyDone: Stamp?
    let coachDone: Stamp?
    /// Staff only: never reaches a family
    let note: String?

    var id: String { playerId }

    /// "Done by Maria Lopez" and when
    struct Stamp: Decodable, Sendable, Equatable {
        let text: String
        let at: Date?
    }
}

// MARK: Changes

/// New task, or Edit (where `everyone` and `playerIds` are left out). Every
/// field goes, so an emptied one is cleared.
nonisolated struct TaskBody: Encodable, Sendable, Equatable {
    var title: String
    var details: String?
    var link: String?
    var dueDate: String?
    var perFamily: Bool
    var coachConfirms: Bool
    var everyone: Bool?
    var playerIds: [String]?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        // Sent as null, not left out, so the server clears them
        try container.encode(details, forKey: .details)
        try container.encode(link, forKey: .link)
        try container.encode(dueDate, forKey: .dueDate)
        try container.encode(perFamily, forKey: .perFamily)
        try container.encode(coachConfirms, forKey: .coachConfirms)
        try container.encodeIfPresent(everyone, forKey: .everyone)
        try container.encodeIfPresent(playerIds, forKey: .playerIds)
    }

    private enum CodingKeys: String, CodingKey { case title, details, link, dueDate, perFamily, coachConfirms, everyone, playerIds }
}

nonisolated enum PlayersChange: String, Encodable, Sendable {
    case confirm, unconfirm, assign, unassign, note
}

nonisolated struct TaskPlayersBody: Encodable, Sendable {
    let change: PlayersChange
    let playerIds: [String]
    var note: String?
}

nonisolated struct TaskMessageBody: Encodable, Sendable {
    let email: String
}

/// Your thread with that family, and their open tasks written out for the box
nonisolated struct TaskMessage: Decodable, Sendable, Equatable {
    let conversationId: String
    let draft: String?
}

// MARK: Remind

nonisolated struct RemindForm: Decodable, Sendable, Equatable {
    let families: [Family]
    let defaults: Defaults
    /// The address emails come from
    let from: String
    let emailConfigured: Bool
    /// Outside production, every family's email goes here instead
    let redirectedTo: String?
    let hint: String
    let words: Words

    struct Family: Decodable, Sendable, Equatable, Identifiable {
        let email: String
        /// "Lopez (Ava, Ruby)"
        let label: String
        let onApp: Bool
        let open: Int
        /// "4 open: Sign the code of conduct, … and 1 more"
        let summary: String
        var id: String { email }
    }

    struct Defaults: Decodable, Sendable, Equatable {
        let subject: String
        let body: String
    }

    struct Words: Decodable, Sendable, Equatable {
        let family: String
        let families: String
    }

    private enum CodingKeys: String, CodingKey { case families, defaults, from, emailConfigured, redirectedTo, hint, words }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        families = try container.decodeIfPresent(Lossy<Family>.self, forKey: .families)?.items ?? []
        defaults = try container.decode(Defaults.self, forKey: .defaults)
        from = try container.decodeIfPresent(String.self, forKey: .from) ?? ""
        emailConfigured = try container.decodeIfPresent(Bool.self, forKey: .emailConfigured) ?? false
        redirectedTo = try container.decodeIfPresent(String.self, forKey: .redirectedTo)
        hint = try container.decodeIfPresent(String.self, forKey: .hint) ?? ""
        words = try container.decode(Words.self, forKey: .words)
    }
}

nonisolated struct TaskRemindBody: Encodable, Sendable {
    let subject: String
    let body: String
    let push: Bool
    let email: Bool
    let families: [String]
    let test: Bool
}

/// After a send: the line to show. A test answers `tested` instead.
nonisolated struct TasksReminded: Decodable, Sendable, Equatable {
    let message: String?
    let tested: Bool?
}
