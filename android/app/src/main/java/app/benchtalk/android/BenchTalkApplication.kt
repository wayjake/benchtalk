package app.benchtalk.android

import android.app.Application
import android.os.Build
import android.util.Log
import app.benchtalk.android.api.ApiClient
import app.benchtalk.android.api.ClientInfo
import app.benchtalk.android.api.KeystoreTokenStore
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.PrefsSettings
import app.benchtalk.android.push.FirebasePush

/** Holds the one AppModel for the whole process. */
class BenchTalkApplication : Application() {
    lateinit var model: AppModel
        private set

    override fun onCreate() {
        super.onCreate()
        val tokens = KeystoreTokenStore(this)
        val device = Build.MODEL?.takeIf { it.isNotBlank() } ?: "Android phone"
        val api = ApiClient(ClientInfo.current(), tokens, device, onFailure = { path, failure ->
            if (BuildConfig.DEBUG) Log.w("BenchTalk", "$path failed", failure)
        })
        model = AppModel(api, tokens, PrefsSettings(this), FirebasePush(this))
    }
}
