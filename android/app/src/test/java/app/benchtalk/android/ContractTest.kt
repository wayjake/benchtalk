package app.benchtalk.android

import app.benchtalk.android.api.Account
import app.benchtalk.android.api.EventReminder
import app.benchtalk.android.api.Reminded
import app.benchtalk.android.api.StaffEvent
import app.benchtalk.android.api.TeamHome
import app.benchtalk.android.api.TeamSchedule
import app.benchtalk.android.api.FamilyFinances
import app.benchtalk.android.api.FeedPage
import app.benchtalk.android.api.Media
import app.benchtalk.android.api.PostDetail
import app.benchtalk.android.api.UploadSlots
import app.benchtalk.android.api.FamilyTask
import app.benchtalk.android.api.FamilyTasks
import app.benchtalk.android.api.Households
import app.benchtalk.android.api.Invoice
import app.benchtalk.android.api.AccountDeletePlan
import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiTime
import app.benchtalk.android.api.BlockedPeople
import app.benchtalk.android.api.ConversationKind
import app.benchtalk.android.api.ConversationList
import app.benchtalk.android.api.ConversationOpened
import app.benchtalk.android.api.ConversationPage
import app.benchtalk.android.api.Created
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FamilySchedule
import app.benchtalk.android.api.JobUpdated
import app.benchtalk.android.api.MessageUpdated
import app.benchtalk.android.api.PushTestResult
import app.benchtalk.android.api.RsvpSaved
import app.benchtalk.android.api.RsvpStatus
import app.benchtalk.android.api.ThreadReplies
import app.benchtalk.android.api.ApiJson
import app.benchtalk.android.api.AppConfig
import app.benchtalk.android.api.AuthToken
import app.benchtalk.android.api.ClientStatus
import app.benchtalk.android.api.EmailCodeSent
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Me
import app.benchtalk.android.api.TeamKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

/**
 * The app against docs/api/v1: every fixture there decodes, and the rules for
 * leniency hold. The fixtures are the contract's own files (app/build.gradle.kts
 * passes their folder in), so a server change the app can't read fails here.
 */
class ContractTest {
    private val folder = File(System.getProperty("fixtures") ?: error("Run through Gradle: it sets the fixtures folder"))

    private fun fixture(name: String) = File(folder, "$name.json").readText()

    /** Every fixture the app reads, with the model it decodes into. */
    private val decoders: Map<String, (String) -> Any> = mapOf(
        "config" to { json -> ApiJson.decodeFromString(AppConfig.serializer(), json) },
        "auth-token" to { json -> ApiJson.decodeFromString(AuthToken.serializer(), json) },
        "email-code-sent" to { json -> ApiJson.decodeFromString(EmailCodeSent.serializer(), json) },
        "me-staff" to { json -> ApiJson.decodeFromString(Me.serializer(), json) },
        "me-family" to { json -> ApiJson.decodeFromString(Me.serializer(), json) },
        "error-invalid-credentials" to { json -> ApiError.from(401, json) },
        "error-upgrade-required" to { json -> ApiError.from(426, json) },
        "error-conflict" to { json -> ApiError.from(409, json) },
        // The family side (0.2.0)
        "family-schedule" to { json -> ApiJson.decodeFromString(FamilySchedule.serializer(), json) },
        "rsvp-saved" to { json -> ApiJson.decodeFromString(RsvpSaved.serializer(), json) },
        "job-spot-taken" to { json -> ApiJson.decodeFromString(JobUpdated.serializer(), json) },
        "family-conversations" to { json -> ApiJson.decodeFromString(ConversationList.serializer(), json) },
        "conversation-opened" to { json -> ApiJson.decodeFromString(ConversationOpened.serializer(), json) },
        "conversation-messages" to { json -> ApiJson.decodeFromString(ConversationPage.serializer(), json) },
        "conversation-messages-staff" to { json -> ApiJson.decodeFromString(ConversationPage.serializer(), json) },
        "conversation-replies" to { json -> ApiJson.decodeFromString(ThreadReplies.serializer(), json) },
        "message-sent" to { json -> ApiJson.decodeFromString(MessageUpdated.serializer(), json) },
        "message-reacted" to { json -> ApiJson.decodeFromString(MessageUpdated.serializer(), json) },
        "message-acknowledged" to { json -> ApiJson.decodeFromString(MessageUpdated.serializer(), json) },
        "report-created" to { json -> ApiJson.decodeFromString(Created.serializer(), json) },
        "blocks" to { json -> ApiJson.decodeFromString(BlockedPeople.serializer(), json) },
        "account" to { json -> ApiJson.decodeFromString(Account.serializer(), json) },
        "account-delete-plan" to { json -> ApiJson.decodeFromString(AccountDeletePlan.serializer(), json) },
        "push-test" to { json -> ApiJson.decodeFromString(PushTestResult.serializer(), json) },
        // To do, Finances, Your family (0.3.0)
        "family-tasks" to { json -> ApiJson.decodeFromString(FamilyTasks.serializer(), json) },
        "family-finances" to { json -> ApiJson.decodeFromString(FamilyFinances.serializer(), json) },
        "family-household" to { json -> ApiJson.decodeFromString(Households.serializer(), json) },
        "feed" to { json -> ApiJson.decodeFromString(FeedPage.serializer(), json) },
        "feed-post" to { json -> ApiJson.decodeFromString(PostDetail.serializer(), json) },
        "feed-uploads" to { json -> ApiJson.decodeFromString(UploadSlots.serializer(), json) },
        // The coach side
        "team-home" to { json -> ApiJson.decodeFromString(TeamHome.serializer(), json) },
        "team-schedule" to { json -> ApiJson.decodeFromString(TeamSchedule.serializer(), json) },
        "team-event" to { json -> ApiJson.decodeFromString(StaffEvent.serializer(), json) },
        "team-event-remind" to { json -> ApiJson.decodeFromString(EventReminder.serializer(), json) },
        "team-event-reminded" to { json -> ApiJson.decodeFromString(Reminded.serializer(), json) },
    )

