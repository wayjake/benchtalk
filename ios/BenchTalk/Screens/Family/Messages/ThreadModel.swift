import Foundation
import Observation

/// One conversation, or one thread of replies in it. Keeps what's loaded,
/// pages back, and sends through an outbox: a message shows straight away,
/// and one that didn't go out stays with Retry, keeping its `clientId` so a
/// retry posts once (docs/api/v1/README.md).
///
/// There's no realtime yet (Decision 9 in docs/native-app.md): the view
/// reloads on pull, on coming back to the foreground, and every few seconds
/// while it's on screen.
@Observable
final class ThreadModel {
    enum Scope: Equatable {
        case conversation
        /// The replies under one message.
        case replies(rootId: String)
    }

    let conversationId: String
    let scope: Scope

    private(set) var header: ConversationHeader?
    /// Oldest first. In a replies scope, the root and then its replies.
    private(set) var messages: [Message] = []
    private(set) var hasOlder = false
    /// Who has read how far, for the ticks and "Seen by"; none on a replies screen
    private(set) var receipts: ReadReceipts?
    private(set) var loadError: String?
    /// The conversation stopped answering after it had loaded: you left it, or
    /// were taken out of a group, on another device. The thread closes.
    private(set) var gone = false
    private(set) var loading = false
    private(set) var loadingOlder = false
    /// Messages on their way, or that didn't go out.
    private(set) var outbox: [Outgoing] = []
    /// Messages with a reaction, Got it or delete on its way.
    private(set) var busy: Set<String> = []
    /// The last action that didn't work, shown until dismissed.
    var actionError: String?

    struct Outgoing: Identifiable, Equatable {
        let clientId: String
        let body: String
        /// Staff: also email it to the family, kept for a retry
        var email = false
        var failed: String?
        var id: String { clientId }
    }

    private let app: AppModel
    private var lastMarked: String?
    /// Marked unread on the way out: nothing marks it read again
    private var leftUnread = false

    init(app: AppModel, conversationId: String, scope: Scope = .conversation) {
        self.app = app
        self.conversationId = conversationId
        self.scope = scope
    }

    var rootId: String? {
        if case .replies(let rootId) = scope { rootId } else { nil }
    }

    /// Whether the box shows: replies need `canReply`, new messages `canPost`.
    var canSend: Bool {
        guard let header else { return false }
        return rootId == nil ? header.canPost : header.canReply
    }

    /// What shows instead of the box when it doesn't.
    var cantSendNote: String? {
        guard let header, !canSend else { return nil }
        return header.readOnly ?? header.postNote
    }

    // MARK: Loading

