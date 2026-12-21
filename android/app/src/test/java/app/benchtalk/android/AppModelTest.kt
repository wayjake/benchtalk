package app.benchtalk.android

import app.benchtalk.android.api.ApiClient
import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.ClientInfo
import app.benchtalk.android.api.MemoryTokenStore
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.AppModel.Phase
import app.benchtalk.android.app.MemorySettings
import app.benchtalk.android.app.PushPlatform
import kotlinx.coroutines.test.runTest
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File

/** What the app does with each answer: the one place 401, 426 and offline are handled. */
class AppModelTest {
    private val server = MockWebServer()
    private val tokens = MemoryTokenStore()
    private val settings = MemorySettings()
    private val routes = mutableMapOf<String, MockResponse>()
    private val seen = mutableListOf<RecordedRequest>()
    private val fixtures = File(System.getProperty("fixtures")!!)

    private fun fixture(name: String) = File(fixtures, "$name.json").readText()
    private fun ok(name: String) = MockResponse.Builder().code(200).body(fixture(name)).build()
    private fun status(code: Int, body: String = "") = MockResponse.Builder().code(code).body(body).build()
    private fun error(code: Int, errorCode: String) =
        status(code, """{"error":{"code":"$errorCode","message":"Server says $errorCode"}}""")

    private lateinit var model: AppModel

