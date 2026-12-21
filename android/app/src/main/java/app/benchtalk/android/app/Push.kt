package app.benchtalk.android.app

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.UUID

/**
 * What push needs from Android, behind an interface so AppModel stays plain
 * Kotlin and testable: Firebase's token and whether notifications show.
 * [FirebasePush] is the real one (BenchTalkApplication).
 */
interface PushPlatform {
    /** False when the build has no Firebase project (no google-services.json): push is off. */
    val configured: Boolean

    /** Notifications can show: allowed on Android 13+, and not switched off for the app. */
    fun enabled(): Boolean

    /** This install's FCM token, or null when Firebase can't give one now. */
    suspend fun token(): String?

    object None : PushPlatform {
        override val configured = false
        override fun enabled() = false
        override suspend fun token(): String? = null
    }
}

/**
 * Push on the app's side, the iOS PushCenter's job: the app's own ask before
 * Android's, the notification that was tapped, and the count of pushes that
 * arrived while the app was open (so badges reload).
 */
class PushCenter {
    /** The app's own sheet is up (NotifyAsk). */
    val asking = MutableStateFlow(false)

    /** A tapped notification, until the screen it names has opened. */
    val pending = MutableStateFlow<PushRoute?>(null)

    private val _arrivals = MutableStateFlow(0)
    val arrivals: StateFlow<Int> = _arrivals.asStateFlow()

    fun arrived() {
        _arrivals.value += 1
    }

    /** A notification was tapped: its `url`, as the server sent it. */
    fun open(url: String?) {
        pending.value = PushRoute.parse(url)
    }
}

/**
 * Where tapping a notification leads. Every push carries the same `url` the
 * web push opens (a path like "/family/messages/<id>"); the family pages the
 * app has become screens, and anything else opens on the web. The iOS
 * PushRoute, in Kotlin.
 */
sealed interface PushRoute {
    data object Schedule : PushRoute

    /** The Messages tab, opened on a conversation (and a reply thread in it) when named. */
    data class Messages(val conversationId: String?, val replyTo: String?) : PushRoute
    data class Feed(val postId: String?) : PushRoute
    data object Todo : PushRoute
    data object Finances : PushRoute

    /**
     * A coach page, "/dashboard/team/<code>/…": the coach side opens what it
     * has as a screen, and the rest on the web. `rest` is what follows the code.
     */
    data class Coach(val teamCode: String, val rest: List<String>, val url: String) : PushRoute {
        /** "/rsvps/<type>/<id>": the event page */
        val event: Pair<String, String>?
            get() = if (rest.size == 3 && rest[0] == "rsvps" && rest[1] in setOf("game", "practice") && isId(rest[2])) rest[1] to rest[2] else null
    }

    /** A page the app doesn't have: open it in the browser. */
    data class Web(val path: String) : PushRoute

    companion object {
        /** Only same-site paths are trusted; a full URL (or nothing) opens the schedule. */
        fun parse(url: String?): PushRoute {
            if (url == null || !url.startsWith("/") || url.startsWith("//")) return Schedule
            val path = url.substringBefore('#').substringBefore('?')
            val query = url.substringBefore('#').substringAfter('?', "")
            val thread = query.split('&').firstOrNull { it.startsWith("thread=") }?.substringAfter('=')?.takeIf { it.isNotEmpty() }
            val segments = path.split('/').filter { it.isNotEmpty() }
            if (segments.size >= 3 && segments[0] == "dashboard" && segments[1] == "team") return Coach(segments[2], segments.drop(3), url)
            if (segments.firstOrNull() != "family") return Web(url)
            val rest = segments.drop(1)
            val page = rest.firstOrNull() ?: ""
            val id = if (rest.size == 2 && isId(rest[1])) rest[1] else null
            return when {
                rest.isEmpty() -> Schedule
                page == "messages" && rest.size == 1 -> Messages(null, null)
                page == "messages" && id != null -> Messages(id, thread?.takeIf(::isId))
                page == "feed" && rest.size == 1 -> Feed(null)
                page == "feed" && id != null -> Feed(id)
                page == "todo" && rest.size == 1 -> Todo
                page == "finances" && rest.size == 1 -> Finances
                else -> Web(url)
            }
        }

        /** Ids are UUIDs (docs/api/v1/README.md); "new" and other words aren't. */
        internal fun isId(text: String) = runCatching { UUID.fromString(text) }.isSuccess && text.length == 36
    }
}
