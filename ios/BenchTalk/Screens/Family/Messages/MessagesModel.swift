import Foundation
import Observation

/// The family Messages tab's list. Calls go through `AppModel.call`, so a 401
/// or 426 signs out or shows the update screen like everywhere else.
@Observable
final class MessagesModel {
    private(set) var list: ConversationList?
    private(set) var loadError: String?
    private(set) var loading = false
    /// The last action that didn't work, shown until dismissed.
    var actionError: String?
    /// A staff member's thread being opened for the first time.
    private(set) var opening: String?

    private let app: AppModel

    init(app: AppModel) { self.app = app }

    /// On first show, pull to refresh, coming back to the foreground, and
    /// coming back from a thread. A failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            list = try await app.call { () async throws(APIFailure) in try await app.api.familyConversations() }
            loadError = nil
        } catch {
            if list == nil { loadError = error.message }
        }
    }

    /// Unread across every conversation: the tab's badge.
    var unread: Int { list?.conversations.reduce(0) { $0 + $1.unread } ?? 0 }

    /// The team chat and channels, then direct messages and groups.
    var sections: [(title: String, rows: [ConversationRow])] {
        let rows = list?.conversations ?? []
        let channels = rows.filter(\.isChannel)
        let direct = rows.filter { !$0.isChannel }
        return [("Channels", channels), ("Direct messages", direct)].filter { !$0.rows.isEmpty }
    }

    /// The conversation a row opens: its own id, or a private thread made now
    /// for a staff member the family hasn't written to yet.
    func conversationId(for row: ConversationRow) async -> String? {
        if let id = row.id { return id }
        guard let start = row.start else { return nil }
        opening = row.rowId
        defer { opening = nil }
        do {
            let opened = try await app.call { () async throws(APIFailure) in
                try await app.api.openConversation(teamId: start.teamId, staffId: start.staffId)
            }
            return opened.id
        } catch {
            actionError = error.message
            return nil
        }
    }

    /// Opening a thread reads it: clear its count here without waiting for a reload.
    func markSeen(_ conversationId: String) {
        guard let list else { return }
        self.list = ConversationList(conversations: list.conversations.map { row in
            guard row.id == conversationId, row.unread > 0 else { return row }
            return ConversationRow(
                id: row.id, kind: row.kind, teamId: row.teamId, teamName: row.teamName, title: row.title, subtitle: row.subtitle,
                staffRole: row.staffRole, audience: row.audience, lastMessageAt: row.lastMessageAt,
                lastMessagePreview: row.lastMessagePreview, unread: 0, start: row.start
            )
        })
    }
}
