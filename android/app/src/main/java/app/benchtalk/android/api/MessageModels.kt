package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// GET /family/conversations and the /conversations calls, as in
// docs/api/v1/README.md ("Messages") and its fixtures. The server decides who
// can post, reply, delete and report, and writes the words at the top of a
// thread (app/utils/conversation-json.ts); the app shows what it's told.

@Serializable
enum class ConversationKind {
    @SerialName("team") Team,
    @SerialName("direct") Direct,
    @SerialName("group") Group,
    @SerialName("channel") Channel,
    Unknown,
}

@Serializable
enum class StaffRole(val label: String?) {
    @SerialName("coach") Coach("Coach"),
    @SerialName("assistant-coach") AssistantCoach("Asst. coach"),
    @SerialName("team-manager") TeamManager("Team manager"),
    Unknown(null),
}

// The Messages list

@Serializable
data class ConversationList(@Serializable(with = ConversationRowList::class) val conversations: List<ConversationRow> = emptyList())

@Serializable
data class ConversationRow(
    /** Null for a staff member the family hasn't written to yet: open it with [start]. */
    val id: String? = null,
    val kind: ConversationKind = ConversationKind.Unknown,
    val teamId: String,
    val teamName: String,
    val title: String,
    val subtitle: String = "",
    val staffRole: StaffRole? = null,
    val audience: String? = null,
    val lastMessageAt: String? = null,
    val lastMessagePreview: String? = null,
    /** Opening a thread reads it, so the list clears this without a reload. */
    val unread: Int = 0,
    val start: Start? = null,
) {
    @Serializable
    data class Start(val teamId: String, val staffId: String)

    val rowId: String get() = id ?: "start-${start?.staffId ?: title}"

    /** A channel's title is its bare name. */
    val shownTitle: String get() = if (kind == ConversationKind.Channel) "# $title" else title

    /** The team chat and channels; the rest are direct messages and groups. */
    val isChannel: Boolean get() = kind == ConversationKind.Team || kind == ConversationKind.Channel
}

@Serializable
data class ConversationOpened(val id: String)

// One conversation

@Serializable
data class ConversationHeader(
    val id: String,
    val kind: ConversationKind = ConversationKind.Unknown,
    val teamId: String,
    val teamName: String,
    val title: String,
    val subtitle: String = "",
    val emptyText: String = "",
    val placeholder: String = "Message",
    /** Why nothing can be sent here, shown instead of the box */
    val readOnly: String? = null,
    /** "Only staff post here", shown instead of the box; replies in threads still work */
    val postNote: String? = null,
    val staffRole: StaffRole? = null,
    val canPost: Boolean = false,
    val canReply: Boolean = false,
    /** The reactions people can pick */
    val reactions: List<String> = emptyList(),
    /** `staff` or `parent`; null from an older server */
    val side: String? = null,
)

@Serializable
data class ConversationPage(
    val conversation: ConversationHeader,
    @Serializable(with = MessageList::class) val messages: List<Message> = emptyList(),
    val hasOlder: Boolean = false,
    @Serializable(with = LenientReceipts::class) val receipts: ReadReceipts? = null,
)

@Serializable
data class ThreadReplies(
    val conversation: ConversationHeader,
    val root: Message,
    @Serializable(with = MessageList::class) val replies: List<Message> = emptyList(),
)

/** A send, reaction, Got it or delete answers with the message as it is now (null once it's gone). */
@Serializable
data class MessageUpdated(val message: Message? = null)

@Serializable
data class Message(
    val id: String,
    val parentId: String? = null,
    val clientId: String? = null,
    val sender: Sender,
    val mine: Boolean = false,
    val body: String = "",
    val createdAt: String? = null,
    val deleted: Boolean = false,
    val viaEmail: Boolean = false,
    @Serializable(with = LenientAnnouncement::class) val announcement: Announcement? = null,
    @Serializable(with = LenientEventNotice::class) val eventNotice: EventNotice? = null,
    @Serializable(with = LenientTaskNotice::class) val taskNotice: TaskNotice? = null,
    @Serializable(with = ReactionList::class) val reactions: List<Reaction> = emptyList(),
    @Serializable(with = LenientThread::class) val thread: ThreadSummary? = null,
    val canDelete: Boolean = false,
    val canReport: Boolean = false,
) {
    @Serializable
    data class Sender(
        /** Null for an email reply from a family not on the app */
        val id: String? = null,
        val name: String,
        val role: StaffRole? = null,
    ) {
        val firstName: String get() = name.trim().split(' ').firstOrNull()?.takeIf { it.isNotEmpty() } ?: name
    }

    @Serializable
    data class Announcement(val id: String, val subject: String = "", val ask: Ask = Ask.Unknown, val acknowledged: Boolean = false) {
        @Serializable
        enum class Ask {
            @SerialName("none") None,
            @SerialName("ack") Ack,
            @SerialName("reply") Reply,
            Unknown,
        }

        /** Got it shows until the family has answered. */
        val wantsGotIt: Boolean get() = ask == Ask.Ack && !acknowledged
    }

    @Serializable
    data class Reaction(val emoji: String, val count: Int = 0, val mine: Boolean = false, val names: List<String> = emptyList())

    @Serializable
    data class ThreadSummary(val count: Int = 0, val lastAt: String? = null, val names: List<String> = emptyList())

    val sentAt get() = ApiTime.parse(createdAt)
}

