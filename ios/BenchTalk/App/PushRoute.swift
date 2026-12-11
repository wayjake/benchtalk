import Foundation

/// Where tapping a notification leads. Every push carries the same `url` the
/// web push opens (a path like "/family/messages/<id>"); the family pages the
/// app has become screens, and anything else (the coach side, for now) opens
/// on the web.
nonisolated enum PushRoute: Equatable, Sendable {
    case schedule
    /// The Messages tab, opened on a conversation (and a reply thread in it) when named.
    case messages(conversationId: String?, replyTo: String?)
    /// The Feed tab, opened on a post when named.
    case feed(postId: String?)
    case todo
    case finances
    /// A page the app doesn't have: open it in the browser.
    case web(path: String)

    /// The family tab this route opens, or nil for the web.
    var tab: FamilyTab? {
        switch self {
        case .schedule: .schedule
        case .messages: .messages
        case .feed: .feed
        case .todo: .todo
        case .finances: .finances
        case .web: nil
        }
    }

    /// Reads a push's `url`. Only same-site paths are trusted; a full URL
    /// (or nothing) opens the schedule rather than leaving the app.
    init(url: String?) {
        guard let url, url.hasPrefix("/"), !url.hasPrefix("//"),
              let parts = URLComponents(string: url) else {
            self = .schedule
            return
        }
        let segments = parts.path.split(separator: "/").map(String.init)
        let thread = parts.queryItems?.first { $0.name == "thread" }?.value.flatMap { $0.isEmpty ? nil : $0 }
        guard segments.first == "family" else {
            self = .web(path: url)
            return
        }
        let rest = Array(segments.dropFirst())
        let page = rest.first ?? ""
        let id = rest.count == 2 && Self.isId(rest[1]) ? rest[1] : nil
        switch (page, rest.count) {
        case ("", 0): self = .schedule
        case ("messages", 1): self = .messages(conversationId: nil, replyTo: nil)
        case ("messages", 2) where id != nil: self = .messages(conversationId: id, replyTo: thread)
        case ("feed", 1): self = .feed(postId: nil)
        case ("feed", 2) where id != nil: self = .feed(postId: id)
        case ("todo", 1): self = .todo
        case ("finances", 1): self = .finances
        default: self = .web(path: url)
        }
    }

    /// Ids are UUIDs (docs/api/v1/README.md); "new" and other words aren't.
    private static func isId(_ text: String) -> Bool { UUID(uuidString: text) != nil }
}

/// The family side's tabs, in order (Decision 6).
nonisolated enum FamilyTab: Hashable, Sendable {
    case schedule, messages, feed, todo, finances
}
