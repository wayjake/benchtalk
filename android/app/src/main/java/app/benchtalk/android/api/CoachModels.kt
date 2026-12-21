package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

// The coach side. Every coach route is /teams/:teamId/... and answers 404 for
// anyone not on that team's staff (docs/api/v1/README.md, "The coach side").

/** How many have answered: `{ yes, no, maybe, none }` */
@Serializable
data class RsvpCounts(val yes: Int = 0, val no: Int = 0, val maybe: Int = 0, val none: Int = 0) {
    /** "5 going · 1 maybe · 6 haven't answered" */
    val summary: String
        get() = buildList {
            add("$yes going")
            if (maybe > 0) add("$maybe maybe")
            if (no > 0) add("$no can't")
            if (none > 0) add("$none haven't answered")
        }.joinToString(" · ")
}

/** GET /teams/:teamId/home (schedule.overview) */
@Serializable
data class TeamHome(
    val team: Team,
    val words: Words = Words(),
    val today: String,
    @Serializable(with = LenientHomeGame::class) val nextGame: Game? = null,
    @Serializable(with = HomeGameList::class) val laterGames: List<Game> = emptyList(),
    val hasPastGames: Boolean = false,
    @Serializable(with = HomeEventList::class) val comingUp: List<Event> = emptyList(),
    @Serializable(with = HomePlayerList::class) val roster: List<Player> = emptyList(),
    @Serializable(with = NeedsYouList::class) val needsYou: List<NeedsYou> = emptyList(),
) {
    @Serializable
    data class Team(val id: String, val code: String, val name: String, val kind: TeamKind = TeamKind.Unknown)

    @Serializable
    data class Words(val family: String = "family", val families: String = "families")

    @Serializable
    data class Game(
        val id: String,
        val opponent: String? = null,
        val date: String,
        val time: String? = null,
        val field: String? = null,
        val homeAway: HomeAway? = null,
        /** "HH:MM" to arrive by (the next game only) */
        val arriveBy: String? = null,
        /** "Ready", "Not started" or "2 of 4 quarters" (the next game only) */
        val lineup: String? = null,
        val plannedQuarters: List<Int>? = null,
        val rsvps: RsvpCounts? = null,
    ) {
        val title: String get() = opponent?.let { "vs $it" } ?: "Game"
    }

    @Serializable
    data class Event(
        val key: String,
        val type: EventType = EventType.Unknown,
        val id: String,
        val title: String,
        val date: String,
        val time: String? = null,
        val endTime: String? = null,
        val location: String? = null,
        val arriveBy: String? = null,
        val rsvps: RsvpCounts? = null,
    )

    @Serializable
    data class Player(val id: String, val name: String, val jerseyNumber: Int? = null)

    @Serializable
    data class NeedsYou(
        val key: String,
        val kind: Kind = Kind.Unknown,
        val title: String,
        val detail: String? = null,
        /** The conversation or announcement it's about */
        @SerialName("id") val targetId: String? = null,
        /** The same thing on the web, for what the app can't open yet */
        val webPath: String,
    ) {
        @Serializable
        enum class Kind {
            @SerialName("unread") Unread,
            @SerialName("moreUnread") MoreUnread,
            @SerialName("announcement") Announcement,
            @SerialName("unmatched") Unmatched,
            @SerialName("invite") Invite,
            @SerialName("missingEmail") MissingEmail,
            Unknown,
        }
    }
}

