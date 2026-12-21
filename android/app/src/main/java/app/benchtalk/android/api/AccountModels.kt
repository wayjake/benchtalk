package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable

// The person's own settings (GET /api/v1/account, docs/api/v1/README.md →
// Settings), deleting the account, and push.

@Serializable
data class Account(
    val name: String? = null,
    val email: String = "",
    @Serializable(with = NotificationSettingList::class) val notifications: List<NotificationSetting> = emptyList(),
    @Serializable(with = LenientCalendar::class) val calendar: CalendarLinks? = null,
)

/** One kind of notification and this person's choices. Account-wide, whatever this phone's state. */
@Serializable
data class NotificationSetting(
    val kind: String,
    val label: String,
    val detail: String? = null,
    /** Can't be turned off (team announcements) */
    val locked: Boolean = false,
    val push: Boolean = true,
    /** Null when this kind never comes by email */
    val email: Boolean? = null,
)

/** Their private calendar feed: `google` adds it to Google Calendar, `https` is the link to copy. */
@Serializable
data class CalendarLinks(val https: String, val apple: String? = null, val google: String? = null)

enum class NotificationChannel(val wire: String) { Push("push"), Email("email") }

/** GET /account/delete: what happens to the teams they own. */
@Serializable
data class AccountDeletePlan(@Serializable(with = DeletePlanTeamList::class) val teams: List<Team> = emptyList()) {
    @Serializable
    data class Team(val name: String, val nextOwner: String? = null, val archived: Boolean = false)
}

/** What the push service said to "Send a test notification" (POST /push/test). */
@Serializable
data class PushTestResult(val sent: Int = 0, @Serializable(with = PushFailureList::class) val failed: List<Failure> = emptyList()) {
    @Serializable
    data class Failure(val status: Int? = null, val reason: String? = null)
}

object NotificationSettingList : KSerializer<List<NotificationSetting>> by LossyListSerializer(NotificationSetting.serializer())
object DeletePlanTeamList : KSerializer<List<AccountDeletePlan.Team>> by LossyListSerializer(AccountDeletePlan.Team.serializer())
object PushFailureList : KSerializer<List<PushTestResult.Failure>> by LossyListSerializer(PushTestResult.Failure.serializer())
object LenientCalendar : KSerializer<CalendarLinks?> by LenientSerializer(CalendarLinks.serializer())
