package app.benchtalk.android.screens.coach

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.EventJob
import app.benchtalk.android.api.EventReminder
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.JobFields
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.eventReminder
import app.benchtalk.android.api.sendEventReminder
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.CenteredMessage
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.screens.settings.PushedScaffold
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The event page's forms: a job's form, and Remind who hasn't answered.

/** Add or edit a job, the same fields as the web's job form. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun JobFormDialog(editor: JobEditor, adult: Boolean, event: EventType, onDismiss: () -> Unit, save: suspend (JobFields) -> String?) {
    val job = editor.job
    val scope = rememberCoroutineScope()
    var title by rememberSaveable { mutableStateOf(job?.title.orEmpty()) }
    var details by rememberSaveable { mutableStateOf(job?.details.orEmpty()) }
    var timing by rememberSaveable { mutableStateOf(job?.timing?.takeIf { it != EventJob.Timing.Unknown }) }
    var mode by rememberSaveable { mutableStateOf(if (job?.mode == EventJob.Mode.Assigned) EventJob.Mode.Assigned else EventJob.Mode.Volunteer) }
    var spots by rememberSaveable { mutableIntStateOf(job?.spots ?: 1) }
    var saving by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val ready = title.isNotBlank() && !saving
    val noun = if (event == EventType.Game) "game" else "practice"

    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(if (job == null) "New job" else "Edit job") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it; error = null },
                    label = { Text("Name, like Snacks") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Next),
                    modifier = Modifier.fillMaxWidth().testTag("jobTitle"),
                )
                OutlinedTextField(
                    value = details,
                    onValueChange = { details = it; error = null },
                    label = { Text("Details (optional)") },
                    minLines = 2,
                    maxLines = 4,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    modifier = Modifier.fillMaxWidth().testTag("jobDetails"),
                )
                Text("When", style = BtType.label, color = Palette.ink)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(null to "Any time", EventJob.Timing.Before to "Before", EventJob.Timing.During to "During", EventJob.Timing.After to "After").forEach { (value, label) ->
                        Pick(label, timing == value) { timing = value }
                    }
                }
                Text("Who fills it", style = BtType.label, color = Palette.ink)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Pick(if (adult) "Players sign up" else "Families sign up", mode == EventJob.Mode.Volunteer, Modifier.testTag("modeVolunteer")) { mode = EventJob.Mode.Volunteer }
                    Pick("Staff assign", mode == EventJob.Mode.Assigned, Modifier.testTag("modeAssigned")) { mode = EventJob.Mode.Assigned }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (spots == 1) "1 person" else "$spots people", style = BtType.body, color = Palette.ink, modifier = Modifier.weight(1f).testTag("jobSpots"))
                    IconButton(onClick = { spots -= 1 }, enabled = spots > 1) { Icon(Icons.Filled.Remove, contentDescription = "Fewer people") }
                    IconButton(onClick = { spots += 1 }, enabled = spots < 20) { Icon(Icons.Filled.Add, contentDescription = "More people") }
                }
                Text(
                    "Families see every job on this $noun on their schedule.",
                    style = BtType.small,
                    color = Palette.muted,
                )
                error?.let { ErrorBanner(it) }
            }
        },
        confirmButton = {
            TextButton(
                enabled = ready,
                onClick = {
                    scope.launch {
                        saving = true
                        error = save(JobFields(title, details.takeIf { it.isNotBlank() }, timing, mode, spots))
                        saving = false
                    }
                },
                modifier = Modifier.testTag("saveJob"),
            ) { Text(if (saving) "Saving…" else "Save") }
        },
        dismissButton = { TextButton(onClick = onDismiss, enabled = !saving) { Text("Cancel") } },
    )
}

@Composable
private fun Pick(label: String, selected: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    FilterChip(
        selected = selected,
        onClick = onClick,
        label = { Text(label) },
        colors = FilterChipDefaults.filterChipColors(selectedContainerColor = Palette.primarySoft, selectedLabelColor = Palette.primaryInk),
        modifier = modifier,
    )
}

/** Remind who hasn't answered: what's suggested, who's picked, how it goes. */
class RemindModel(private val app: AppModel, val team: StaffTeam, val type: EventType, val eventId: String) {
    private val _reminder = MutableStateFlow<EventReminder?>(null)
    val reminder: StateFlow<EventReminder?> = _reminder.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val picked = MutableStateFlow<Set<String>>(emptySet())
    val push = MutableStateFlow(true)
    val email = MutableStateFlow(false)
    val subject = MutableStateFlow("")
    val body = MutableStateFlow("")
    val sending = MutableStateFlow(false)
    val error = MutableStateFlow<String?>(null)

