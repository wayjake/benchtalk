package app.benchtalk.android.app

import android.content.Context
import androidx.core.content.edit

/** What the app remembers between launches, besides the token. */
interface Settings {
    /** The email last signed in with, to fill in Sign in next time */
    var lastEmail: String?
    /** Whether the first-run welcome has been seen */
    var seenWelcome: Boolean
    /** When this device's token runs out (ISO 8601), for the Connection card */
    var tokenExpires: String?
    /** The side picked last by someone on both (Decision 3) */
    var lastSide: String?
    /** The team or kid picked last (Pick.raw) */
    var lastPick: String?
    /** The app's own notifications ask has been shown (once, ever) */
    var pushAsked: Boolean
    /** The FCM token last sent to the server, to take back if notifications are turned off */
    var pushToken: String?
}

class PrefsSettings(context: Context) : Settings {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    private fun string(key: String) = prefs.getString(key, null)
    private fun set(key: String, value: String?) {
        prefs.edit { if (value == null) remove(key) else putString(key, value) }
    }

    override var lastEmail: String?
        get() = string("lastEmail")
        set(value) = set("lastEmail", value)
    override var seenWelcome: Boolean
        get() = prefs.getBoolean("seenWelcome", false)
        set(value) = prefs.edit { putBoolean("seenWelcome", value) }
    override var tokenExpires: String?
        get() = string("tokenExpires")
        set(value) = set("tokenExpires", value)
    override var lastSide: String?
        get() = string("lastSide")
        set(value) = set("lastSide", value)
    override var lastPick: String?
        get() = string("lastPick")
        set(value) = set("lastPick", value)
    override var pushAsked: Boolean
        get() = prefs.getBoolean("pushAsked", false)
        set(value) = prefs.edit { putBoolean("pushAsked", value) }
    override var pushToken: String?
        get() = string("pushToken")
        set(value) = set("pushToken", value)
}

/** For tests. */
class MemorySettings : Settings {
    override var lastEmail: String? = null
    override var seenWelcome: Boolean = false
    override var tokenExpires: String? = null
    override var lastSide: String? = null
    override var lastPick: String? = null
    override var pushAsked: Boolean = false
    override var pushToken: String? = null
}
