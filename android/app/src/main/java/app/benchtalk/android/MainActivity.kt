package app.benchtalk.android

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

    private val localNetwork = registerForActivityResult(RequestPermission()) { granted ->
        if (granted) lifecycleScope.launch { model.refresh() }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        askForTheDevServer()
        setContent {
            BenchTalkTheme { Root(model) }
        }
    }

    /**
     * Debug builds call a dev server on the Mac, which Android 17 counts as the
     * local network: ask once, then load again. Release builds never ask
     * (the permission is only in the debug manifest).
     */
    private fun askForTheDevServer() {
        if (!BuildConfig.DEBUG || Build.VERSION.SDK_INT < 37) return
        if (checkSelfPermission(LOCAL_NETWORK) == PackageManager.PERMISSION_GRANTED) return
        localNetwork.launch(LOCAL_NETWORK)
    }

    private companion object {
        const val LOCAL_NETWORK = "android.permission.ACCESS_LOCAL_NETWORK"
    }
}
