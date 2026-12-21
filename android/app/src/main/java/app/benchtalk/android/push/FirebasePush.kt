package app.benchtalk.android.push

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationManagerCompat
import app.benchtalk.android.BuildConfig
import app.benchtalk.android.app.PushPlatform
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

/**
 * Push through Firebase Cloud Messaging. The project comes from BuildConfig
 * (app/build.gradle.kts reads google-services.json), so a build without it
 * has push off rather than failing to start.
 */
class FirebasePush(private val context: Context) : PushPlatform {
    override val configured: Boolean = BuildConfig.FIREBASE_APP_ID.isNotEmpty()

    init {
        if (configured && FirebaseApp.getApps(context).isEmpty()) {
            val options = FirebaseOptions.Builder()
                .setApplicationId(BuildConfig.FIREBASE_APP_ID)
                .setApiKey(BuildConfig.FIREBASE_API_KEY)
                .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
                .setGcmSenderId(BuildConfig.FIREBASE_SENDER_ID)
                .build()
            FirebaseApp.initializeApp(context, options)
        }
        Channels.create(context)
    }

    override fun enabled(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    override suspend fun token(): String? {
        if (!configured) return null
        return suspendCancellableCoroutine { done ->
            FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                done.resume(if (task.isSuccessful) task.result else null)
            }
        }
    }
}

/** One channel for everything, for now: the server decides which kinds a person gets (Settings). */
object Channels {
    const val TEAM = "team"

    fun create(context: Context) {
        val channel = NotificationChannel(TEAM, "Team updates", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Schedule changes, messages and what the coaches need from you"
        }
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
