package app.benchtalk.android.screens.settings

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Block
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import app.benchtalk.android.api.AccountDeletePlan
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.BlockedPeople
import app.benchtalk.android.api.blocked
import app.benchtalk.android.api.deleteAccount
import app.benchtalk.android.api.deletePlan
import app.benchtalk.android.api.setBlocked
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.screens.family.EmptyCard
import kotlinx.coroutines.launch

/** The people this person has blocked, with Unblock (messages.report-block). */
@Composable
fun BlockedPeopleScreen(app: AppModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    var people by remember { mutableStateOf<List<BlockedPeople.Person>?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf<String?>(null) }
    BackHandler(onBack = onBack)

    suspend fun load() {
        try {
            people = app.call { app.api.blocked() }.blocked
            error = null
        } catch (failure: ApiFailure) {
            error = failure.message
        }
    }
    LaunchedEffect(Unit) { load() }

    SubScreen("Blocked people", onBack) {
        error?.let { ErrorBanner(it) }
        val list = people
        if (list != null && list.isEmpty()) {
            EmptyCard(Icons.Outlined.Block, "Nobody blocked", "Block someone from one of their messages: you stop seeing what they post, and they aren't told.")
        } else if (list != null) {
            Card {
                list.forEachIndexed { index, person ->
                    if (index > 0) HorizontalDivider(color = Palette.line)
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 16.dp, end = 4.dp)) {
                        Text(person.name ?: "Someone", style = BtType.body, color = Palette.ink, modifier = Modifier.weight(1f))
                        TextButton(enabled = busy == null, onClick = {
                            scope.launch {
                                busy = person.id
                                try {
                                    app.call { app.api.setBlocked(person.id, false) }
                                    people = people?.filter { it.id != person.id }
                                    app.blocksChanged()
                                } catch (failure: ApiFailure) {
                                    error = failure.message
                                } finally {
                                    busy = null
                                }
                            }
                        }, modifier = Modifier.testTag("unblock-${person.id}")) { Text(if (busy == person.id) "Unblocking…" else "Unblock") }
                    }
                }
            }
        }
    }
}

/**
 * Delete account (account.delete; both stores require it in the app): what
 * happens, which teams pass to whom, and one confirmation.
 */
@Composable
fun DeleteAccountScreen(app: AppModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    var plan by remember { mutableStateOf<AccountDeletePlan?>(null) }
    var loadError by remember { mutableStateOf<String?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var confirming by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    BackHandler(enabled = !deleting, onBack = onBack)

    LaunchedEffect(Unit) {
        try {
            plan = app.call { app.api.deletePlan() }
        } catch (failure: ApiFailure) {
            loadError = failure.message
        }
    }

    SubScreen("Delete account", onBack) {
        Card {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(16.dp)) {
                Text("Deleting your account", style = BtType.bodyStrong, color = Palette.ink)
                Bullet("Removes your sign-in, your links to teams and kids, and what you posted, commented and liked in team feeds.")
                Bullet("Messages you sent stay in their conversations, from \u201CDeleted account\u201D. Payments and records your team keeps stay too.")
                Bullet("Signs you out everywhere. It happens at once and can't be undone.")
            }
        }
        val teams = plan?.teams.orEmpty()
        if (teams.isNotEmpty()) {
            Card {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(16.dp)) {
                    Text(if (teams.size == 1) "The team you own" else "Teams you own", style = BtType.bodyStrong, color = Palette.ink)
                    teams.forEach { team ->
                        Bullet(team.nextOwner?.let { "${team.name} passes to $it." } ?: "${team.name} is archived, since nobody else is on its staff.")
                    }
                }
            }
        } else if (loadError != null) {
            ErrorBanner("Can't check your teams: $loadError")
        }
        error?.let { ErrorBanner(it) }
        PrimaryButton(
            "Delete my account",
            busy = deleting,
            enabled = plan != null || loadError != null,
            onClick = { confirming = true },
            modifier = Modifier.testTag("deleteMyAccount"),
        )
    }

    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text("Delete your account?") },
            text = { Text("This can't be undone.") },
            confirmButton = {
                TextButton(onClick = {
                    confirming = false
                    scope.launch {
                        deleting = true
                        try {
                            app.call { app.api.deleteAccount() }
                            app.accountDeleted()
                        } catch (failure: ApiFailure) {
                            error = failure.message
                        } finally {
                            deleting = false
                        }
                    }
                }, modifier = Modifier.testTag("confirmDelete")) { Text("Delete my account", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { confirming = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Bullet(text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("•", style = BtType.small, color = Palette.muted)
        Text(text, style = BtType.small, color = Palette.ink, modifier = Modifier.weight(1f))
    }
}
