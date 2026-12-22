import Foundation

// Responses from /api/v1, as in docs/api/v1/README.md and its fixtures.
// Every field the app can live without is optional, so a change on the server
// costs a blank, not a failed sign-in.

// MARK: GET /config

nonisolated struct AppConfig: Decodable, Sendable {
    let api: APIVersions?
    let client: ClientPolicy
    let features: Features
    let links: Links?

    struct APIVersions: Decodable, Sendable {
        let version: Int
        let supported: [Int]?
    }

    struct ClientPolicy: Decodable, Sendable {
        let platform: String?
        let version: String?
        let status: ClientStatus
        let minSupported: String?
        let latest: String?
        let storeUrl: URL?
    }

    struct Links: Decodable, Sendable {
        let privacy: URL?
        let terms: URL?
        let support: URL?
        let deleteAccount: URL?
    }
}

nonisolated enum ClientStatus: String, UnknownCaseDecodable {
    case ok
    case updateAvailable = "update_available"
    case updateRequired = "update_required"
    case unknown
}

/// Which features are on for this app, from the parity catalog
/// (app/utils/features.ts). A feature is on only when the server says `true`:
/// an id it didn't send, or a value that isn't a boolean, is off.
nonisolated struct Features: Decodable, Sendable, Equatable {
    let values: [String: Bool]

    init(_ values: [String: Bool]) { self.values = values }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        var values: [String: Bool] = [:]
        for key in container.allKeys {
            values[key.stringValue] = (try? container.decode(Bool.self, forKey: key)) ?? false
        }
        self.values = values
    }

    func isOn(_ id: FeatureID) -> Bool { values[id.rawValue] == true }

    var onCount: Int { values.values.filter { $0 }.count }
}

/// Catalog ids the app checks. Add one here when the app starts showing it.
nonisolated enum FeatureID: String, Sendable {
    case authPassword = "auth.password"
    case authEmailCode = "auth.email-code"
    case authJoinInvite = "auth.join-invite"
    case authEmailLink = "auth.email-link"
    case accountSides = "account.sides"
    case scheduleFamily = "schedule.family"
    case scheduleRSVP = "schedule.rsvp"
    case scheduleJobs = "schedule.jobs"
    case scheduleStaff = "schedule.staff"
    case messagesInbox = "messages.inbox"
    case messagesThread = "messages.thread"
    case messagesReactions = "messages.reactions"
    case messagesReportBlock = "messages.report-block"
    case announcementsGotIt = "announcements.got-it"
    case accountTerms = "account.terms"
    case accountSettings = "account.settings"
    case accountPush = "account.push"
    case accountDelete = "account.delete"
    case rosterHousehold = "roster.household"
    case messagesGroups = "messages.groups"
    case messagesStaff = "messages.staff"
    case messagesChannels = "messages.channels"
    case messagesEmailSorting = "messages.email-sorting"
    case messagesReports = "messages.reports"
    case rosterPlayers = "roster.players"
    case rosterFamilies = "roster.families"
    case tasksStaff = "tasks.staff"
    case financesOverview = "finances.overview"
    case financesRecordPayment = "finances.record-payment"
    case financesExpenses = "finances.expenses"
    case financesInvoices = "finances.invoices"
    case settingsTeam = "settings.team"
    case settingsStaff = "settings.staff"
    case announcementsCompose = "announcements.compose"
    case announcementsTracker = "announcements.tracker"
    case scheduleOverview = "schedule.overview"
    case accountTeams = "account.teams"
    case scheduleEvent = "schedule.event"
    case lineupsPlanner = "lineups.planner"
    case lineupsShareLink = "lineups.share-link"
    case calendarFeed = "schedule.calendar-feed"
    case tasksFamily = "tasks.family"
    case financesFamily = "finances.family"
    case feedView = "feed.view"
    case feedPost = "feed.post"
}

// MARK: Sign-in

nonisolated struct AuthToken: Decodable, Sendable {
    let token: String
    let expiresAt: Date?
    let user: APIUser
}

nonisolated struct APIUser: Decodable, Sendable, Equatable {
    let id: String
    let email: String
    let name: String?

    var firstName: String? {
        name?.split(separator: " ").first.map(String.init)
    }
}

nonisolated struct EmailCodeSent: Decodable, Sendable {
    let sent: Bool
    /// Only from a dev server with email not set up.
    let devCode: String?
}

// MARK: GET /me

nonisolated struct Me: Decodable, Sendable, Equatable {
    let user: APIUser
    let terms: Terms?
    let staff: [StaffTeam]
    let family: [FamilyKid]

    struct Terms: Decodable, Sendable, Equatable {
        let version: String
        let accepted: Bool
    }

    enum CodingKeys: String, CodingKey { case user, terms, staff, family }

    init(user: APIUser, terms: Terms?, staff: [StaffTeam], family: [FamilyKid]) {
        self.user = user
        self.terms = terms
        self.staff = staff
        self.family = family
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        user = try container.decode(APIUser.self, forKey: .user)
        terms = try? container.decodeIfPresent(Terms.self, forKey: .terms)
        staff = try container.decodeIfPresent(Lossy<StaffTeam>.self, forKey: .staff)?.items ?? []
        family = try container.decodeIfPresent(Lossy<FamilyKid>.self, forKey: .family)?.items ?? []
    }

    /// Nothing to open yet: not on any team's staff and no kids.
    var isEmpty: Bool { staff.isEmpty && family.isEmpty }
}

nonisolated struct StaffTeam: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    /// The short code every team URL uses.
    let code: String
    let name: String
    let kind: TeamKind?
    let format: String?
    let ageGroup: String?
    let season: String?
    let isOwner: Bool?
}

nonisolated struct FamilyKid: Decodable, Sendable, Equatable, Identifiable {
    let playerId: String
    let name: String
    let jerseyNumber: Int?
    let teamId: String
    let teamCode: String
    let teamName: String
    let teamKind: TeamKind?
    /// The guest's last day, "YYYY-MM-DD", or null for a regular player.
    let guestUntil: String?

    /// One row per kid per team.
    var id: String { "\(playerId):\(teamId)" }
}

nonisolated enum TeamKind: String, UnknownCaseDecodable {
    case youth, adult, unknown
}

/// An array that drops elements it can't decode instead of failing.
nonisolated struct Lossy<Element: Decodable>: Decodable {
    let items: [Element]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var items: [Element] = []
        while !container.isAtEnd {
            if let item = try? container.decode(Element.self) {
                items.append(item)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        self.items = items
    }

    private struct Skip: Decodable {}
}

// MARK: The stores' requirements (used from Phase 1)

nonisolated struct AccountDeletePlan: Decodable, Sendable {
    let teams: [Team]
    struct Team: Decodable, Sendable {
        let name: String
        let nextOwner: String?
        let archived: Bool
    }
}

nonisolated struct BlockedPeople: Decodable, Sendable {
    let blocked: [Person]
    struct Person: Decodable, Sendable {
        let id: String
        let name: String?
        let blockedAt: Date?
    }
}

nonisolated struct Created: Decodable, Sendable {
    let id: String
}
