package app.benchtalk.android.screens.settings

import android.content.Intent
import android.provider.Settings as AndroidSettings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts.RequestPermission
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import app.benchtalk.android.api.Account
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.NotificationChannel
import app.benchtalk.android.api.NotificationSetting
import app.benchtalk.android.api.account
import app.benchtalk.android.api.resetCalendar
import app.benchtalk.android.api.setNotification
import app.benchtalk.android.api.updateName
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.ScreenGround
import app.benchtalk.android.design.fieldFrame
import app.benchtalk.android.screens.family.LoadFailed
import app.benchtalk.android.screens.openOutside
import app.benchtalk.android.screens.openWeb
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/** Settings' data: GET /account and its changes. */
class SettingsModel(private val app: AppModel) {
    val account = MutableStateFlow<Account?>(null)
    val household = HouseholdModel(app)
    val loadError = MutableStateFlow<String?>(null)
    val actionError = MutableStateFlow<String?>(null)

    /** Kinds with a switch change on its way */
    val busy = MutableStateFlow<Set<String>>(emptySet())

    suspend fun load() {
        try {
            account.value = app.call { app.api.account() }
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (account.value == null) loadError.value = failure.message
        }
    }

    suspend fun saveName(name: String): Boolean = try {
        account.value = app.call { app.api.updateName(name.trim()) }
        app.reloadMe()
        true
    } catch (failure: ApiFailure) {
        actionError.value = failure.message
        false
    }

    suspend fun set(setting: NotificationSetting, channel: NotificationChannel, on: Boolean) {
        val key = "${setting.kind}:${channel.wire}"
        if (key in busy.value) return
        busy.value += key
        try {
            account.value = app.call { app.api.setNotification(setting.kind, channel, on) }
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        } finally {
            busy.value -= key
        }
    }

    suspend fun resetCalendar() {
        try {
            account.value = app.call { app.api.resetCalendar() }
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        }
    }
}

/**
 * The person's own settings, as the web's Settings page: name, which
 * notifications come (account-wide) and whether this phone shows them, the
 * calendar feed, blocked people, the legal links, Delete account, Sign out.
 */
@Composable
fun SettingsScreen(app: AppModel, model: SettingsModel, onBack: () -> Unit, openBlocked: () -> Unit, openDelete: () -> Unit) {
    val account by model.account.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    BackHandler(onBack = onBack)
    LaunchedEffect(model) {
        launch { model.load() }
        if (app.isOn(FeatureId.RosterHousehold)) launch { model.household.load() }
    }
    val households by model.household.households.collectAsStateWithLifecycle()

    SubScreen("Settings", onBack) {
        val loaded = account
        when {
            loaded != null -> {
                YourName(loaded, model)
                if (app.isOn(FeatureId.AccountPush) || loaded.notifications.isNotEmpty()) Notifications(app, loaded, model)
                if (app.isOn(FeatureId.ScheduleCalendarFeed)) loaded.calendar?.let { CalendarCard(it, model) }
                households.forEach { HouseholdCard(it, showTeam = households.size > 1, model.household) }
                Links(app, openBlocked, openDelete)
                PrimaryButton("Sign out", onClick = { scope.launch { app.signOut() } }, modifier = Modifier.testTag("signOut"))
            }
            loadError != null -> LoadFailed("Can't load your settings", loadError!!, false) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }

    actionError?.let { message ->
        AlertDialog(
            onDismissRequest = { model.actionError.value = null },
            title = { Text("That didn't work") },
            text = { Text(message) },
            confirmButton = { TextButton(onClick = { model.actionError.value = null }) { Text("OK") } },
        )
    }
}

/** A screen pushed over the tabs: back, a title, and a scrolling column of cards. */
@Composable
fun SubScreen(title: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().background(ScreenGround).statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
            }
            Text(title, style = BtType.title, color = Palette.ink, modifier = Modifier.semantics { heading() })
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .navigationBarsPadding()
                .padding(horizontal = 16.dp, vertical = 8.dp),
            content = content,
        )
    }
}

