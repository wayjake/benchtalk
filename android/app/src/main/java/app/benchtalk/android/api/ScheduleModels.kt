package app.benchtalk.android.api

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// GET /family/schedule, PUT /rsvps and the job spot calls, as in
// docs/api/v1/README.md ("Family schedule") and its fixtures. The server
// decides who can answer, what changed and which jobs this family can take
// (app/utils/family-schedule.ts); the app shows what it's told.

@Serializable
data class FamilySchedule(
    /** The server's today, "YYYY-MM-DD": Today and Tomorrow come from it, not the phone. */
    val today: String,
    @Serializable(with = ScheduleKidList::class) val kids: List<ScheduleKid> = emptyList(),
    @Serializable(with = GuestTeamList::class) val guestTeams: List<GuestTeam> = emptyList(),
    @Serializable(with = TournamentList::class) val tournaments: List<Tournament> = emptyList(),
    @Serializable(with = ScheduleEventList::class) val events: List<ScheduleEvent> = emptyList(),
    /**
     * The game shown as Next game, chosen by the server: the first one not
     * cancelled and not over. A server from before 2026-12-19 doesn't send it.
     */
    val nextGameKey: String? = null,
) {
    val nextGame: ScheduleEvent?
        get() = if (nextGameKey != null) events.firstOrNull { it.key == nextGameKey }
        else events.firstOrNull { it.type == EventType.Game && !it.cancelled }

    @Serializable
    data class GuestTeam(val teamId: String, val teamName: String, val lastDay: String)
}

@Serializable
data class ScheduleKid(
    val playerId: String,
    val name: String,
    val teamId: String,
    val teamCode: String? = null,
    val teamName: String,
    val teamKind: TeamKind = TeamKind.Unknown,
    val guestUntil: String? = null,
) {
    val firstName: String get() = name.trim().split(' ').firstOrNull()?.takeIf { it.isNotEmpty() } ?: name
}

@Serializable
data class Tournament(
    val id: String,
    val teamId: String,
    val name: String,
    val startDate: String,
    val endDate: String,
    val location: String? = null,
    val notes: String? = null,
    /** How many of the schedule's games are in it */
    val games: Int? = null,
)

@Serializable
enum class EventType(val path: String) {
    @SerialName("game") Game("game"),
    @SerialName("practice") Practice("practice"),
    Unknown("unknown"),
}

@Serializable
enum class RsvpStatus(val wire: String, val label: String) {
    @SerialName("yes") Yes("yes", "Going"),
    @SerialName("maybe") Maybe("maybe", "Maybe"),
    @SerialName("no") No("no", "Can't go"),
    Unknown("unknown", "Answered");

    companion object {
        /** The three a person can pick */
        val choices = listOf(Yes, Maybe, No)
    }
}

@Serializable
enum class HomeAway {
    @SerialName("home") Home,
    @SerialName("away") Away,
    Unknown,
}

@Serializable
data class ScheduleEvent(
    /** "game-<id>" or "practice-<id>": unique across both kinds */
    val key: String,
    val type: EventType = EventType.Unknown,
    val id: String,
    val teamId: String,
    /** "YYYY-MM-DD" */
    val date: String,
    /** "HH:MM", 24-hour, the field's wall clock */
    val time: String? = null,
    val endTime: String? = null,
    val title: String,
    val location: String? = null,
    val homeAway: HomeAway? = null,
    val notes: String? = null,
    val arriveBy: String? = null,
    val cancelled: Boolean = false,
    val tournament: TournamentRef? = null,
    /** RSVPs and job spots can still change */
    val canAnswer: Boolean = false,
    @Serializable(with = EventPlayerList::class) val players: List<EventPlayer> = emptyList(),
    @Serializable(with = EventChangeList::class) val changes: List<EventChange> = emptyList(),
    @Serializable(with = EventJobList::class) val jobs: List<EventJob> = emptyList(),
) {
    @Serializable
    data class TournamentRef(val id: String, val name: String)

    /** The earlier value of a detail that changed, if it did. */
    fun change(field: EventChange.Field): EventChange? = changes.firstOrNull { it.field == field }
}