    /**
     * Fixtures for screens the Android app doesn't have yet. Each loop moves its
     * fixtures from here into [decoders]; a fixture the iOS side adds lands here
     * until Android reads it, so their loops never break this test.
     */
    private val notModelledYet = setOf(
        "announcement-compose", "announcement-tracker",
        "channel-people", "channel-people-staff",
        "family-people", "group-people", "invite", "invite-accepted",
        "team-announcements",
        "team-channels", "team-conversations", "team-emails-to-sort",
        "team-families", "team-families-invite", "team-family", "team-family-household",
        "team-family-household-new", "team-family-household-saved", "team-family-notes", "team-finances", "team-finances-expense", "team-finances-expense-new", "team-finances-invoices", "team-finances-member", "team-game-form", "team-game-form-new", "team-lineup", "team-settings",
        "team-player-form", "team-player-form-new", "team-player-photo", "team-player-saved",
        "team-practice-form", "team-practice-form-new", "team-reports", "team-roster", "team-task",
        "team-task-message", "team-tasks", "team-tasks-remind", "team-tasks-reminded", "team-tournament",
    )

    private val fixtures: Set<String>
        get() = folder.listFiles { f -> f.extension == "json" }.orEmpty().map { it.nameWithoutExtension }.toSet()

    @Test fun everyFixtureDecodes() {
        assertTrue("No fixtures in $folder", fixtures.isNotEmpty())
        for (name in fixtures) {
            val decode = decoders[name]
            if (decode == null) {
                if (name !in notModelledYet) fail("$name.json has no model: add it to decoders, or to notModelledYet until a screen reads it")
                continue
            }
            try {
                decode(fixture(name))
            } catch (e: Exception) {
                fail("$name.json didn't decode: ${e.message}")
            }
        }
    }

    @Test fun theListOfFixturesNotReadYetOnlyShrinks() {
        assertEquals("Listed but gone from docs/api/v1/fixtures", emptySet<String>(), notModelledYet - fixtures)
        assertEquals("Both read and listed as not read", emptySet<String>(), notModelledYet intersect decoders.keys)
    }

    @Test fun config() {
        val config = ApiJson.decodeFromString(AppConfig.serializer(), fixture("config"))
        assertEquals(ClientStatus.Ok, config.client.status)
        assertTrue(config.isOn(FeatureId.AuthPassword))
        assertTrue(config.links?.privacy?.startsWith("https://") == true)
    }

    @Test fun meStaffAndFamily() {
        val staff = ApiJson.decodeFromString(Me.serializer(), fixture("me-staff"))
        assertEquals("Riverside Rockets", staff.staff.single().name)
        assertEquals(TeamKind.Youth, staff.staff.single().kind)
        assertTrue(staff.family.isEmpty())
        val family = ApiJson.decodeFromString(Me.serializer(), fixture("me-family"))
        assertTrue(family.family.isNotEmpty())
        assertFalse(family.isEmpty)
    }

    @Test fun familyTasks() {
        val list = ApiJson.decodeFromString(FamilyTasks.serializer(), fixture("family-tasks"))
        assertTrue(list.tasks.isNotEmpty())
        assertEquals(list.open, list.tasks.count { it.state == FamilyTask.State.Open })
        // Rows are keyed on id, which is unique even when a task shows once per kid
        assertEquals(list.tasks.size, list.tasks.map { it.id }.toSet().size)
    }

