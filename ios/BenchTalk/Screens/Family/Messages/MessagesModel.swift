import Foundation
import Observation

/// The Messages tab's list: the family's, or a staff member's on one team.
/// Calls go through `AppModel.call`, so a 401 or 426 signs out or shows the
/// update screen like everywhere else.
@Observable
final class MessagesModel {
    enum Source: Equatable {
        case family
        /// A staff member's list on this team (GET /teams/:teamId/conversations)
        case team(String)
    }

    let source: Source
    private(set) var list: ConversationList?
    /// Staff: emails that came in for no clear family (EmailsToSortView)
    private(set) var emailsToSort = 0
    /// Staff: reports no staff member has handled yet (ReportsView)
    private(set) var openReports = 0
    private(set) var webPaths: StaffConversationList.WebPaths?
    /// Staff: archived channels, listed apart
    private(set) var archivedChannels: [StaffConversationList.ArchivedChannel] = []
    private(set) var loadError: String?
    private(set) var loading = false
    /// The last action that didn't work, shown until dismissed.
    var actionError: String?
    /// A staff member's thread being opened for the first time.
    private(set) var opening: String?

    private let app: AppModel

    init(app: AppModel, source: Source = .family) {
        self.app = app
        self.source = source
    }

    /// On first show, pull to refresh, coming back to the foreground, and
    /// coming back from a thread. A failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            switch source {
            case .family:
                list = try await app.call { () async throws(APIFailure) in try await app.api.familyConversations() }
            case .team(let teamId):
                let staffList = try await app.call { () async throws(APIFailure) in try await app.api.teamConversations(teamId) }
                list = ConversationList(conversations: staffList.conversations)
                emailsToSort = staffList.emailsToSort
                openReports = staffList.openReports
                webPaths = staffList.webPaths
                archivedChannels = staffList.archivedChannels
            }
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
            var seen = row
            seen.unread = 0
            return seen
        })
    }
}
