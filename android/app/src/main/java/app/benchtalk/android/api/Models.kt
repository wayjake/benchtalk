package app.benchtalk.android.api

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate

// The answers Phase 0 reads: /config, sign-in and /me. Fixtures for each are in
// docs/api/v1/fixtures/, and ContractTest decodes every one of them.

/** GET /config */
@Serializable
data class AppConfig(
    val api: ApiVersions? = null,
    val client: ClientPolicy,
    @Serializable(with = FeaturesSerializer::class)
    val features: Map<String, Boolean> = emptyMap(),
    val links: Links? = null,
) {
    @Serializable
    data class ApiVersions(val version: Int, val supported: List<Int> = emptyList())

    @Serializable
    data class ClientPolicy(
        val platform: String? = null,
        val version: String? = null,
        val status: ClientStatus = ClientStatus.Unknown,
        val minSupported: String? = null,
        val latest: String? = null,
        val storeUrl: String? = null,
    )

    @Serializable
    data class Links(
        val privacy: String? = null,
        val terms: String? = null,
        val support: String? = null,
        val deleteAccount: String? = null,
    )

    /** A feature is on only when /config says `true`; unknown or missing is off. */
    fun isOn(feature: FeatureId) = features[feature.id] == true
}

@Serializable
enum class ClientStatus {
    @SerialName("ok") Ok,
    @SerialName("update_available") UpdateAvailable,
    @SerialName("update_required") UpdateRequired,
    Unknown,
}

/**
 * The catalog features (app/utils/features.ts) this app checks. Add one when
 * the app starts showing it, and in the same pull request move its Android
 * status in features.ts to beta with its `since` version (CLAUDE.md, 22g).
 */
enum class FeatureId(val id: String) {
    AuthPassword("auth.password"),
    AuthEmailCode("auth.email-code"),
    AuthEmailLink("auth.email-link"),
    AccountSides("account.sides"),
    AccountTeams("account.teams"),
    AccountSettings("account.settings"),
    AccountDelete("account.delete"),
    AccountTerms("account.terms"),
    AccountPush("account.push"),
    ScheduleFamily("schedule.family"),
    ScheduleRsvp("schedule.rsvp"),
    ScheduleJobs("schedule.jobs"),
    ScheduleCalendarFeed("schedule.calendar-feed"),
    ScheduleOverview("schedule.overview"),
    ScheduleEvent("schedule.event"),
    MessagesInbox("messages.inbox"),
    MessagesThread("messages.thread"),
    MessagesReactions("messages.reactions"),
    MessagesReportBlock("messages.report-block"),
    AnnouncementsGotIt("announcements.got-it"),
    FeedView("feed.view"),
    FeedPost("feed.post"),
    TasksFamily("tasks.family"),
    RosterHousehold("roster.household"),
    FinancesFamily("finances.family"),
}

/** POST /auth/password, /auth/email-code/verify and /auth/link */
@Serializable
data class AuthToken(
    val token: String,
    /** ISO 8601; 90 days from the last use */
    val expiresAt: String? = null,
    val user: ApiUser,
) {
    val expires: Instant? get() = expiresAt?.let { runCatching { Instant.parse(it) }.getOrNull() }
}

@Serializable
data class ApiUser(val id: String, val email: String, val name: String? = null) {
    val firstName: String? get() = name?.trim()?.split(' ')?.firstOrNull()?.takeIf { it.isNotEmpty() }
}

/** POST /auth/email-code. `devCode` and `devLink` only from a dev server with email off. */
@Serializable
data class EmailCodeSent(val sent: Boolean = false, val devCode: String? = null, val devLink: String? = null)

/** GET /me. The side follows from `staff` and `family`, never from a role. */
@Serializable
data class Me(
    val user: ApiUser,
    val terms: Terms? = null,
    @Serializable(with = StaffTeamList::class)
    val staff: List<StaffTeam> = emptyList(),
    @Serializable(with = FamilyKidList::class)
    val family: List<FamilyKid> = emptyList(),
) {
    @Serializable
    data class Terms(val version: String, val accepted: Boolean)

    val isEmpty: Boolean get() = staff.isEmpty() && family.isEmpty()
}

@Serializable
data class StaffTeam(
    val id: String,
    val code: String,
    val name: String,
    val kind: TeamKind = TeamKind.Unknown,
    val format: String? = null,
    val ageGroup: String? = null,
    val season: String? = null,
    val isOwner: Boolean? = null,
) {
    /** "U12 · 9v9 · Fall 2026 · Owner" */
    val detail: String
        get() = listOf(ageGroup, format, season, if (isOwner == true) "Owner" else null)
            .filter { !it.isNullOrEmpty() }
            .joinToString(" · ")
}

@Serializable
data class FamilyKid(
    val playerId: String,
    val name: String,
    val jerseyNumber: Int? = null,
    val teamId: String,
    val teamCode: String,
    val teamName: String,
    val teamKind: TeamKind = TeamKind.Unknown,
    /** "YYYY-MM-DD", the last day, for a guest player */
    val guestUntil: String? = null,
) {
    /** "Mia Kim · #7" */
    val title: String get() = jerseyNumber?.let { "$name · #$it" } ?: name

    val guestLastDay: LocalDate? get() = guestUntil?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
}

@Serializable
enum class TeamKind {
    @SerialName("youth") Youth,
    @SerialName("adult") Adult,
    Unknown,
}

object StaffTeamList : kotlinx.serialization.KSerializer<List<StaffTeam>> by LossyListSerializer(StaffTeam.serializer())
object FamilyKidList : kotlinx.serialization.KSerializer<List<FamilyKid>> by LossyListSerializer(FamilyKid.serializer())
