package app.benchtalk.android.screens.family

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.screens.openWeb
import kotlinx.coroutines.launch

/**
 * Before someone's first post: the terms, and Agree (account.terms; both
 * stores require it for anything people post). `onDone(true)` once agreed.
 */
@Composable
fun TermsDialog(app: AppModel, onDone: (agreed: Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val config by app.config.collectAsStateWithLifecycle()
    var agreeing by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    AlertDialog(
        onDismissRequest = { if (!agreeing) onDone(false) },
        title = { Text("Before you post") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    "BenchTalk is for your team. Be kind, keep it about the team, and don't post anything you wouldn't want the other families to see. Coaches can remove messages, and anyone can report one.",
                    style = BtType.body,
                    color = Palette.ink,
                )
                config?.links?.terms?.let { url ->
                    TextButton(onClick = { openWeb(context, url) }) { Text("Read the terms", style = BtType.bodyStrong) }
                }
                error?.let { ErrorBanner(it) }
            }
        },
        confirmButton = {
            TextButton(
                enabled = !agreeing,
                onClick = {
                    scope.launch {
                        agreeing = true
                        try {
                            app.acceptTerms()
                            onDone(true)
                        } catch (failure: ApiFailure) {
                            error = failure.message
                        } finally {
                            agreeing = false
                        }
                    }
                },
                modifier = Modifier.testTag("agreeTerms"),
            ) { Text(if (agreeing) "Agreeing…" else "Agree and send") }
        },
        dismissButton = { TextButton(onClick = { onDone(false) }, enabled = !agreeing) { Text("Not now") } },
    )
}
