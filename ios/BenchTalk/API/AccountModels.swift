import Foundation

// The person's own settings (GET /api/v1/account, docs/api/v1/README.md → Settings).

nonisolated struct Account: Decodable, Sendable, Equatable {
    let name: String?
    let email: String
    let notifications: [NotificationSetting]
    let calendar: CalendarLinks?

    private enum CodingKeys: String, CodingKey { case name, email, notifications, calendar }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        email = try container.decodeIfPresent(String.self, forKey: .email) ?? ""
        notifications = try container.decodeIfPresent(Lossy<NotificationSetting>.self, forKey: .notifications)?.items ?? []
        calendar = try? container.decodeIfPresent(CalendarLinks.self, forKey: .calendar)
    }
}

/// One kind of notification and this person's choices. Account-wide: they
/// decide what every phone and browser gets, whatever this device's state.
nonisolated struct NotificationSetting: Decodable, Sendable, Equatable, Identifiable {
    let kind: String
    let label: String
    let detail: String?
    /// Can't be turned off (team announcements)
    let locked: Bool
    let push: Bool
    /// Nil when this kind never comes by email
    let email: Bool?

    var id: String { kind }

    private enum CodingKeys: String, CodingKey { case kind, label, detail, locked, push, email }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(String.self, forKey: .kind)
        label = try container.decode(String.self, forKey: .label)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        locked = try container.decodeIfPresent(Bool.self, forKey: .locked) ?? false
        push = try container.decodeIfPresent(Bool.self, forKey: .push) ?? true
        email = try container.decodeIfPresent(Bool.self, forKey: .email)
    }
}

/// Their private calendar feed: `apple` opens Calendar's Subscribe sheet,
/// `google` Google Calendar's add-by-URL page, `https` is the link to copy.
nonisolated struct CalendarLinks: Decodable, Sendable, Equatable {
    let https: URL
    let apple: URL?
    let google: URL?
}

nonisolated enum NotificationChannel: String, Sendable {
    case push, email
}

/// What Apple said to "Send a test notification" (POST /push/test).
nonisolated struct PushTestResult: Decodable, Sendable, Equatable {
    struct Failure: Decodable, Sendable, Equatable {
        let status: Int?
        let reason: String?
    }

    let sent: Int
    let failed: [Failure]

    private enum CodingKeys: String, CodingKey { case sent, failed }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sent = try container.decodeIfPresent(Int.self, forKey: .sent) ?? 0
        failed = try container.decodeIfPresent([Failure].self, forKey: .failed) ?? []
    }
}