@Serializable
data class EventPlayer(val playerId: String, val answer: RsvpAnswer? = null)

@Serializable
data class RsvpAnswer(
    val status: RsvpStatus = RsvpStatus.Unknown,
    val byMe: Boolean = false,
    /** The first name of whoever answered, when it wasn't this person */
    val byName: String? = null,
)

/** One detail changed since families last planned around it. `was` null: there wasn't one. */
@Serializable
data class EventChange(
    val field: Field = Field.Unknown,
    val was: String? = null,
    /** For `time`: the old end */
    val wasEnd: String? = null,
) {
    @Serializable
    enum class Field {
        @SerialName("date") Date,
        @SerialName("time") Time,
        @SerialName("location") Location,
        @SerialName("arriveBy") ArriveBy,
        Unknown,
    }
}

@Serializable
data class EventJob(
    val id: String,
    val title: String,
    val details: String? = null,
    val timing: Timing? = null,
    val mode: Mode = Mode.Unknown,
    val spots: Int = 0,
    val openSpots: Int = 0,
    @Serializable(with = JobHolderList::class) val holders: List<Holder> = emptyList(),
    val canTake: Boolean = false,
    val canGiveBack: Boolean = false,
) {
    @Serializable
    enum class Timing {
        @SerialName("before") Before,
        @SerialName("during") During,
        @SerialName("after") After,
        Unknown,
    }

    @Serializable
    enum class Mode {
        @SerialName("volunteer") Volunteer,
        @SerialName("assigned") Assigned,
        Unknown,
    }

    @Serializable
    data class Holder(val signupId: String, val label: String, val mine: Boolean = false)

    val mine: Holder? get() = holders.firstOrNull { it.mine }
}

/** PUT /rsvps */
@Serializable
data class RsvpSaved(val rsvp: Saved) {
    @Serializable
    data class Saved(val playerId: String, val eventType: EventType = EventType.Unknown, val eventId: String, val status: RsvpStatus = RsvpStatus.Unknown)
}

/** POST and DELETE on a job's spots. `job` is null when the job was deleted meanwhile. */
@Serializable
data class JobUpdated(val job: EventJob? = null)

object ScheduleKidList : kotlinx.serialization.KSerializer<List<ScheduleKid>> by LossyListSerializer(ScheduleKid.serializer())
object GuestTeamList : kotlinx.serialization.KSerializer<List<FamilySchedule.GuestTeam>> by LossyListSerializer(FamilySchedule.GuestTeam.serializer())
object TournamentList : kotlinx.serialization.KSerializer<List<Tournament>> by LossyListSerializer(Tournament.serializer())
object ScheduleEventList : kotlinx.serialization.KSerializer<List<ScheduleEvent>> by LossyListSerializer(ScheduleEvent.serializer())
object EventPlayerList : kotlinx.serialization.KSerializer<List<EventPlayer>> by LossyListSerializer(EventPlayer.serializer())
object EventJobList : kotlinx.serialization.KSerializer<List<EventJob>> by LossyListSerializer(EventJob.serializer())
object JobHolderList : kotlinx.serialization.KSerializer<List<EventJob.Holder>> by LossyListSerializer(EventJob.Holder.serializer())

/** Changes the app can't name are left off, so the card never shows a blank one. */
object EventChangeList : kotlinx.serialization.KSerializer<List<EventChange>> {
    private val lossy = LossyListSerializer(EventChange.serializer())
    override val descriptor = lossy.descriptor
    override fun deserialize(decoder: kotlinx.serialization.encoding.Decoder) =
        lossy.deserialize(decoder).filter { it.field != EventChange.Field.Unknown }
    override fun serialize(encoder: kotlinx.serialization.encoding.Encoder, value: List<EventChange>) = lossy.serialize(encoder, value)
}
