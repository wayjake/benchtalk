package app.benchtalk.android.screens.family

import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.ConversationHeader
import app.benchtalk.android.api.ConversationList
import app.benchtalk.android.api.ConversationRow
import app.benchtalk.android.api.Message
import app.benchtalk.android.api.MessageUpdated
import app.benchtalk.android.api.ReadReceipts
import app.benchtalk.android.api.ReportReason
import app.benchtalk.android.api.acknowledge
import app.benchtalk.android.api.deleteMessage
import app.benchtalk.android.api.familyConversations
import app.benchtalk.android.api.markRead
import app.benchtalk.android.api.markUnread
import app.benchtalk.android.api.messages
import app.benchtalk.android.api.openConversation
import app.benchtalk.android.api.react
import app.benchtalk.android.api.replies
import app.benchtalk.android.api.report
import app.benchtalk.android.api.sendMessage
import app.benchtalk.android.api.setBlocked
import app.benchtalk.android.app.AppModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.UUID

/** The Messages tab's list. Calls go through [AppModel.call], like everywhere else. */
class MessagesModel(private val app: AppModel) {
    private val _list = MutableStateFlow<ConversationList?>(null)
    val list: StateFlow<ConversationList?> = _list.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)
    val actionError = MutableStateFlow<String?>(null)

    /** A staff member's thread being opened for the first time. */
    val opening = MutableStateFlow<String?>(null)

    /** On first show, pull to refresh, coming back, and coming back from a thread. A failure keeps what's on screen. */
    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.familyConversations() }
            if (_list.value != fresh) _list.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_list.value == null) loadError.value = failure.message
        } finally {
            loading.value = false
        }
    }

    /** Unread across every conversation: the tab's badge. */
    val unread: Int get() = _list.value?.conversations?.sumOf { it.unread } ?: 0

    /** The conversation a row opens: its own id, or a private thread made now for a staff member not written to yet. */
    suspend fun conversationId(row: ConversationRow): String? {
        row.id?.let { return it }
        val start = row.start ?: return null
        opening.value = row.rowId
        return try {
            app.call { app.api.openConversation(start.teamId, start.staffId) }.id
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
            null
        } finally {
            opening.value = null
        }
    }

    /** Opening a thread reads it: clear its count here without waiting for a reload. */
    fun markSeen(conversationId: String) {
        _list.update { list ->
            list?.copy(conversations = list.conversations.map { if (it.id == conversationId && it.unread > 0) it.copy(unread = 0) else it })
        }
    }

    /** The team chat and channels, then direct messages and groups. */
    fun sections(list: ConversationList): List<Pair<String, List<ConversationRow>>> = listOf(
        "Channels" to list.conversations.filter { it.isChannel },
        "Direct messages" to list.conversations.filter { !it.isChannel },
    ).filter { it.second.isNotEmpty() }
}

/**
 * One conversation, or one thread of replies in it. Keeps what's loaded,
 * pages back, and sends through an outbox: a message shows straight away,
 * and one that didn't go out stays with Retry, keeping its `clientId` so a
 * retry posts once (docs/api/v1/README.md). No realtime yet: the screen
 * reloads on pull, on coming back, and every few seconds while it's open.
 */
class ThreadModel(private val app: AppModel, val conversationId: String, val rootId: String? = null) {
    val header = MutableStateFlow<ConversationHeader?>(null)

    /** Oldest first. For replies, the root and then its replies. */
    val messages = MutableStateFlow<List<Message>>(emptyList())
    val hasOlder = MutableStateFlow(false)

    /** Who has read how far, for the ticks and "Seen by"; none on a replies screen */
    val receipts = MutableStateFlow<ReadReceipts?>(null)
    val loadError = MutableStateFlow<String?>(null)

    /** The conversation stopped answering after it had loaded (left on another device): the thread closes. */
    val gone = MutableStateFlow(false)
    val loading = MutableStateFlow(false)
    val loadingOlder = MutableStateFlow(false)

    /** Messages on their way, or that didn't go out. */
    val outbox = MutableStateFlow<List<Outgoing>>(emptyList())

    /** Messages with a reaction, Got it or delete on its way. */
    val busy = MutableStateFlow<Set<String>>(emptySet())
    val actionError = MutableStateFlow<String?>(null)

    data class Outgoing(val clientId: String, val body: String, val failed: String? = null)

    private var lastMarked: String? = null

    /** Marked unread on the way out: nothing marks it read again */
    private var leftUnread = false

    /** Whether the box shows: replies need `canReply`, new messages `canPost`. */
    val canSend: Boolean get() = header.value?.let { if (rootId == null) it.canPost else it.canReply } ?: false

    /** What shows instead of the box when it doesn't. */
    val cantSendNote: String? get() = header.value?.takeIf { !canSend }?.let { it.readOnly ?: it.postNote }

    // Loading

