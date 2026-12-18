package app.benchtalk.android.api

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * Why a call failed. Branch on [code], never on the message; show [message]
 * as is, since the server writes it for people.
 */
sealed class ApiFailure(message: String) : Exception(message) {
    /** The server answered with `{ error: { code, message } }`. */
    class Server(val error: ApiError) : ApiFailure(error.message)

    /** No answer: offline, timed out, or the server is down. */
    class Offline : ApiFailure("Can't reach BenchTalk. Check your connection and try again.")

    /** An answer the app couldn't read. */
    class Unreadable : ApiFailure(UNREADABLE)

    val code: ApiError.Code? get() = (this as? Server)?.error?.code

    companion object {
        const val UNREADABLE = "Something went wrong. Try again."
    }
}

data class ApiError(
    val status: Int,
    val code: Code,
    val message: String,
    /** Sent with 426 upgrade_required. */
    val storeUrl: String?,
) {
    @Serializable
    enum class Code {
        @SerialName("client_required") ClientRequired,
        @SerialName("bad_request") BadRequest,
        @SerialName("code_invalid") CodeInvalid,

        /** The token is missing, expired or revoked: clear it, go to sign-in. */
        @SerialName("unauthorized") Unauthorized,

        /** Wrong email or password. Also a 401, but keep the token. */
        @SerialName("invalid_credentials") InvalidCredentials,

        /** Signed in, but not allowed here: show the message. */
        @SerialName("forbidden") Forbidden,
        @SerialName("not_found") NotFound,
        @SerialName("method_not_allowed") MethodNotAllowed,

        /** Someone else got there first: show the message and reload. */
        @SerialName("conflict") Conflict,
        @SerialName("upgrade_required") UpgradeRequired,
        @SerialName("too_many_attempts") TooManyAttempts,
        @SerialName("server_error") ServerError,
        Unknown,
    }

    companion object {
        @Serializable
        private data class Envelope(val error: Body) {
            @Serializable
            data class Body(val code: Code = Code.Unknown, val message: String? = null, val storeUrl: String? = null)
        }

        /**
         * Reads an error body. Anything else non-2xx still becomes an error, with
         * a code from the status, so a proxy's HTML error page can't crash a call.
         */
        fun from(status: Int, body: String): ApiError {
            val envelope = runCatching { ApiJson.decodeFromString(Envelope.serializer(), body) }.getOrNull()
            if (envelope != null) {
                return ApiError(status, envelope.error.code, envelope.error.message ?: ApiFailure.UNREADABLE, envelope.error.storeUrl)
            }
            val code = when {
                status == 401 -> Code.Unauthorized
                status == 404 -> Code.NotFound
                status == 426 -> Code.UpgradeRequired
                status >= 500 -> Code.ServerError
                else -> Code.Unknown
            }
            return ApiError(status, code, ApiFailure.UNREADABLE, null)
        }
    }
}