    @Before fun setUp() {
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                seen += request
                val path = request.url.encodedPath.removePrefix("/api/v1/")
                return routes[path] ?: status(404)
            }
        }
        server.start()
        model = modelFor(server.url("/").toString())
        routes["config"] = ok("config")
        routes["me"] = ok("me-staff")
        routes["auth/password"] = ok("auth-token")
        routes["auth/logout"] = status(204)
    }

    @After fun tearDown() {
        server.close()
    }

    private fun modelFor(base: String, push: PushPlatform = PushPlatform.None): AppModel {
        val client = ClientInfo(version = "0.1.0", build = "1", apiBase = base.trimEnd('/'))
        return AppModel(ApiClient(client, tokens, "Pixel 10"), tokens, settings, push)
    }

    /** A phone with Firebase set up, whose notifications can be switched on and off. */
    private class FakePush(var on: Boolean, val configuredHere: Boolean = true) : PushPlatform {
        override val configured get() = configuredHere
        override fun enabled() = on
        override suspend fun token() = "fcm_token_0123456789abcdef"
    }

    private fun pushCalls() = seen.filter { it.url.encodedPath.endsWith("/push/device") }.map { it.method }

    @Test fun signedOutWithoutAToken() = runTest {
        model.refresh()
        assertEquals(Phase.SignedOut, model.phase.value)
    }

    @Test fun everyCallNamesTheAppAndCarriesTheToken() = runTest {
        tokens.save("bt1_token")
        model.refresh()
        assertTrue(model.phase.value is Phase.SignedIn)
        assertTrue(seen.all { it.headers["BenchTalk-Client"] == "android/0.1.0 (1)" })
        assertEquals("Bearer bt1_token", seen.single { it.url.encodedPath.endsWith("/me") }.headers["Authorization"])
        assertNull(seen.single { it.url.encodedPath.endsWith("/config") }.headers["Authorization"])
    }

    @Test fun unauthorizedSignsOutAndForgetsTheToken() = runTest {
        tokens.save("bt1_revoked")
        routes["me"] = error(401, "unauthorized")
        model.refresh()
        assertEquals(Phase.SignedOut, model.phase.value)
        assertNull(tokens.read())
    }

    @Test fun wrongPasswordDoesntSignAnyoneOut() = runTest {
        tokens.save("bt1_token")
        model.refresh()
        routes["auth/password"] = error(401, "invalid_credentials")
        val failure = runCatching { model.signIn("sam@example.com", "nope") }.exceptionOrNull() as ApiFailure
        assertEquals(ApiError.Code.InvalidCredentials, failure.code)
        assertEquals("Server says invalid_credentials", failure.message)
        assertTrue(model.phase.value is Phase.SignedIn)
        assertEquals("bt1_token", tokens.read())
    }

    @Test fun tooOldFromConfigShowsTheUpdateScreen() = runTest {
        routes["config"] = status(200, fixture("config").replace("\"status\": \"ok\"", "\"status\": \"update_required\""))
        model.refresh()
        val phase = model.phase.value as Phase.UpdateRequired
        assertEquals("0.1.0", phase.info.current)
        assertEquals("0.1.0", phase.info.minimum)
    }

    @Test fun tooOldFromAnyCallShowsTheUpdateScreen() = runTest {
        tokens.save("bt1_token")
        routes["me"] = status(426, fixture("error-upgrade-required"))
        model.refresh()
        assertTrue(model.phase.value is Phase.UpdateRequired)
        assertEquals("bt1_token", tokens.read())
    }

    @Test fun offlineAtLaunchKeepsTheToken() = runTest {
        tokens.save("bt1_token")
        server.close()
        model.refresh()
        assertEquals(Phase.Unreachable, model.phase.value)
        assertEquals("bt1_token", tokens.read())
    }

    @Test fun offlineLaterKeepsWhatsOnScreen() = runTest {
        tokens.save("bt1_token")
        model.refresh()
        server.close()
        model.refresh()
        assertTrue(model.phase.value is Phase.SignedIn)
    }

    @Test fun signedInEvenIfMeFailsRightAfter() = runTest {
        model.refresh()
        routes["me"] = status(503, "<html>down</html>")
        model.signIn("coach@demo.benchtalk.app", "Testing123")
        // The token is kept (the code or password worked): the retry screen loads /me.
        assertEquals(Phase.Unreachable, model.phase.value)
        assertTrue(tokens.read()!!.startsWith("bt1_"))
        assertEquals("coach@demo.benchtalk.app", model.lastEmail)
    }

    @Test fun signOutWorksOffline() = runTest {
        tokens.save("bt1_token")
        model.refresh()
        server.close()
        model.signOut()
        assertEquals(Phase.SignedOut, model.phase.value)
        assertNull(tokens.read())
    }

    @Test fun anAnswerTheAppCantReadIsNotAnError() = runTest {
        tokens.save("bt1_token")
        routes["me"] = status(200, "not json")
        model.refresh()
        assertEquals(Phase.Unreachable, model.phase.value)
        assertEquals("bt1_token", tokens.read())
    }

    // Push and terms

    @Test fun allowedNotificationsSendTheTokenAndTurningThemOffTakesItBack() = runTest {
        val push = FakePush(on = true)
        model = modelFor(server.url("/").toString(), push)
        routes["push/device"] = status(204)
        tokens.save("bt1_token")
        model.refresh()
        assertEquals(listOf("PUT"), pushCalls())
        assertTrue(seen.last { it.url.encodedPath.endsWith("/push/device") }.body!!.utf8().contains("fcm_token_0123456789abcdef"))

        push.on = false
        model.refreshPush()
        assertEquals(listOf("PUT", "DELETE"), pushCalls())
        // Nothing left to take back
        model.refreshPush()
        assertEquals(listOf("PUT", "DELETE"), pushCalls())
    }

    @Test fun withoutFirebaseNothingIsSentOrAsked() = runTest {
        model = modelFor(server.url("/").toString(), FakePush(on = true, configuredHere = false))
        tokens.save("bt1_token")
        model.refresh()
        model.askForPushIfNew()
        assertEquals(emptyList<String>(), pushCalls())
        assertFalse(model.push.asking.value)
    }

    @Test fun theAppAsksForNotificationsOnce() = runTest {
        model = modelFor(server.url("/").toString(), FakePush(on = false))
        tokens.save("bt1_token")
        model.refresh()
        model.askForPushIfNew()
        assertTrue(model.push.asking.value)
        model.push.asking.value = false
        model.askForPushIfNew()
        assertFalse(model.push.asking.value)
    }

    private fun meWithTerms(accepted: Boolean) =
        MockResponse.Builder().code(200)
            .body(fixture("me-family").trim().removeSuffix("}") + ""","terms":{"version":"2026-12-07","accepted":$accepted}}""")
            .build()

    @Test fun agreeingToTheTermsSendsTheVersionAndStopsAsking() = runTest {
        tokens.save("bt1_token")
        routes["me"] = meWithTerms(accepted = false)
        model.refresh()
        assertTrue(model.needsTerms)

        routes["terms"] = status(204)
        routes["me"] = meWithTerms(accepted = true)
        model.acceptTerms()
        val sent = seen.single { it.url.encodedPath.endsWith("/terms") }
        assertEquals("POST", sent.method)
        assertTrue(sent.body!!.utf8().contains("2026-12-07"))
        assertFalse(model.needsTerms)
    }
}