/** GET /teams/:teamId/schedule */
@Serializable
data class TeamSchedule(
    val today: String,
    @Serializable(with = ScheduleItemList::class) val upcoming: List<Item> = emptyList(),
    @Serializable(with = PastGameList::class) val past: List<PastGame> = emptyList(),
    @Serializable(with = LenientWebPaths::class) val webPaths: WebPaths? = null,
) {
    /** One row: a game or practice, or a tournament above its games. */
    sealed interface Item {
        val key: String

        data class EventRow(val event: Event) : Item {
            override val key get() = event.key
        }

        data class TournamentRow(val tournament: Tournament) : Item {
            override val key get() = "tournament-${tournament.id}"
        }
    }

    @Serializable
    data class Event(
        val key: String,
        val type: EventType = EventType.Unknown,
        val id: String,
        val date: String,
        val time: String? = null,
        val endTime: String? = null,
        val title: String,
        val location: String? = null,
        val homeAway: HomeAway? = null,
        val arriveBy: String? = null,
        val cancelled: Boolean = false,
        val weekly: Boolean = false,
        val familyNotes: String? = null,
        /** The coach's own notes: staff only */
        val coachNotes: String? = null,
        val tournament: ScheduleEvent.TournamentRef? = null,
        val rsvps: RsvpCounts? = null,
        @Serializable(with = JobLineList::class) val jobs: List<JobLine> = emptyList(),
        @Serializable(with = EventExpenseList::class) val expenses: List<Expense> = emptyList(),
        val webPath: String,
        val editPath: String? = null,
        val lineupPath: String? = null,
    )

    /** "Snacks: Ava's family, 1 open" */
    @Serializable
    data class JobLine(val id: String, val title: String, val holders: List<String> = emptyList(), val openSpots: Int = 0) {
        val summary: String
            get() {
                val parts = holders + listOfNotNull(if (openSpots > 0) "$openSpots open" else null)
                return "$title: ${if (parts.isEmpty()) "nobody yet" else parts.joinToString(", ")}"
            }
    }

    @Serializable
    data class Expense(val itemId: String, val name: String, val cents: Long = 0)

    @Serializable
    data class Tournament(
        val id: String,
        val name: String,
        val startDate: String,
        val endDate: String,
        val location: String? = null,
        val games: Int = 0,
        val webPath: String,
    )

    @Serializable
    data class PastGame(
        val key: String,
        val id: String,
        val date: String,
        val time: String? = null,
        val title: String,
        val location: String? = null,
        val homeAway: HomeAway? = null,
        val coachNotes: String? = null,
        val lineupPath: String? = null,
    )

    @Serializable
    data class WebPaths(
        val addGame: String? = null,
        val addPractice: String? = null,
        val addTournament: String? = null,
        val jobsByFamily: String? = null,
    )

    /** An item as sent; one of a kind this version doesn't know is left out. */
    @Serializable
    internal data class RawItem(
        val kind: String,
        @Serializable(with = LenientScheduleEvent::class) val event: Event? = null,
        @Serializable(with = LenientScheduleTournament::class) val tournament: Tournament? = null,
    ) {
        val item: Item?
            get() = when (kind) {
                "event" -> event?.let(Item::EventRow)
                "tournament" -> tournament?.let(Item::TournamentRow)
                else -> null
            }
    }
}

/** GET /teams/:teamId/events/:type/:id, and what every change there answers with */
@Serializable
data class StaffEvent(
    val today: String,
    val event: Event,
    /** Answering for a family and Remind: false once it's past or cancelled */
    val canAnswer: Boolean = false,
    val canRemindJobs: Boolean = false,
    val rsvps: RsvpCounts = RsvpCounts(),
    @Serializable(with = StaffEventPlayerList::class) val players: List<Player> = emptyList(),
    @Serializable(with = StaffJobList::class) val jobs: List<Job> = emptyList(),
    @Serializable(with = AssigneeList::class) val assignable: List<Assignee> = emptyList(),
    val webPath: String,
    /** What a reminder did ("Reminded 2 people."), on the answer to one */
    val message: String? = null,
) {
    @Serializable
    data class Event(
        val key: String,
        val type: EventType = EventType.Unknown,
        val id: String,
        val date: String,
        val time: String? = null,
        val endTime: String? = null,
        val title: String,
        val location: String? = null,
        val homeAway: HomeAway? = null,
        val arriveBy: String? = null,
        val cancelled: Boolean = false,
        /** What families see */
        val notes: String? = null,
        val tournament: ScheduleEvent.TournamentRef? = null,
    )

    @Serializable
    data class Player(
        val id: String,
        val name: String,
        val jerseyNumber: Int? = null,
        /** Null: no reply yet */
        val status: RsvpStatus? = null,
        val answeredBy: String? = null,
        val onApp: Boolean = false,
    ) {
        val waiting: Boolean get() = status == null || status == RsvpStatus.Unknown
    }

    @Serializable
    data class Job(
        val id: String,
        val title: String,
        val details: String? = null,
        val timing: EventJob.Timing? = null,
        val mode: EventJob.Mode = EventJob.Mode.Unknown,
        val spots: Int = 1,
        val openSpots: Int = 0,
        @Serializable(with = StaffHolderList::class) val holders: List<Holder> = emptyList(),
    ) {
        @Serializable
        data class Holder(val signupId: String, val kind: String = "family", val label: String)
    }

    /** Someone a job can go to: a family on the team that day, or staff */
    @Serializable
    data class Assignee(val key: String, val kind: String = "family", val label: String)
}

