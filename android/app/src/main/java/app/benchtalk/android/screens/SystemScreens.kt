package app.benchtalk.android.screens

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.benchtalk.android.R
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.CenteredMessage
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import kotlinx.coroutines.launch

/** While /config (and /me) load: the launch blue and the bench, as the system splash shows them. */
@Composable
fun LaunchScreen() {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.fillMaxSize().background(Palette.launch).semantics { contentDescription = "BenchTalk is starting" },
    ) {
        Image(painterResource(R.drawable.ic_launcher_foreground), contentDescription = null, modifier = Modifier.size(160.dp))
    }
}

/**
 * This version is below the server's minSupported (/config said
 * update_required, or a call answered 426). Nothing else works until the
 * update, so there's no way past it.
 */
@Composable
fun UpdateRequiredScreen(info: AppModel.UpdateInfo) {
    val context = LocalContext.current
    CenteredMessage(
        icon = Icons.Filled.Info,
        title = "Update BenchTalk",
        message = "This version is too old to keep your team in step. The update takes a minute, and you stay signed in.",
    ) {
        val store = info.storeUrl
        if (store != null) {
            PrimaryButton("Open Google Play", onClick = { openOutside(context, store) })
        } else {
            Text(
                "The update isn't on Google Play yet. Install the newest test build.",
                style = BtType.small,
                color = Palette.muted,
                textAlign = TextAlign.Center,
            )
        }
        Text(
            info.minimum?.let { "You have ${info.current}. The oldest that is still supported is $it." } ?: "You have ${info.current}.",
            style = BtType.small,
            color = Palette.muted,
            textAlign = TextAlign.Center,
        )
    }
}

/** The first /config got no answer. Nobody is signed out for being offline. */
@Composable
fun UnreachableScreen(model: AppModel) {
    val scope = rememberCoroutineScope()
    var trying by remember { mutableStateOf(false) }
    CenteredMessage(
        icon = Icons.Filled.Refresh,
        title = "Can't reach BenchTalk",
        message = "Check your connection, then try again.",
    ) {
        PrimaryButton("Try again", busy = trying, onClick = {
            scope.launch {
                trying = true
                model.refresh()
                trying = false
            }
        })
    }
}
