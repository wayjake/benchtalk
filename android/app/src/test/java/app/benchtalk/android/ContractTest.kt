package app.benchtalk.android

import app.benchtalk.android.api.ApiError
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
    )

    /**
     * Fixtures for screens the Android app doesn't have yet. Each loop moves its
     * fixtures from here into [decoders]; a fixture the iOS side adds lands here
     * until Android reads it, so their loops never break this test.
     */
    private val notModelledYet = setOf(
        "account", "account-delete-plan", "announcement-compose", "announcement-tracker", "blocks",
        "channel-people", "channel-people-staff", "conversation-messages", "conversation-messages-staff",
        "conversation-opened", "conversation-replies", "family-conversations", "family-finances",
        "family-household", "family-people", "family-schedule", "family-tasks", "feed", "feed-post",
        "feed-uploads", "group-people", "invite", "invite-accepted", "job-spot-taken", "message-acknowledged",
        "message-reacted", "message-sent", "push-test", "report-created", "rsvp-saved", "team-announcements",
        "team-channels", "team-conversations", "team-emails-to-sort", "team-event", "team-event-remind",
        "team-event-reminded", "team-families", "team-families-invite", "team-family", "team-family-household",
        "team-family-household-new", "team-family-household-saved", "team-family-notes", "team-finances", "team-finances-member", "team-game-form", "team-game-form-new", "team-home", "team-lineup",
        "team-player-form", "team-player-form-new", "team-player-photo", "team-player-saved",
        "team-practice-form", "team-practice-form-new", "team-reports", "team-roster", "team-schedule", "team-task",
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
}
