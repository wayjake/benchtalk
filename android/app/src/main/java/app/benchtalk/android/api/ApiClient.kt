package app.benchtalk.android.api

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Calls /api/v1. Every request names the app (`BenchTalk-Client`) and, when
 * signed in, carries the device's token. Contract: docs/api/v1/README.md.
 *
 * The client doesn't decide what a failure means for the app (sign out, the
 * update screen): it throws [ApiFailure], and AppModel decides, so a 401 or 426
 * from any call lands in one place.
 */
class ApiClient(
    val client: ClientInfo,
    private val tokens: TokenStore,
    /** Sent with sign-in, so the server can name this device's session */
    private val deviceName: String,
    private val http: OkHttpClient = defaultHttp,
    /** Told about every failed call; Debug builds log them (BenchTalkApplication). */
    private val onFailure: (path: String, failure: Throwable) -> Unit = { _, _ -> },
) {
    // Phase 0: launch and sign-in

    suspend fun config(): AppConfig = send("config", AppConfig.serializer())

    suspend fun signIn(email: String, password: String): AuthToken = send(
        "auth/password",
        AuthToken.serializer(),
        method = "POST",
        body = buildJsonObject {
            put("email", email)
            put("password", password)
            put("deviceName", deviceName)
        },
    )

    suspend fun sendEmailCode(email: String): EmailCodeSent = send(
        "auth/email-code",
        EmailCodeSent.serializer(),
        method = "POST",
        body = buildJsonObject { put("email", email) },
    )

    suspend fun verifyEmailCode(email: String, code: String): AuthToken = send(
        "auth/email-code/verify",
        AuthToken.serializer(),
        method = "POST",
        body = buildJsonObject {
            put("email", email)
            put("code", code)
            put("deviceName", deviceName)
        },
    )

    /** Revokes this device's token only. */
    suspend fun signOut() {
        send<Unit>("auth/logout", null, method = "POST", body = JsonObject(emptyMap()), signedIn = true)
    }

    suspend fun me(): Me = send("me", Me.serializer(), signedIn = true)

    // Sending

    private suspend fun <T> send(
        path: String,
        answer: DeserializationStrategy<T>?,
        method: String = "GET",
        body: JsonObject? = null,
        signedIn: Boolean = false,
    ): T = withContext(Dispatchers.IO) {
        val request = Request.Builder()
            .url("${client.apiBase}/api/v1/$path")
            .header("BenchTalk-Client", client.header)
            .header("Accept", "application/json")
            .apply {
                if (signedIn) tokens.read()?.let { header("Authorization", "Bearer $it") }
                method(method, body?.let { ApiJson.encodeToString(JsonObject.serializer(), it).toRequestBody(JSON) })
            }
            .build()

        val (status, text) = try {
            http.newCall(request).execute().use { it.code to it.body.string() }
        } catch (e: IOException) {
            onFailure(path, e)
            throw ApiFailure.Offline()
        }
        if (status !in 200..299) throw ApiFailure.Server(ApiError.from(status, text)).also { onFailure(path, it) }
        @Suppress("UNCHECKED_CAST")
        if (answer == null) return@withContext Unit as T
        try {
            ApiJson.decodeFromString(answer, text)
        } catch (e: IllegalArgumentException) {
            onFailure(path, e)
            throw ApiFailure.Unreadable()
        }
    }

    companion object {
        private val JSON = "application/json".toMediaType()

        /**
         * Never follows redirects: the API must not be reached through one (the
         * bare domain redirects to www), and a redirect would drop the token.
         */
        val defaultHttp: OkHttpClient = OkHttpClient.Builder()
            .followRedirects(false)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .build()
    }
}