    /// The newest page (or the whole thread of replies). Older pages already
    /// loaded stay. A failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            switch scope {
            case .conversation:
                let page = try await app.call { () async throws(APIFailure) in try await app.api.messages(in: conversationId) }
                update(header: page.conversation, messages: MessageMerge.newest(page.messages, over: messages))
                if messages.count == page.messages.count, hasOlder != page.hasOlder { hasOlder = page.hasOlder }
                if receipts != page.receipts { receipts = page.receipts }
            case .replies(let rootId):
                let thread = try await app.call { () async throws(APIFailure) in try await app.api.replies(in: conversationId, to: rootId) }
                update(header: thread.conversation, messages: [thread.root] + thread.replies)
            }
            if loadError != nil { loadError = nil }
            if outbox.contains(where: { out in messages.contains { $0.clientId == out.clientId } }) {
                outbox.removeAll { out in messages.contains { $0.clientId == out.clientId } }
            }
        } catch {
            if header == nil { loadError = error.message }
            else if error.code == .notFound { gone = true }
        }
    }

    /// Sets only what changed. An @Observable property redraws the thread on
    /// every set, equal or not, and the poll reloads every few seconds: a
    /// redraw of every row each time is a hitch mid-scroll.
    private func update(header: ConversationHeader, messages: [Message]) {
        if self.header != header { self.header = header }
        if self.messages != messages { self.messages = messages }
    }

    /// The page before the oldest message loaded.
    func loadOlder() async {
        guard scope == .conversation, hasOlder, !loadingOlder, let oldest = messages.first else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        do {
            let page = try await app.call { () async throws(APIFailure) in
                try await app.api.messages(in: conversationId, before: oldest.id)
            }
            messages = MessageMerge.older(page.messages, before: messages)
            hasOlder = page.hasOlder
        } catch {
            actionError = error.message
        }
    }

    /// Everything here counts as read. Called while the thread is on screen,
    /// and only when there's something newer than last time.
    func markRead() async {
        guard !leftUnread, let newest = messages.last?.id, newest != lastMarked else { return }
        lastMarked = newest
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.markRead(conversationId) }
            // The page came before this read: load it again so "Seen by" counts
            // you at once, as the web (which marks read before loading) does
            if scope == .conversation, receipts?.participants ?? 0 > 1 { await load() }
        } catch {}
    }

    // MARK: Sending

    /// Shows it at once, then sends it. Words BenchTalk doesn't allow, or a
    /// thread nobody reads any more, come back as the server's message.
    func send(_ text: String, email: Bool = false) async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        // Only a top-level message goes by email (the server ignores it on replies too)
        let outgoing = Outgoing(clientId: UUID().uuidString.lowercased(), body: body, email: email && rootId == nil)
        outbox.append(outgoing)
        await deliver(outgoing)
    }

    func retry(_ outgoing: Outgoing) async {
        guard let index = outbox.firstIndex(of: outgoing) else { return }
        outbox[index].failed = nil
        await deliver(outbox[index])
    }

    func discard(_ outgoing: Outgoing) {
        outbox.removeAll { $0.clientId == outgoing.clientId }
    }

    private func deliver(_ outgoing: Outgoing) async {
        do {
            let sent = try await app.call { () async throws(APIFailure) in
                try await app.api.sendMessage(in: conversationId, body: outgoing.body, clientId: outgoing.clientId, replyTo: rootId, email: outgoing.email)
            }
            outbox.removeAll { $0.clientId == outgoing.clientId }
            if let message = sent.message {
                messages = MessageMerge.newest([message], over: messages, keepingAll: true)
                lastMarked = message.id // Sending marks it read for the sender
            }
            app.askForPushIfNew()
        } catch {
            if let index = outbox.firstIndex(where: { $0.clientId == outgoing.clientId }) {
                outbox[index].failed = error.message
            }
        }
    }

    // MARK: Actions on a message

    func toggle(_ emoji: String, on message: Message) async {
        await update(message) { () async throws(APIFailure) in
            try await app.api.react(in: conversationId, to: message.id, emoji: emoji)
        }
    }

    func gotIt(_ message: Message) async {
        await update(message) { () async throws(APIFailure) in
            try await app.api.acknowledge(in: conversationId, messageId: message.id)
        }
    }

    func delete(_ message: Message) async {
        await update(message) { () async throws(APIFailure) in
            try await app.api.deleteMessage(in: conversationId, messageId: message.id)
        }
    }

    /// Emails your message again after its email didn't go out.
    func emailAgain(_ message: Message) async {
        await update(message) { () async throws(APIFailure) in
            try await app.api.emailAgain(in: conversationId, messageId: message.id)
        }
    }

    /// Mark unread, as the web thread's header: it counts as unread until it's
    /// opened again. True when it worked, and the view goes back to the list.
    func markUnread() async -> Bool {
        leftUnread = true
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.markUnread(conversationId) }
            return true
        } catch {
            leftUnread = false
            actionError = error.message
            return false
        }
    }

    /// Reports it. The view then offers to block the sender.
    func report(_ message: Message, reason: ReportReason) async -> Bool {
        do {
            _ = try await app.call { () async throws(APIFailure) in try await app.api.reportMessage(message.id, reason: reason) }
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    /// Blocks the sender, then reloads: their messages drop out.
    func block(_ sender: Message.Sender) async {
        guard let userId = sender.id else { return }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.setBlocked(userId, true) }
            // The server leaves them out from now on; older pages already loaded too
            messages.removeAll { $0.sender.id == userId }
            app.blocksChanged()
            await load()
        } catch {
            actionError = error.message
        }
    }

    private func update(_ message: Message, _ work: () async throws(APIFailure) -> MessageUpdated) async {
        guard !busy.contains(message.id) else { return }
        busy.insert(message.id)
        defer { busy.remove(message.id) }
        do {
            let updated = try await app.call(work)
            if let fresh = updated.message {
                messages = messages.map { $0.id == fresh.id ? fresh : $0 }
            } else {
                messages.removeAll { $0.id == message.id }
            }
        } catch {
            actionError = error.message
        }
    }
}

/// Putting pages together. Ids are UUIDv7s, so their text order is the order
/// they were sent: compare them as strings, never as numbers.
nonisolated enum MessageMerge {
    /// The newest page over what's loaded: older pages stay, everything from
    /// the page's first message on is replaced by the page. With `keepingAll`
    /// (one sent message), nothing already loaded is dropped.
    static func newest(_ page: [Message], over loaded: [Message], keepingAll: Bool = false) -> [Message] {
        guard let first = page.first else { return keepingAll ? loaded : [] }
        let kept = keepingAll
            ? loaded.filter { old in !page.contains { $0.id == old.id } }
            : loaded.filter { $0.id < first.id }
        return (kept + page).sorted { $0.id < $1.id }
    }

    /// An older page before what's loaded, without repeats.
    static func older(_ page: [Message], before loaded: [Message]) -> [Message] {
        let ids = Set(loaded.map(\.id))
        return (page.filter { !ids.contains($0.id) } + loaded).sorted { $0.id < $1.id }
    }
}