    @Test fun familyFinances() {
        val finances = ApiJson.decodeFromString(FamilyFinances.serializer(), fixture("family-finances"))
        val team = finances.teams.single()
        assertEquals(16600L, team.owedCents)
        assertTrue(team.pay!!.accounts.first { it.provider == app.benchtalk.android.api.PayAccount.Provider.Venmo }.payUrl!!.startsWith("https://venmo.com/"))
        assertTrue(team.pay!!.accounts.any { it.provider == app.benchtalk.android.api.PayAccount.Provider.Zelle && it.payUrl == null })
        assertEquals(Invoice.Status.PartPaid, team.invoices.first().status)
        assertTrue(team.invoices.first().isOpen)
        assertTrue(team.history.isNotEmpty())
        assertTrue(finances.methods.isNotEmpty())
    }

    @Test fun familyHousehold() {
        val household = ApiJson.decodeFromString(Households.serializer(), fixture("family-household")).households.single()
        val me = household.members.first()
        assertTrue(me.isYou)
        assertFalse(me.canRemove)
        assertFalse(me.canInvite)
    }

    @Test fun feed() {
        val page = ApiJson.decodeFromString(FeedPage.serializer(), fixture("feed"))
        assertTrue(page.posts.isNotEmpty())
        val video = page.posts.flatMap { it.media }.first { it.type == Media.Type.Video }
        // A video draws its poster and plays its url
        assertEquals(video.displayUrl, video.picture)
        assertTrue(video.url.startsWith("https://"))
        val detail = ApiJson.decodeFromString(PostDetail.serializer(), fixture("feed-post"))
        assertTrue(detail.comments.isNotEmpty())
        assertTrue(detail.post.stats.liked)
        val slot = ApiJson.decodeFromString(UploadSlots.serializer(), fixture("feed-uploads")).uploads.first()
        assertEquals("PUT", slot.method)
        assertEquals("file", slot.field)
        assertTrue(slot.headers.isNotEmpty())
    }

    @Test fun errorsKeepTheServersCodeAndMessage() {
        val wrong = ApiError.from(401, fixture("error-invalid-credentials"))
        assertEquals(ApiError.Code.InvalidCredentials, wrong.code)
        val old = ApiError.from(426, fixture("error-upgrade-required"))
        assertEquals(ApiError.Code.UpgradeRequired, old.code)
        assertTrue(old.message.isNotBlank())
    }

    // Leniency (docs/api/v1/README.md)

    @Test fun unknownValuesAndFieldsDontFailTheAnswer() {
        val config = ApiJson.decodeFromString(
            AppConfig.serializer(),
            """{"client":{"status":"something_new","extra":1},"features":{"auth.password":true,"odd":"yes","x":1},"new":{}}""",
        )
        assertEquals(ClientStatus.Unknown, config.client.status)
        assertEquals(mapOf("auth.password" to true), config.features)
        assertFalse(config.isOn(FeatureId.AuthEmailCode))
    }

    @Test fun aTeamTheAppCantReadIsLeftOut() {
        val me = ApiJson.decodeFromString(
            Me.serializer(),
            """{"user":{"id":"u","email":"a@b.c"},"staff":[{"id":"t","code":"c","name":"Rockets","kind":"futsal"},{"name":"no id"}]}""",
        )
        assertEquals(listOf("Rockets"), me.staff.map { it.name })
        assertEquals(TeamKind.Unknown, me.staff.single().kind)
        assertNull(me.terms)
    }

    @Test fun aNonJsonErrorStillHasACode() {
        assertEquals(ApiError.Code.ServerError, ApiError.from(502, "<html>Bad gateway</html>").code)
        assertEquals(ApiError.Code.Unauthorized, ApiError.from(401, "").code)
        assertEquals(ApiError.Code.UpgradeRequired, ApiError.from(426, "nope").code)
    }

    // The family side

    @Test fun familySchedule() {
        val schedule = ApiJson.decodeFromString(FamilySchedule.serializer(), fixture("family-schedule"))
        assertTrue(schedule.kids.isNotEmpty())
        assertTrue(schedule.events.isNotEmpty())
        val next = schedule.nextGame
        assertEquals(EventType.Game, next?.type)
        assertFalse(next!!.cancelled)
        // A server from before nextGameKey: the first game not cancelled
        val old = schedule.copy(nextGameKey = null)
        assertEquals(schedule.events.first { it.type == EventType.Game && !it.cancelled }.key, old.nextGame?.key)
    }