/** A pushed screen that lays out its own content, like a form with its button fixed at the bottom. Handles Back. */
@Composable
fun PushedScaffold(title: String, onBack: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().background(ScreenGround).statusBarsPadding()) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
            }
            Text(title, style = BtType.title, color = Palette.ink, modifier = Modifier.semantics { heading() })
        }
        content()
    }
}

@Composable
private fun YourName(account: Account, model: SettingsModel) {
    val scope = rememberCoroutineScope()
    var name by remember(account.name) { mutableStateOf(account.name.orEmpty()) }
    var focused by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    Card {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(16.dp)) {
            Text("Signed in as ${account.email}", style = BtType.small, color = Palette.muted)
            Text("Your name", style = BtType.bodyStrong, color = Palette.ink)
            Text("Coaches and families see it on your messages.", style = BtType.small, color = Palette.muted)
            BasicTextField(
                value = name,
                onValueChange = {
                    name = it
                    saved = false
                },
                singleLine = true,
                textStyle = BtType.body.copy(color = Palette.ink),
                cursorBrush = SolidColor(Palette.primary),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                modifier = Modifier.fieldFrame(focused).onFocusChanged { focused = it.isFocused }.testTag("name"),
            )
            val changed = name.trim() != account.name.orEmpty() && name.isNotBlank()
            if (saved) Text("Saved", style = BtType.label, color = Palette.success)
            if (changed) {
                PrimaryButton("Save", busy = saving, onClick = {
                    scope.launch {
                        saving = true
                        saved = model.saveName(name)
                        saving = false
                    }
                })
            }
        }
    }
}

@Composable
private fun Notifications(app: AppModel, account: Account, model: SettingsModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val busy by model.busy.collectAsStateWithLifecycle()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // Whether this phone shows them, checked again on coming back from Android's settings
    var enabled by remember { mutableStateOf(app.pushEnabled) }
    LaunchedEffect(Unit) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            enabled = app.pushEnabled
            app.refreshPush()
        }
    }
    // Android stops asking after two refusals; then only its own settings can turn them on
    var refused by remember { mutableStateOf(false) }
    val permission = rememberLauncherForActivityResult(RequestPermission()) { granted ->
        enabled = granted && app.pushEnabled
        refused = !granted
        scope.launch { app.refreshPush() }
    }
    var testResult by remember { mutableStateOf<String?>(null) }
    var testing by remember { mutableStateOf(false) }

    Card {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(16.dp)) {
            Text("Notifications", style = BtType.bodyStrong, color = Palette.ink)
            if (app.pushAvailable) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("This phone", style = BtType.body, color = Palette.ink)
                        Text(if (enabled) "Notifications are on." else "Notifications are off on this phone.", style = BtType.small, color = Palette.muted)
                    }
                }
                if (!enabled) {
                    TextButton(onClick = {
                        if (android.os.Build.VERSION.SDK_INT >= 33 && !refused) permission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                        else openAppNotificationSettings(context)
                    }, modifier = Modifier.testTag("turnOnNotifications")) {
                        Text(if (refused) "Open Android settings" else "Turn on notifications", style = BtType.label)
                    }
                } else {
                    TextButton(enabled = !testing, onClick = {
                        scope.launch {
                            testing = true
                            testResult = try {
                                val result = app.sendTestPush()
                                if (result.sent > 0) "Sent. It should show in a moment."
                                else "It didn't go out" + (result.failed.firstOrNull()?.reason?.let { ": $it" } ?: ".")
                            } catch (failure: ApiFailure) {
                                failure.message
                            }
                            testing = false
                        }
                    }) { Text(if (testing) "Sending…" else "Send a test notification", style = BtType.label) }
                    testResult?.let { Text(it, style = BtType.small, color = Palette.muted) }
                }
                HorizontalDivider(color = Palette.line)
            }
            Text("What you get, on every phone and browser:", style = BtType.small, color = Palette.muted)
            account.notifications.forEach { setting ->
                NotificationRow(setting, busy, onPush = { scope.launch { model.set(setting, NotificationChannel.Push, it) } }) {
                    scope.launch { model.set(setting, NotificationChannel.Email, it) }
                }
            }
        }
    }
}

