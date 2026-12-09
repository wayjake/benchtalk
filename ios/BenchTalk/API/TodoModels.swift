import Foundation

// The family's To do (GET /api/v1/family/tasks, docs/api/v1/README.md → To do).

nonisolated struct FamilyTodoList: Decodable, Sendable, Equatable {
    /// The server's date ("2026-12-09"), so overdue agrees with the web
    let today: String
    /// Only adult teams: say "you", not "your family"
    let justMe: Bool
    let multipleTeams: Bool
    let tasks: [TodoItem]

    private enum CodingKeys: String, CodingKey { case today, justMe, multipleTeams, tasks }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decodeIfPresent(String.self, forKey: .today) ?? ""
        justMe = try container.decodeIfPresent(Bool.self, forKey: .justMe) ?? false
        multipleTeams = try container.decodeIfPresent(Bool.self, forKey: .multipleTeams) ?? false
        tasks = try container.decodeIfPresent(Lossy<TodoItem>.self, forKey: .tasks)?.items ?? []
    }
}

nonisolated enum TodoState: String, Sendable, Equatable {
    /// Nothing yet
    case open
    /// The family checked it; a coach has to confirm
    case waiting
    case done
}

/// One row: a task for some of the family's kids. A task shows once per kid
/// unless it's once per family, so rows are keyed on `id`, never `taskId`.
nonisolated struct TodoItem: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let taskId: String
    let teamId: String
    let teamName: String
    let title: String
    let details: String?
    /// Only http(s); anything else is left off rather than dropping the task
    let link: URL?
    let dueDate: String?
    let coachConfirms: Bool
    let state: TodoState
    /// A coach checked it: the family can't take that back
    let confirmed: Bool
    let playerIds: [String]
    /// First names; empty when it's for all of the family's kids on the team
    let kidNames: [String]

    private enum CodingKeys: String, CodingKey {
        case id, taskId, teamId, teamName, title, details, link, dueDate, coachConfirms, state, confirmed, playerIds, kidNames
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        taskId = try container.decode(String.self, forKey: .taskId)
        playerIds = try container.decode([String].self, forKey: .playerIds)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? "\(taskId):\(playerIds.sorted().joined(separator: ","))"
        teamId = try container.decodeIfPresent(String.self, forKey: .teamId) ?? ""
        teamName = try container.decodeIfPresent(String.self, forKey: .teamName) ?? ""
        title = try container.decode(String.self, forKey: .title)
        details = try container.decodeIfPresent(String.self, forKey: .details).flatMap { $0.isEmpty ? nil : $0 }
        link = (try? container.decodeIfPresent(String.self, forKey: .link))
            .flatMap { $0.flatMap(URL.init(string:)) }
            .flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
        dueDate = try? container.decodeIfPresent(String.self, forKey: .dueDate)
        coachConfirms = try container.decodeIfPresent(Bool.self, forKey: .coachConfirms) ?? false
        // A state this version doesn't know reads as open, so it can still be checked off
        state = (try? container.decodeIfPresent(String.self, forKey: .state)).flatMap { $0.flatMap(TodoState.init(rawValue:)) } ?? .open
        confirmed = try container.decodeIfPresent(Bool.self, forKey: .confirmed) ?? false
        kidNames = try container.decodeIfPresent([String].self, forKey: .kidNames) ?? []
    }

    /// The link as the web shows it: its host without "www."
    var linkLabel: String? {
        guard let host = link?.host() else { return link?.absoluteString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

nonisolated struct TaskDoneBody: Encodable, Sendable {
    let taskId: String
    let playerIds: [String]
    let done: Bool
}