    /** Every waiting family starts picked, with the suggested words, as on the web. */
    suspend fun load() {
        if (_reminder.value != null) return
        try {
            val loaded = app.call { app.api.eventReminder(team.id, type, eventId) }
            subject.value = loaded.subject
            body.value = loaded.body
            picked.value = loaded.families.map { it.key }.toSet()
            _reminder.value = loaded
        } catch (failure: ApiFailure) {
            loadError.value = failure.message
        }
    }

    val canSend: Boolean
        get() = !sending.value && picked.value.isNotEmpty() && (push.value || email.value) && subject.value.isNotBlank() && body.value.isNotBlank()

    /** The message on success; never retried, so it can't go twice. */
    suspend fun send(): String? {
        if (!canSend) return null
        sending.value = true
        error.value = null
        return try {
            app.call {
                app.api.sendEventReminder(team.id, type, eventId, subject.value, body.value, push.value, email.value, picked.value.toList())
            }.message
        } catch (failure: ApiFailure) {
            error.value = failure.message
            null
        } finally {
            sending.value = false
        }
    }
}

/**
 * Remind who hasn't answered: a message in each family's private thread with
 * the sender, plus a notification and/or an email, as the web's Remind page.
 */
@Composable
fun RemindScreen(app: AppModel, model: RemindModel, adult: Boolean, onBack: () -> Unit, sent: (String) -> Unit) {
    val reminder by model.reminder.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val picked by model.picked.collectAsStateWithLifecycle()
    val push by model.push.collectAsStateWithLifecycle()
    val email by model.email.collectAsStateWithLifecycle()
    val subject by model.subject.collectAsStateWithLifecycle()
    val body by model.body.collectAsStateWithLifecycle()
    val sending by model.sending.collectAsStateWithLifecycle()
    val error by model.error.collectAsStateWithLifecycle()
    var confirming by remember { mutableStateOf(false) }
    val one = if (adult) "player" else "family"
    val many = if (adult) "players" else "families"

    LaunchedEffect(Unit) { model.load() }

    // Leaving mid-send would cancel a call the server may already have acted on
    PushedScaffold("Remind", onBack = { if (!sending) onBack() }) {
        val loaded = reminder
        when {
            loaded != null -> Column(
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .imePadding()
                    .navigationBarsPadding()
                    .padding(horizontal = 16.dp)
                    .padding(top = 8.dp, bottom = 32.dp),
            ) {
                if (loaded.families.isEmpty()) {
                    Card {
                        Text(
                            if (loaded.unreachable.isEmpty()) "Everyone has answered."
                            else "Nobody can be reached from here: no contact email on file for ${loaded.unreachable.joinToString(", ")}.",
                            style = BtType.body,
                            color = Palette.ink,
                            modifier = Modifier.padding(20.dp),
                        )
                    }
                    return@Column
                }
                Section("Who hasn't answered") {
                    val labels = loaded.families.map { it.label }
                    loaded.families.forEachIndexed { index, family ->
                        if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 56.dp))
                        val on = family.key in picked
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 56.dp)
                                .clickable(role = Role.Checkbox) { model.picked.value = if (on) picked - family.key else picked + family.key }
                                .padding(horizontal = 8.dp, vertical = 6.dp)
                                .testTag("remindFamily"),
                        ) {
                            Checkbox(checked = on, onCheckedChange = null, colors = CheckboxDefaults.colors(checkedColor = Palette.primary), modifier = Modifier.padding(horizontal = 12.dp))
                            Column(Modifier.weight(1f).padding(end = 12.dp)) {
                                Text(family.label, style = BtType.bodyStrong, color = Palette.ink)
                                // Two rows with one name are two contact emails: say which
                                if (labels.count { it == family.label } > 1) Text(family.key, style = BtType.small, color = Palette.muted)
                                Text(
                                    "Waiting on ${family.waitingNames.joinToString(", ")}${if (family.onApp) "" else " · not on the app"}",
                                    style = BtType.small,
                                    color = Palette.muted,
                                )
                            }
                        }
                    }
                }
                if (loaded.unreachable.isNotEmpty()) {
                    Text(
                        "No contact email for ${loaded.unreachable.joinToString(", ")}, so they can't be reached from here.",
                        style = BtType.small,
                        color = Palette.muted,
                        modifier = Modifier.padding(horizontal = 4.dp),
                    )
                }
                Section("How") {
                    Toggle("Notification in the app", push, enabled = true, tag = "remindPush") { model.push.value = it }
                    HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 20.dp))
                    Toggle("Email", email, enabled = loaded.emailConfigured, tag = "remindEmail") { model.email.value = it }
                }
                Text(
                    when {
                        !loaded.emailConfigured -> "Email isn't set up on this server, so only the app can be used."
                        loaded.testMode -> "Test mode (not production): every email goes to you instead."
                        else -> "Either way it's also a message in each $one's thread with you, so their reply comes back to you."
                    },
                    style = BtType.small,
                    color = Palette.muted,
                    modifier = Modifier.padding(horizontal = 4.dp),
                )
                Section("Message") {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(16.dp)) {
                        OutlinedTextField(
                            value = subject,
                            onValueChange = { model.subject.value = it },
                            label = { Text("Subject") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth().testTag("remindSubject"),
                        )
                        OutlinedTextField(
                            value = body,
                            onValueChange = { model.body.value = it },
                            label = { Text("Message") },
                            minLines = 4,
                            maxLines = 12,
                            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                            modifier = Modifier.fillMaxWidth().testTag("remindBody"),
                        )
                    }
                }
                error?.let { ErrorBanner(it) }
                PrimaryButton(
                    "Send to ${picked.size} ${if (picked.size == 1) one else many}",
                    enabled = model.canSend,
                    busy = sending,
                    onClick = { confirming = true },
                    modifier = Modifier.fillMaxWidth().testTag("sendRemind"),
                )
            }
            loadError != null -> CenteredMessage(Icons.Outlined.WifiOff, "Can't load who's waiting", loadError!!) {}
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }

    // As the web asks: one tap shouldn't message every waiting family
    if (confirming) {
        val how = listOfNotNull(if (push) "a notification" else null, if (email) "an email" else null, "a message in their thread with you").joinToString(", ")
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text("Send to ${picked.size} ${if (picked.size == 1) one else many} now?") },
            text = { Text(how.replaceFirstChar { it.uppercase() } + ".") },
            confirmButton = {
                TextButton(onClick = {
                    confirming = false
                    // On the app's scope, so nothing on screen can cancel it once it's gone
                    app.background.launch {
                        val message = model.send() ?: return@launch
                        withContext(Dispatchers.Main) { sent(message) }
                    }
                }, modifier = Modifier.testTag("confirmRemind")) { Text("Send") }
            },
            dismissButton = { TextButton(onClick = { confirming = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = BtType.label, color = Palette.muted, modifier = Modifier.padding(horizontal = 4.dp).semantics { heading() })
        Card { content() }
    }
}

@Composable
private fun Toggle(label: String, on: Boolean, enabled: Boolean, tag: String, set: (Boolean) -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(enabled = enabled, role = Role.Switch) { set(!on) }
            .padding(horizontal = 20.dp)
            .semantics { contentDescription = label }
            .testTag(tag),
    ) {
        Text(label, style = BtType.body, color = if (enabled) Palette.ink else Palette.subtle, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = null, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = Palette.primary))
    }
}