@Composable
private fun NotificationRow(setting: NotificationSetting, busy: Set<String>, onPush: (Boolean) -> Unit, onEmail: (Boolean) -> Unit) {
    val colors = SwitchDefaults.colors(checkedTrackColor = Palette.primary)
    Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(setting.label, style = BtType.body, color = Palette.ink)
                setting.detail?.let { Text(it, style = BtType.small, color = Palette.muted) }
            }
            Switch(
                checked = setting.push,
                onCheckedChange = onPush,
                enabled = !setting.locked && "${setting.kind}:push" !in busy,
                colors = colors,
                modifier = Modifier.testTag("notify-${setting.kind}"),
            )
        }
        setting.email?.let { email ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Also by email", style = BtType.small, color = Palette.ink, modifier = Modifier.weight(1f))
                Switch(checked = email, onCheckedChange = onEmail, enabled = "${setting.kind}:email" !in busy, colors = colors)
            }
        }
    }
}

@Composable
private fun CalendarCard(calendar: app.benchtalk.android.api.CalendarLinks, model: SettingsModel) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var copied by remember { mutableStateOf(false) }
    var resetting by remember { mutableStateOf(false) }
    Card {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(16.dp)) {
            Text("Your calendar", style = BtType.bodyStrong, color = Palette.ink)
            Text("Every game and practice on your teams, in your phone's calendar. Changes show up there by themselves.", style = BtType.small, color = Palette.muted)
            calendar.google?.let { url -> TextButton(onClick = { openOutside(context, url) }) { Text("Add to Google Calendar", style = BtType.label) } }
            TextButton(onClick = {
                clipboard.setText(AnnotatedString(calendar.https))
                copied = true
            }) { Text(if (copied) "Link copied" else "Copy the calendar link", style = BtType.label) }
            TextButton(onClick = { resetting = true }) { Text("Make a new link", style = BtType.label, color = Palette.danger) }
        }
    }
    if (resetting) {
        AlertDialog(
            onDismissRequest = { resetting = false },
            title = { Text("Make a new link?") },
            text = { Text("The old link stops working at once, so any calendar that uses it stops updating. Add your calendar again afterwards.") },
            confirmButton = {
                TextButton(onClick = {
                    resetting = false
                    copied = false
                    scope.launch { model.resetCalendar() }
                }) { Text("Make a new link", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { resetting = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Links(app: AppModel, openBlocked: () -> Unit, openDelete: () -> Unit) {
    val context = LocalContext.current
    val config by app.config.collectAsStateWithLifecycle()
    val links = config?.links
    Card {
        if (app.isOn(FeatureId.MessagesReportBlock)) LinkRow("Blocked people", "blockedPeople", onClick = openBlocked)
        links?.privacy?.let { LinkRow("Privacy policy", "privacy") { openWeb(context, it) } }
        links?.terms?.let { LinkRow("Terms", "terms") { openWeb(context, it) } }
        links?.support?.let { LinkRow("Help and support", "support") { openWeb(context, it) } }
        if (app.isOn(FeatureId.AccountDelete)) LinkRow("Delete account", "deleteAccount", danger = true, onClick = openDelete)
    }
}

@Composable
private fun LinkRow(text: String, tag: String, danger: Boolean = false, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp)
            .testTag(tag),
    ) {
        Text(text, style = BtType.body, color = if (danger) Palette.danger else Palette.ink, modifier = Modifier.weight(1f))
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = Palette.subtle)
    }
}

private fun openAppNotificationSettings(context: android.content.Context) {
    val intent = Intent(AndroidSettings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(AndroidSettings.EXTRA_APP_PACKAGE, context.packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { context.startActivity(intent) }
}