/** A job as staff write it: the web's job form */
data class JobFields(val title: String, val details: String?, val timing: EventJob.Timing?, val mode: EventJob.Mode, val spots: Int)

/** GET /teams/:teamId/events/:type/:id/remind */
@Serializable
data class EventReminder(
    val open: Boolean = false,
    @Serializable(with = ReminderFamilyList::class) val families: List<Family> = emptyList(),
    val unreachable: List<String> = emptyList(),
    val subject: String = "",
    val body: String = "",
    val emailConfigured: Boolean = false,
    val testMode: Boolean = false,
) {
    @Serializable
    data class Family(val key: String, val label: String, val waitingNames: List<String> = emptyList(), val onApp: Boolean = false)
}

/** POST /teams/:teamId/events/:type/:id/remind */
@Serializable
data class Reminded(val messaged: Int = 0, val failed: Int = 0, val message: String = "")

object LenientHomeGame : KSerializer<TeamHome.Game?> by LenientSerializer(TeamHome.Game.serializer())
object HomeGameList : KSerializer<List<TeamHome.Game>> by LossyListSerializer(TeamHome.Game.serializer())
object HomeEventList : KSerializer<List<TeamHome.Event>> by LossyListSerializer(TeamHome.Event.serializer())
object HomePlayerList : KSerializer<List<TeamHome.Player>> by LossyListSerializer(TeamHome.Player.serializer())
object NeedsYouList : KSerializer<List<TeamHome.NeedsYou>> by LossyListSerializer(TeamHome.NeedsYou.serializer())
object PastGameList : KSerializer<List<TeamSchedule.PastGame>> by LossyListSerializer(TeamSchedule.PastGame.serializer())
object JobLineList : KSerializer<List<TeamSchedule.JobLine>> by LossyListSerializer(TeamSchedule.JobLine.serializer())
object EventExpenseList : KSerializer<List<TeamSchedule.Expense>> by LossyListSerializer(TeamSchedule.Expense.serializer())
object LenientWebPaths : KSerializer<TeamSchedule.WebPaths?> by LenientSerializer(TeamSchedule.WebPaths.serializer())
object LenientScheduleEvent : KSerializer<TeamSchedule.Event?> by LenientSerializer(TeamSchedule.Event.serializer())
object LenientScheduleTournament : KSerializer<TeamSchedule.Tournament?> by LenientSerializer(TeamSchedule.Tournament.serializer())
object StaffEventPlayerList : KSerializer<List<StaffEvent.Player>> by LossyListSerializer(StaffEvent.Player.serializer())
object StaffJobList : KSerializer<List<StaffEvent.Job>> by LossyListSerializer(StaffEvent.Job.serializer())
object StaffHolderList : KSerializer<List<StaffEvent.Job.Holder>> by LossyListSerializer(StaffEvent.Job.Holder.serializer())
object AssigneeList : KSerializer<List<StaffEvent.Assignee>> by LossyListSerializer(StaffEvent.Assignee.serializer())
object ReminderFamilyList : KSerializer<List<EventReminder.Family>> by LossyListSerializer(EventReminder.Family.serializer())

/** The Schedule's rows, in the server's order, without kinds this version can't show. */
object ScheduleItemList : KSerializer<List<TeamSchedule.Item>> {
    private val raw = LossyListSerializer(TeamSchedule.RawItem.serializer())
    override val descriptor: SerialDescriptor = raw.descriptor
    override fun deserialize(decoder: Decoder): List<TeamSchedule.Item> = raw.deserialize(decoder).mapNotNull { it.item }
    override fun serialize(encoder: Encoder, value: List<TeamSchedule.Item>) = error("Read only")
}
