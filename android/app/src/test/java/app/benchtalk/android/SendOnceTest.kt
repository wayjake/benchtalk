package app.benchtalk.android

import app.benchtalk.android.api.ApiClient
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.ClientInfo
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.MemoryTokenStore
import app.benchtalk.android.api.sendEventReminder
import kotlinx.coroutines.test.runTest
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.SocketEffect
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * A send that messages people goes once, even when the connection drops
 * before the answer. OkHttp quietly sends a request again when a connection
 * it reused fails, which is right for a read and wrong for a reminder.
 */
class SendOnceTest {
    private val server = MockWebServer()
    private val tokens = MemoryTokenStore()
    private lateinit var api: ApiClient

    @Before fun setUp() {
        server.start()
        tokens.save("bt1_token")
        api = ApiClient(ClientInfo(version = "0.4.0", build = "4", apiBase = server.url("/").toString().trimEnd('/')), tokens, "Pixel 10")
    }

    @After fun tearDown() {
        server.close()
    }

    /** One answered call, so the next one goes over a reused connection; then the server takes a request and drops it. */
    private suspend fun dropOnReusedConnection() {
        server.enqueue(MockResponse.Builder().code(200).body("{}").build())
        server.enqueue(MockResponse.Builder().onResponseStart(SocketEffect.ShutdownConnection).build())
        server.enqueue(MockResponse.Builder().code(200).body("""{"messaged":3,"failed":0,"message":"Messaged 3 families."}""").build())
        api.send<Unit>("warm", null, signedIn = true)
    }

    @Test fun aReminderIsNeverSentTwice() = runTest {
        dropOnReusedConnection()
        val failure = runCatching {
            api.sendEventReminder("team", EventType.Game, "game", "Subject", "Body", push = true, email = false, families = listOf("a@example.com"))
        }.exceptionOrNull()

        assertTrue("A dropped send fails rather than going again, got $failure", failure is ApiFailure)
        assertEquals("The warm-up and the reminder, once", 2, server.requestCount)
    }

    /** Why `once` exists: an ordinary call is sent again after the same drop. */
    @Test fun anOrdinaryCallIsRetried() = runTest {
        dropOnReusedConnection()
        runCatching { api.send<Unit>("ordinary", null, method = "POST", signedIn = true) }
        assertEquals(3, server.requestCount)
    }
}