    @Test fun messagesAndTheirTimes() {
        val page = ApiJson.decodeFromString(ConversationPage.serializer(), fixture("conversation-messages"))
        assertEquals(ConversationKind.Team, page.conversation.kind)
        assertTrue(page.conversation.reactions.isNotEmpty())
        // SQLite's "2026-11-28 19:05:00" is UTC
        assertEquals(ApiTime.parse("2026-11-28T19:05:00Z"), page.messages.first().sentAt)
        assertTrue(page.messages.any { it.announcement?.subject?.isNotBlank() == true })
        val receipts = page.receipts!!
        assertTrue(receipts.participants > 1)
        val list = ApiJson.decodeFromString(ConversationList.serializer(), fixture("family-conversations"))
        assertTrue(list.conversations.any { it.kind == ConversationKind.Team })
    }

    @Test fun anUnreadableCardLeavesTheMessage() {
        val page = ApiJson.decodeFromString(
            ConversationPage.serializer(),
            """{"conversation":{"id":"c","teamId":"t","teamName":"T","title":"Chat"},"messages":[
              {"id":"m1","sender":{"id":"u","name":"Sam"},"body":"Hi","eventNotice":{"kind":"changed"},"announcement":"odd","thread":{"count":"two"}},
              {"id":"m2","sender":{"name":"Email family"},"createdAt":"2026-12-01T18:00:00.000Z","reactions":[{"emoji":"👍","count":1},{"nope":1}]}
            ],"receipts":"broken"}""",
        )
        assertEquals(listOf("m1", "m2"), page.messages.map { it.id })
        assertNull(page.messages[0].eventNotice)
        assertNull(page.messages[0].announcement)
        assertNull(page.messages[0].thread)
        assertEquals(1, page.messages[1].reactions.size)
        assertNull(page.receipts)
        assertEquals(ApiTime.parse("2026-12-01 18:00:00"), page.messages[1].sentAt)
    }

    @Test fun anUnknownRsvpOrChangeIsHandled() {
        val schedule = ApiJson.decodeFromString(
            FamilySchedule.serializer(),
            """{"today":"2026-12-08","events":[{"key":"game-1","type":"scrimmage","id":"1","teamId":"t","date":"2026-12-09","title":"vs X",
              "players":[{"playerId":"p","answer":{"status":"late"}}],"changes":[{"field":"weather","was":"sun"},{"field":"time","was":"09:00"}],
              "jobs":[{"id":"j","title":"Snacks","mode":"raffle","timing":"halftime"}]}]}""",
        )
        val event = schedule.events.single()
        assertEquals(EventType.Unknown, event.type)
        assertEquals(RsvpStatus.Unknown, event.players.single().answer?.status)
        assertEquals(1, event.changes.size)
        assertNull(schedule.nextGame)
    }

    @Test fun coachHome() {
        val home = ApiJson.decodeFromString(TeamHome.serializer(), fixture("team-home"))
        val game = home.nextGame!!
        assertEquals("vs Canyon Comets", game.title)
        assertEquals("0 going · 12 haven't answered", game.rsvps!!.summary)
        assertTrue(home.needsYou.any { it.kind == TeamHome.NeedsYou.Kind.Invite && it.targetId == null })
        assertTrue(home.needsYou.first { it.kind == TeamHome.NeedsYou.Kind.Unread }.targetId != null)
    }

    @Test fun coachScheduleKeepsTheServersOrder() {
        val schedule = ApiJson.decodeFromString(TeamSchedule.serializer(), fixture("team-schedule"))
        assertTrue(schedule.upcoming.isNotEmpty())
        val events = schedule.upcoming.filterIsInstance<TeamSchedule.Item.EventRow>().map { it.event }
        assertTrue(events.any { it.cancelled && it.rsvps == null })
        assertTrue(schedule.past.isNotEmpty())
        assertTrue(schedule.webPaths?.addGame != null)
        // An item of a kind this version doesn't know is left out, not a failure
        val odd = """{"today":"2026-12-15","upcoming":[{"kind":"poll","poll":{}},{"kind":"event","event":{"key":"k","type":"game","id":"g","date":"2026-12-20","title":"vs X","webPath":"/w"}}],"past":[]}"""
        assertEquals(listOf("k"), ApiJson.decodeFromString(TeamSchedule.serializer(), odd).upcoming.map { it.key })
    }

    @Test fun staffEventPage() {
        val page = ApiJson.decodeFromString(StaffEvent.serializer(), fixture("team-event"))
        assertTrue(page.canAnswer)
        assertTrue(page.players.any { it.waiting })
        assertTrue(page.players.any { it.status == RsvpStatus.Yes && it.answeredBy != null })
        assertTrue(page.assignable.any { it.kind == "staff" })
        assertEquals("During the game · Volunteers · 1 person · Orange slices and water. Nut-free please.", app.benchtalk.android.screens.coach.jobDetail(page.jobs.first(), page.event.type))
    }
}