    /** The newest page (or the whole thread of replies). Older pages already loaded stay. A failure keeps what's on screen. */
    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            if (rootId == null) {
                val page = app.call { app.api.messages(conversationId) }
                set(page.conversation, MessageMerge.newest(page.messages, messages.value))
                if (messages.value.size == page.messages.size) hasOlder.value = page.hasOlder
                if (receipts.value != page.receipts) receipts.value = page.receipts
            } else {
                val thread = app.call { app.api.replies(conversationId, rootId) }
                set(thread.conversation, listOf(thread.root) + thread.replies)
            }
            loadError.value = null
            val ids = messages.value.mapNotNull { it.clientId }.toSet()
            if (outbox.value.any { it.clientId in ids }) outbox.update { out -> out.filter { it.clientId !in ids } }
        } catch (failure: ApiFailure) {
            if (header.value == null) loadError.value = failure.message
            else if (failure.code == ApiError.Code.NotFound) gone.value = true
        } finally {
            loading.value = false
        }
    }

    /** Sets only what changed: the poll reloads every few seconds, and a redraw of every row is a hitch mid-scroll. */
    private fun set(header: ConversationHeader, messages: List<Message>) {
        if (this.header.value != header) this.header.value = header
        if (this.messages.value != messages) this.messages.value = messages
    }

    /** The page before the oldest message loaded. */
    suspend fun loadOlder() {
        val oldest = messages.value.firstOrNull() ?: return
        if (rootId != null || !hasOlder.value || loadingOlder.value) return
        loadingOlder.value = true
        try {
            val page = app.call { app.api.messages(conversationId, before = oldest.id) }
            messages.value = MessageMerge.older(page.messages, messages.value)
            hasOlder.value = page.hasOlder
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        } finally {
            loadingOlder.value = false
        }
    }

    /** Everything here counts as read. Called while the thread is on screen, and only when there's something newer. */
    suspend fun markRead() {
        val newest = messages.value.lastOrNull()?.id ?: return
        if (leftUnread || newest == lastMarked) return
        lastMarked = newest
        try {
            app.call { app.api.markRead(conversationId) }
            // The page came before this read: load it again so "Seen by" counts you at once
            if (rootId == null && (receipts.value?.participants ?: 0) > 1) load()
        } catch (_: ApiFailure) {
        }
    }

    // Sending

    /** Shows it at once, then sends it. Words BenchTalk doesn't allow come back as the server's message. */
    suspend fun send(text: String) {
        val body = text.trim()
        if (body.isEmpty()) return
        val outgoing = Outgoing(UUID.randomUUID().toString(), body)
        outbox.update { it + outgoing }
        deliver(outgoing)
    }

    suspend fun retry(outgoing: Outgoing) {
        val again = outgoing.copy(failed = null)
        outbox.update { out -> out.map { if (it.clientId == outgoing.clientId) again else it } }
        deliver(again)
    }

    fun discard(outgoing: Outgoing) {
        outbox.update { out -> out.filter { it.clientId != outgoing.clientId } }
    }

    private suspend fun deliver(outgoing: Outgoing) {
        try {
            val sent = app.call { app.api.sendMessage(conversationId, outgoing.body, outgoing.clientId, rootId) }
            outbox.update { out -> out.filter { it.clientId != outgoing.clientId } }
            sent.message?.let { message ->
                messages.value = MessageMerge.newest(listOf(message), messages.value, keepingAll = true)
                lastMarked = message.id // Sending marks it read for the sender
            }
            app.askForPushIfNew()
        } catch (failure: ApiFailure) {
            outbox.update { out -> out.map { if (it.clientId == outgoing.clientId) it.copy(failed = failure.message) else it } }
        }
    }

    // Actions on a message

    suspend fun toggle(emoji: String, message: Message) = update(message) { app.api.react(conversationId, message.id, emoji) }

    suspend fun gotIt(message: Message) = update(message) { app.api.acknowledge(conversationId, message.id) }

    suspend fun delete(message: Message) = update(message) { app.api.deleteMessage(conversationId, message.id) }

    /** Mark unread: it counts as unread until it's opened again. True when it worked; the screen goes back. */
    suspend fun markUnread(): Boolean {
        leftUnread = true
        return try {
            app.call { app.api.markUnread(conversationId) }
            true
        } catch (failure: ApiFailure) {
            leftUnread = false
            actionError.value = failure.message
            false
        }
    }

    /** Reports it. The screen then offers to block the sender. */
    suspend fun report(message: Message, reason: ReportReason): Boolean = try {
        app.call { app.api.report("message", message.id, reason) }
        true
    } catch (failure: ApiFailure) {
        actionError.value = failure.message
        false
    }

    /** Blocks the sender, then reloads: their messages drop out. */
    suspend fun block(sender: Message.Sender) {
        val userId = sender.id ?: return
        try {
            app.call { app.api.setBlocked(userId, true) }
            messages.update { list -> list.filter { it.sender.id != userId } }
            app.blocksChanged()
            load()
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        }
    }

    private suspend fun update(message: Message, work: suspend () -> MessageUpdated) {
        if (message.id in busy.value) return
        busy.update { it + message.id }
        try {
            val fresh = app.call { work() }.message
            messages.update { list -> if (fresh != null) list.map { if (it.id == fresh.id) fresh else it } else list.filter { it.id != message.id } }
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        } finally {
            busy.update { it - message.id }
        }
    }
}

/** Putting pages together. Ids are UUIDv7s, so their text order is the order they were sent. */
object MessageMerge {
    /**
     * The newest page over what's loaded: older pages stay, everything from the
     * page's first message on is replaced by the page. With [keepingAll] (one
     * sent message), nothing already loaded is dropped.
     */
    fun newest(page: List<Message>, loaded: List<Message>, keepingAll: Boolean = false): List<Message> {
        val first = page.firstOrNull() ?: return if (keepingAll) loaded else emptyList()
        val ids = page.map { it.id }.toSet()
        val kept = if (keepingAll) loaded.filter { it.id !in ids } else loaded.filter { it.id < first.id }
        return (kept + page).sortedBy { it.id }
    }

    /** An older page before what's loaded, without repeats. */
    fun older(page: List<Message>, loaded: List<Message>): List<Message> {
        val ids = loaded.map { it.id }.toSet()
        return (page.filter { it.id !in ids } + loaded).sortedBy { it.id }
    }
}
