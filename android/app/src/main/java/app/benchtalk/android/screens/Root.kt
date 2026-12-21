package app.benchtalk.android.screens

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.AppModel.Phase
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.app.Side
import app.benchtalk.android.screens.coach.CoachHome
import app.benchtalk.android.screens.family.FamilyHome
import androidx.compose.runtime.key

/** The one AppModel, for the few views deep in a screen that need it (links to the web). */
val LocalAppModel = staticCompositionLocalOf<AppModel> { error("No AppModel") }

/** Which screen shows: the AppModel's phase decides, as on iOS. */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun Root(model: AppModel) {
    val phase by model.phase.collectAsStateWithLifecycle()
    val launched by model.launched.collectAsStateWithLifecycle()
    val notice by model.notice.collectAsStateWithLifecycle()
    val sideChanges by model.sideChanges.collectAsStateWithLifecycle()
    val lifecycle = LocalLifecycleOwner.current.lifecycle

    // On launch, then /config and /me again each time the app comes back to the foreground.
    LaunchedEffect(Unit) {
        model.start()
        var first = true
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            if (first) first = false else model.refresh()
        }
    }

    CompositionLocalProvider(LocalAppModel provides model) {
        // Test tags double as resource ids, so UI Automator and Play's pre-launch report find them.
        AnimatedContent(
            targetState = if (launched) phase else Phase.Launching,
            contentKey = { it::class },
            transitionSpec = { fadeIn() togetherWith fadeOut() },
            label = "phase",
            modifier = Modifier.semantics { testTagsAsResourceId = true },
        ) { shown ->
            when (shown) {
                Phase.Launching -> LaunchScreen()
                Phase.Unreachable -> UnreachableScreen(model)
                is Phase.UpdateRequired -> UpdateRequiredScreen(shown.info)
                Phase.SignedOut -> SignedOutFlow(model)
                is Phase.SignedIn -> {
                    // Read so a switch of side or team shows the other one
                    @Suppress("UNUSED_VARIABLE") val switched = sideChanges
                    val me = shown.me
                    val team = model.staffTeam(me)
                    when {
                        me.isEmpty -> NothingYetScreen(model, me)
                        model.side(me) == Side.Family && model.isOn(FeatureId.ScheduleFamily) -> FamilyHome(model, me)
                        team != null && model.isOn(FeatureId.ScheduleOverview) -> key(team.id) { CoachHome(model, me, team) }
                        // A family whose side is off, or staff while the coach side is off
                        else -> HomeScreen(model, me)
                    }
                }
            }
        }
    }

    notice?.let { text ->
        AlertDialog(
            onDismissRequest = { model.notice.value = null },
            confirmButton = { TextButton(onClick = { model.notice.value = null }) { Text("OK") } },
            text = { Text(text) },
        )
    }
}
