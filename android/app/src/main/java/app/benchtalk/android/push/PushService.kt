package app.benchtalk.android.push

import android.Manifest
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import app.benchtalk.android.BenchTalkApplication
import app.benchtalk.android.MainActivity
import app.benchtalk.android.R
import app.benchtalk.android.design.Palette
import androidx.compose.ui.graphics.toArgb
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

/**
 * Pushes come as data-only FCM messages (docs/api/v1/README.md, Push), so the
 * app builds every notification itself, in the foreground and the
 * background alike: `title`, `body`, `url` (opened on tap) and `tag` (a newer
 * push with the same tag replaces the older one).
 */
class PushService : FirebaseMessagingService() {
    private val model get() = (application as BenchTalkApplication).model

    override fun onNewToken(token: String) {
        model.pushTokenChanged()
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val title = data["title"]?.takeIf { it.isNotBlank() } ?: "BenchTalk"
        val body = data["body"].orEmpty()
        val tag = data["tag"]?.takeIf { it.isNotBlank() }
        model.push.arrived()

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        val open = Intent(this, MainActivity::class.java)
            .setAction(MainActivity.OPEN_PUSH)
            .putExtra(MainActivity.PUSH_URL, data["url"])
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        // Each notification its own request code, so a tap opens its own url
        val id = (tag ?: message.messageId ?: System.nanoTime().toString()).hashCode()
        val tap = PendingIntent.getActivity(this, id, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(this, Channels.TEAM)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(Palette.primary.toArgb())
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(tap)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        try {
            NotificationManagerCompat.from(this).notify(tag, if (tag != null) 0 else id, notification)
        } catch (_: SecurityException) {
            // Notifications were turned off between the check and here.
        }
    }
}
