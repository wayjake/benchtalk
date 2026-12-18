package app.benchtalk.android.app

import app.benchtalk.android.api.ApiClient
import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.AppConfig
import app.benchtalk.android.api.AuthToken
import app.benchtalk.android.api.ClientInfo
import app.benchtalk.android.api.ClientStatus
import app.benchtalk.android.api.EmailCodeSent
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Me
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.TokenStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import java.time.Instant

/**
 * What the app shows, and the one place that decides it. Every API call goes
 * through [call], so a 401 `unauthorized` or a 426 from any of them signs out
 * or shows the update screen the same way. The iOS app's AppModel, in Kotlin.
 */
class AppModel(
    val api: ApiClient,
    private val tokens: TokenStore,
    private val settings: Settings,
) {
    sealed interface Phase {
        /** The launch screen, until /config (and /me, with a token) answer. */
        data object Launching : Phase

        /** The first /config got no answer. Never signs anyone out. */
        data object Unreachable : Phase
        data class UpdateRequired(val info: UpdateInfo) : Phase
        data object SignedOut : Phase
        data class SignedIn(val me: Me) : Phase
    }

    data class UpdateInfo(val current: String, val minimum: String?, val storeUrl: String?)

    private val _phase = MutableStateFlow<Phase>(Phase.Launching)
    val phase: StateFlow<Phase> = _phase.asStateFlow()

    private val _config = MutableStateFlow<AppConfig?>(null)
    val config: StateFlow<AppConfig?> = _config.asStateFlow()

    /** False while the launch screen shows: until the first answers, and at least 0.6 s. */
    private val _launched = MutableStateFlow(false)
    val launched: StateFlow<Boolean> = _launched.asStateFlow()

    /** A one-time message shown over whatever comes next. */
    val notice = MutableStateFlow<String?>(null)

    private val refreshing = Mutex()

    val client: ClientInfo get() = api.client

    fun isOn(feature: FeatureId) = _config.value?.isOn(feature) == true

    /** A newer version is out, but this one still works. */
    val updateAvailable: Boolean get() = _config.value?.client?.status == ClientStatus.UpdateAvailable

    val tokenExpires: Instant? get() = settings.tokenExpires?.let { runCatching { Instant.parse(it) }.getOrNull() }

    // Launch and foreground

    suspend fun start() {
        val shown = System.nanoTime()
        refresh()
        val left = 600 - (System.nanoTime() - shown) / 1_000_000
        if (left > 0) delay(left)
        _launched.value = true
    }

    /**
     * On launch and whenever the app comes back to the foreground: /config,
     * then /me if signed in. A failure to connect keeps what's on screen.
     */
    suspend fun refresh() {
        if (!refreshing.tryLock()) return
        try {
            val config = try {
                api.config()
            } catch (failure: ApiFailure) {
                if (!handle(failure)) showUnreachableIfNothingShown()
                return
            }
            _config.value = config
            if (config.client.status == ClientStatus.UpdateRequired) {
                _phase.value = Phase.UpdateRequired(UpdateInfo(client.version, config.client.minSupported, config.client.storeUrl))
                return
            }
            if (_phase.value is Phase.UpdateRequired) _phase.value = Phase.Launching

            if (tokens.read() == null) {
                _phase.value = Phase.SignedOut
                return
            }
            try {
                _phase.value = Phase.SignedIn(api.me())
            } catch (failure: ApiFailure) {
                if (!handle(failure)) showUnreachableIfNothingShown()
            }
        } finally {
            refreshing.unlock()
        }
    }

    private fun showUnreachableIfNothingShown() {
        val now = _phase.value
        if (now == Phase.Launching || now == Phase.Unreachable) _phase.value = Phase.Unreachable
    }

    /**
     * The failures that change what the app shows, wherever they come from.
     * Returns true when it handled one. `invalid_credentials` is a 401 too,
     * and must not sign anyone out.
     */
    fun handle(failure: ApiFailure): Boolean {
        val error = (failure as? ApiFailure.Server)?.error ?: return false
        return when (error.code) {
            ApiError.Code.Unauthorized -> {
                forgetToken()
                _phase.value = Phase.SignedOut
                true
            }
            ApiError.Code.UpgradeRequired -> {
                val policy = _config.value?.client
                _phase.value = Phase.UpdateRequired(UpdateInfo(client.version, policy?.minSupported, error.storeUrl ?: policy?.storeUrl))
                true
            }
            else -> false
        }
    }

    /**
     * Runs a call; hands sign-out and update failures to [handle] and throws
     * every failure on, so the screen can show its message too. Screens make
     * every API call through this.
     */
    suspend fun <T> call(work: suspend () -> T): T = try {
        work()
    } catch (failure: ApiFailure) {
        handle(failure)
        throw failure
    }

    // Sign in and out

    suspend fun signIn(email: String, password: String) = finishSignIn(call { api.signIn(email, password) })

    suspend fun sendEmailCode(email: String): EmailCodeSent = call { api.sendEmailCode(email) }

    suspend fun verifyEmailCode(email: String, code: String) = finishSignIn(call { api.verifyEmailCode(email, code) })

    private suspend fun finishSignIn(token: AuthToken) {
        tokens.save(token.token)
        settings.tokenExpires = token.expiresAt
        settings.lastEmail = token.user.email
        // Signed in from here on, even if /me doesn't answer: the code is spent,
        // so show the retry screen (which loads /me) rather than the form.
        try {
            _phase.value = Phase.SignedIn(api.me())
        } catch (failure: ApiFailure) {
            if (!handle(failure)) _phase.value = Phase.Unreachable
        }
    }

    /**
     * Revokes this device's token on the server, then forgets it here whatever
     * the server said: signing out must work offline too.
     */
    suspend fun signOut() {
        runCatching { api.signOut() }
        forgetToken()
        _phase.value = Phase.SignedOut
    }

    /** Reloads /me in place, after a change it shows. */
    suspend fun reloadMe() {
        if (_phase.value !is Phase.SignedIn) return
        runCatching { call { api.me() } }.onSuccess { _phase.value = Phase.SignedIn(it) }
    }

    private fun forgetToken() {
        tokens.clear()
        settings.tokenExpires = null
        settings.lastPick = null
        settings.lastSide = null
    }

    // Remembered between launches

    val lastEmail: String get() = settings.lastEmail.orEmpty()

    var hasSeenWelcome: Boolean
        get() = settings.seenWelcome
        set(value) {
            settings.seenWelcome = value
        }

    /** Someone on both sides can switch only while the family side and the switch are both on. */
    val canSwitchSides: Boolean get() = isOn(FeatureId.ScheduleFamily) && isOn(FeatureId.AccountSides)

    /** Which side shows for someone who is both staff and family (Decision 3: the app remembers it). */
    fun side(me: Me): Side = when {
        me.family.isEmpty() -> Side.Staff
        me.staff.isEmpty() -> Side.Family
        canSwitchSides -> settings.lastSide?.let { runCatching { Side.valueOf(it) }.getOrNull() } ?: Side.Family
        else -> Side.Family
    }

    fun show(side: Side) {
        settings.lastSide = side.name
    }

    /** The team the coach side opens on: the one picked last while it's still in /me, otherwise the first. */
    fun staffTeam(me: Me): StaffTeam? {
        val pick = lastPick
        if (pick is Pick.Staff) me.staff.firstOrNull { it.code == pick.teamCode }?.let { return it }
        return me.staff.firstOrNull()
    }

    var lastPick: Pick?
        get() = settings.lastPick?.let(Pick::parse)
        set(value) {
            settings.lastPick = value?.raw
        }
}

enum class Side { Staff, Family }

/** Coaching a team, or a family's kid on one. The side follows from /me, never from a role. */
sealed interface Pick {
    val raw: String

    data class Staff(val teamCode: String) : Pick {
        override val raw get() = "staff:$teamCode"
    }

    data class Family(val playerId: String, val teamCode: String) : Pick {
        override val raw get() = "family:$playerId:$teamCode"
    }

    companion object {
        fun parse(raw: String): Pick? {
            val parts = raw.split(":")
            return when {
                parts.size == 2 && parts[0] == "staff" -> Staff(parts[1])
                parts.size == 3 && parts[0] == "family" -> Family(parts[1], parts[2])
                else -> null
            }
        }
    }
}
