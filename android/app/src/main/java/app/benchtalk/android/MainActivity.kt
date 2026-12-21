package app.benchtalk.android

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts.RequestPermission
import androidx.lifecycle.lifecycleScope
import app.benchtalk.android.design.BenchTalkTheme
import app.benchtalk.android.screens.Root
import kotlinx.coroutines.launch

/** The app's one activity: edge to edge, always light, Compose from here down. */
class MainActivity : ComponentActivity() {
    private val model get() = (application as BenchTalkApplication).model

    private var shown = false

    // Granted or not, the app starts once it's answered: without it the
    // launch shows Can't reach, with Try again.
    private val localNetwork = registerForActivityResult(RequestPermission()) { granted ->
        if (!shown) show() else if (granted) lifecycleScope.launch { model.refresh() }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) openPush(intent)
        if (needsLocalNetwork() && savedInstanceState == null) localNetwork.launch(LOCAL_NETWORK) else show()
    }

    /** A tapped notification while the app was already open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openPush(intent)
    }

    private fun openPush(intent: Intent?) {
        if (intent?.action != OPEN_PUSH) return
        model.push.open(intent.getStringExtra(PUSH_URL))
    }

    private fun show() {
        shown = true
        setContent {
            BenchTalkTheme { Root(model) }
        }
    }

    /**
     * Debug builds call a dev server on the Mac, which Android 17 counts as the
     * local network, so they ask before the first call rather than after it
     * times out. Release builds never ask (the permission is only in the debug
     * manifest).
     */
    private fun needsLocalNetwork() = BuildConfig.DEBUG && Build.VERSION.SDK_INT >= 37 &&
        checkSelfPermission(LOCAL_NETWORK) != PackageManager.PERMISSION_GRANTED

    companion object {
        private const val LOCAL_NETWORK = "android.permission.ACCESS_LOCAL_NETWORK"

        /** A notification's tap (push/PushService.kt), with its `url` in [PUSH_URL]. */
        const val OPEN_PUSH = "app.benchtalk.android.OPEN_PUSH"
        const val PUSH_URL = "url"
    }
}