/** A schedule change's card (app/utils/event-notice.ts): the event before and after. */
@Serializable
data class EventNotice(
    val kind: Kind = Kind.Unknown,
    val eventType: EventType = EventType.Unknown,
    /** Games: "vs Eagles". Practices: null. */
    val title: String? = null,
    val before: Snapshot? = null,
    val after: Snapshot,
    val laterInSeries: Int? = null,
) {
    @Serializable
    enum class Kind {
        @SerialName("changed") Changed,
        @SerialName("cancelled") Cancelled,
        @SerialName("restored") Restored,
        Unknown,
    }

    @Serializable
    data class Snapshot(val date: String, val start: String? = null, val end: String? = null, val location: String? = null, val arriveBy: String? = null)
}

/** A task reminder's card (app/utils/task-notice.ts). */
@Serializable
data class TaskNotice(@Serializable(with = TaskNoticeItemList::class) val items: List<Item> = emptyList(), val more: Int = 0) {
    @Serializable
    data class Item(val taskId: String, val title: String, val dueDate: String? = null, val kidNames: List<String> = emptyList())
}

/**
 * Read receipts, as on the web (utils/read-receipts.ts): one summary per
 * conversation, from which each message's readers are worked out. Ids are
 * UUIDv7s, so comparing them as text compares when they were sent.
 */
@Serializable
data class ReadReceipts(
    val kind: ConversationKind = ConversationKind.Unknown,
    /** People on the app in it, you included; under 2 means nobody else can read */
    val participants: Int = 0,
    @Serializable(with = ReaderList::class) val readers: List<Reader> = emptyList(),
) {
    @Serializable
    data class Reader(
        val userId: String,
        val name: String = "Someone",
        /** Has read every message up to this id */
        val upTo: String,
        /** Each move of their marker, oldest first */
        @Serializable(with = MarkList::class) val marks: List<Mark> = emptyList(),
    )

    @Serializable
    data class Mark(val upTo: String, val at: String)

    /** Someone who has read a message; [at] is null when they read it before read times were kept */
    data class MessageReader(val userId: String, val name: String, val at: java.time.Instant?)

    /**
     * Whether a message says anything about who read it: only where someone
     * else on the app could, and in a private thread only your own messages.
     */
    fun appliesTo(message: Message): Boolean =
        participants > 1 && !message.deleted && (kind != ConversationKind.Direct || message.mine)

    /** Who has read this message, earliest first. The sender never counts. */
    fun readersOf(messageId: String, senderId: String?): List<MessageReader> = readers
        .filter { it.upTo >= messageId && it.userId != senderId }
        .map { reader -> MessageReader(reader.userId, reader.name, ApiTime.parse(reader.marks.firstOrNull { it.upTo >= messageId }?.at)) }
        .sortedBy { it.at ?: java.time.Instant.MIN }
}

// Report and block (POST /reports, /blocks)

/** REPORT_REASON_LABELS in app/utils/moderation.ts. */
enum class ReportReason(val wire: String, val label: String) {
    Harassment("harassment", "Bullying or harassment"),
    Inappropriate("inappropriate", "Sexual or violent content, or hate"),
    Spam("spam", "Spam or a scam"),
    Safety("safety", "A child may be at risk"),
    Other("other", "Something else"),
}

@Serializable
data class Created(val id: String)

@Serializable
data class BlockedPeople(@Serializable(with = BlockedPersonList::class) val blocked: List<Person> = emptyList()) {
    @Serializable
    data class Person(val id: String, val name: String? = null, val blockedAt: String? = null)
}

object ConversationRowList : KSerializer<List<ConversationRow>> by LossyListSerializer(ConversationRow.serializer())
object MessageList : KSerializer<List<Message>> by LossyListSerializer(Message.serializer())
object ReactionList : KSerializer<List<Message.Reaction>> by LossyListSerializer(Message.Reaction.serializer())
object TaskNoticeItemList : KSerializer<List<TaskNotice.Item>> by LossyListSerializer(TaskNotice.Item.serializer())
object ReaderList : KSerializer<List<ReadReceipts.Reader>> by LossyListSerializer(ReadReceipts.Reader.serializer())
object MarkList : KSerializer<List<ReadReceipts.Mark>> by LossyListSerializer(ReadReceipts.Mark.serializer())
object BlockedPersonList : KSerializer<List<BlockedPeople.Person>> by LossyListSerializer(BlockedPeople.Person.serializer())

// A card the app can't read is left off; the message still shows.
object LenientAnnouncement : KSerializer<Message.Announcement?> by LenientSerializer(Message.Announcement.serializer())
object LenientEventNotice : KSerializer<EventNotice?> by LenientSerializer(EventNotice.serializer())
object LenientTaskNotice : KSerializer<TaskNotice?> by LenientSerializer(TaskNotice.serializer())
object LenientThread : KSerializer<Message.ThreadSummary?> by LenientSerializer(Message.ThreadSummary.serializer())
object LenientReceipts : KSerializer<ReadReceipts?> by LenientSerializer(ReadReceipts.serializer())
