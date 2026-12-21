package app.benchtalk.android.screens.coach

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material.icons.outlined.Campaign
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.People
import androidx.compose.material.icons.outlined.PersonAdd
import androidx.compose.material.icons.outlined.VerifiedUser
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.EventJob
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.HomeAway
import app.benchtalk.android.api.JobFields
import app.benchtalk.android.api.RsvpStatus
import app.benchtalk.android.api.StaffEvent
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.TeamKind
import app.benchtalk.android.api.addJob
import app.benchtalk.android.api.answerFor
import app.benchtalk.android.api.assignJob
import app.benchtalk.android.api.deleteJob
import app.benchtalk.android.api.editJob
import app.benchtalk.android.api.remindJob
import app.benchtalk.android.api.staffEvent
import app.benchtalk.android.api.unassignJob
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.screens.family.DateTile
import app.benchtalk.android.screens.family.LoadFailed
import app.benchtalk.android.screens.family.ScheduleFormat
import app.benchtalk.android.screens.family.TileKind
import app.benchtalk.android.screens.settings.PushedScaffold
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * One event's page for staff. Every change answers with the page as it is now
 * (docs/api/v1/README.md), so the screen redraws from that.
 */
class StaffEventModel(private val app: AppModel, val team: StaffTeam, val type: EventType, val eventId: String, val title: String) {
    private val _page = MutableStateFlow<StaffEvent?>(null)
    val page: StateFlow<StaffEvent?> = _page.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val actionError = MutableStateFlow<String?>(null)
    val notice = MutableStateFlow<String?>(null)

    /** Which change is on its way ("rsvp-<player>", "job-<id>"), one at a time */
    val busy = MutableStateFlow<String?>(null)

    suspend fun load() {
        try {
            _page.value = app.call { app.api.staffEvent(team.id, type, eventId) }
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_page.value == null) loadError.value = failure.message
        }
    }

    /** One change; true when it worked. */
    suspend fun act(key: String, work: suspend () -> StaffEvent): Boolean {
        if (busy.value != null) return false
        busy.value = key
        actionError.value = null
        notice.value = null
        return try {
            val updated = app.call { work() }
            _page.value = updated
            notice.value = updated.message
            true
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
            false
        } finally {
            busy.value = null
        }
    }

    suspend fun answer(player: StaffEvent.Player, status: RsvpStatus) =
        act("rsvp-${player.id}") { app.api.answerFor(team.id, type, eventId, player.id, status) }

    suspend fun assign(job: StaffEvent.Job, who: StaffEvent.Assignee) =
        act("job-${job.id}") { app.api.assignJob(team.id, type, eventId, job.id, who.key) }

    suspend fun unassign(job: StaffEvent.Job, holder: StaffEvent.Job.Holder) =
        act("job-${job.id}") { app.api.unassignJob(team.id, type, eventId, job.id, holder.signupId) }

    suspend fun remind(job: StaffEvent.Job, to: String) =
        act("job-${job.id}") { app.api.remindJob(team.id, type, eventId, job.id, to) }

    suspend fun delete(job: StaffEvent.Job) =
        act("job-${job.id}") { app.api.deleteJob(team.id, type, eventId, job.id) }

    /** The job form's Save: null when it worked, otherwise what to show in the form. */
    suspend fun save(fields: JobFields, editing: StaffEvent.Job?): String? {
        busy.value = "form"
        return try {
            _page.value = app.call {
                if (editing != null) app.api.editJob(team.id, type, eventId, editing.id, fields)
                else app.api.addJob(team.id, type, eventId, fields)
            }
            notice.value = null
            null
        } catch (failure: ApiFailure) {
            failure.message
        } finally {
            busy.value = null
        }
    }

    /** Remind sent: say what it did, and show who's answered since. */
    fun reminded(message: String) {
        notice.value = message
        app.background.launch { load() }
    }
}

/**
 * The event page (screen coach-03-event), as the web's event page shows it:
 * the event's jobs (add, edit, put someone on, take them off, remind, ask for
 * volunteers) and who's coming, with answering for a family and Remind for
 * who hasn't answered. Editing the game or practice is on the web for now.
 */
@Composable
fun StaffEventScreen(app: AppModel, model: StaffEventModel, onBack: () -> Unit, changed: () -> Unit, openRemind: () -> Unit) {
    val page by model.page.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val notice by model.notice.collectAsStateWithLifecycle()
    val busy by model.busy.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val adult = model.team.kind == TeamKind.Adult
    var editing by remember { mutableStateOf<JobEditor?>(null) }
    var deleting by remember { mutableStateOf<StaffEvent.Job?>(null) }
    var removing by remember { mutableStateOf<Pair<StaffEvent.Job, StaffEvent.Job.Holder>?>(null) }

    LaunchedEffect(Unit) { model.load() }

    fun act(work: suspend () -> Boolean) {
        scope.launch { if (work()) changed() }
    }

    PushedScaffold(page?.event?.title ?: model.title.ifEmpty { "Event" }, onBack) {
        val loaded = page
        when {
            loaded != null -> {
                var refreshing by remember { mutableStateOf(false) }
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = { scope.launch { refreshing = true; model.load(); refreshing = false } },
                    modifier = Modifier.weight(1f),
                ) {
                    LazyColumn(
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 32.dp),
                        modifier = Modifier.fillMaxSize().navigationBarsPadding().testTag("staffEventPage"),
                    ) {
                        item(key = "summary") { SummaryCard(loaded.event, loaded.today) }
                        notice?.let { text -> item(key = "notice") { Notice(text) } }
                        actionError?.let { text -> item(key = "error") { ErrorBanner(text) } }
                        if (app.isOn(FeatureId.ScheduleJobs)) {
                            item(key = "jobs") {
                                JobsCard(
                                    page = loaded,
                                    adult = adult,
                                    busy = busy,
                                    add = { editing = JobEditor(null) },
                                    edit = { editing = JobEditor(it) },
                                    delete = { deleting = it },
                                    remove = { job, holder -> removing = job to holder },
                                    assign = { job, who -> act { model.assign(job, who) } },
                                    remind = { job, to -> act { model.remind(job, to) } },
                                )
                            }
                        }
                        comingGroups.forEach { group ->
                            val players = loaded.players.filter { group.matches(it) }
                            if (players.isNotEmpty()) {
                                item(key = "group-${group.title}") {
                                    ComingGroup(group, players, loaded.canAnswer, adult, busy, openRemind) { player, status ->
                                        act { model.answer(player, status) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            loadError != null -> LoadFailed("Can't load ${model.title.ifEmpty { "this event" }}", loadError!!, false) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }

    editing?.let { editor ->
        JobFormDialog(editor, adult, event = model.type, onDismiss = { editing = null }) { fields ->
            val problem = model.save(fields, editor.job)
            if (problem == null) {
                editing = null
                changed()
            }
            problem
        }
    }
    deleting?.let { job ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text("Delete ${job.title}?") },
            text = { Text("Whoever is on it comes off it too.") },
            confirmButton = {
                TextButton(onClick = { deleting = null; act { model.delete(job) } }, modifier = Modifier.testTag("confirmDeleteJob")) {
                    Text("Delete", color = Palette.danger)
                }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text("Cancel") } },
        )
    }
    removing?.let { (job, holder) ->
        AlertDialog(
            onDismissRequest = { removing = null },
            title = { Text("Take ${holder.label} off ${job.title}?") },
            confirmButton = {
                TextButton(onClick = { removing = null; act { model.unassign(job, holder) } }, modifier = Modifier.testTag("confirmTakeOff")) {
                    Text("Take off", color = Palette.danger)
                }
            },
            dismissButton = { TextButton(onClick = { removing = null }) { Text("Cancel") } },
        )
    }
}

/** The event's details at the top of its page. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SummaryCard(event: StaffEvent.Event, today: String) {
    val game = event.type == EventType.Game
    Card {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(20.dp).semantics(mergeDescendants = true) {}) {
            DateTile(event.date, if (game) TileKind.Game else TileKind.Practice)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    when (event.homeAway) {
                        HomeAway.Home -> Chip("Home", ChipTone.Neutral)
                        HomeAway.Away -> Chip("Away", ChipTone.Neutral)
                        else -> {}
                    }
                    if (event.cancelled) Chip("Cancelled", ChipTone.Danger)
                    else ScheduleFormat.relative(event.date, today)?.let { Chip(it, ChipTone.Primary) }
                }
                Text(event.title, style = BtType.title, color = Palette.ink, textDecoration = if (event.cancelled) TextDecoration.LineThrough else null)
                val lines = listOfNotNull(
                    ScheduleFormat.longDate(event.date),
                    ScheduleFormat.eventTime(event.type, event.time, event.endTime) ?: "Time TBD",
                    ScheduleFormat.time(event.arriveBy)?.let { "Arrive $it" },
                    event.location,
                    event.tournament?.let { "Part of ${it.name}" },
                    event.notes?.takeIf { it.isNotBlank() },
                )
                lines.forEach { Text(it, style = BtType.small, color = Palette.muted) }
            }
        }
        if (event.cancelled) {
            Text(
                "This ${if (game) "game" else "practice"} is cancelled.",
                style = BtType.label,
                color = Palette.warning,
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, bottom = 16.dp),
            )
        }
    }
}

@Composable
private fun Notice(text: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(Palette.successSoft, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .testTag("eventNotice"),
    ) {
        Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = Palette.success, modifier = Modifier.size(20.dp))
        Text(text, style = BtType.label, color = Palette.success)
    }
}

/** Which job the form is for: null adds one. */
data class JobEditor(val job: StaffEvent.Job?)

@Composable
private fun JobsCard(
    page: StaffEvent,
    adult: Boolean,
    busy: String?,
    add: () -> Unit,
    edit: (StaffEvent.Job) -> Unit,
    delete: (StaffEvent.Job) -> Unit,
    remove: (StaffEvent.Job, StaffEvent.Job.Holder) -> Unit,
    assign: (StaffEvent.Job, StaffEvent.Assignee) -> Unit,
    remind: (StaffEvent.Job, String) -> Unit,
) {
    Card {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 20.dp, end = 8.dp, top = 4.dp)) {
            Text("Jobs", style = BtType.label, color = Palette.muted, modifier = Modifier.weight(1f).semantics { heading() })
            TextButton(onClick = add, enabled = busy == null, modifier = Modifier.testTag("addJob")) {
                Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("Add a job", style = BtType.label)
            }
        }
        if (page.jobs.isEmpty()) {
            Text(
                "Snacks, setting up the goals, bringing the tent: add what this ${if (page.event.type == EventType.Game) "game" else "practice"} needs.",
                style = BtType.small,
                color = Palette.muted,
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, bottom = 16.dp),
            )
        }
        page.jobs.forEachIndexed { index, job ->
            if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 20.dp))
            JobRow(job, page, adult, busy, edit, delete, remove, assign, remind)
        }
    }
}

@Composable
private fun JobRow(
    job: StaffEvent.Job,
    page: StaffEvent,
    adult: Boolean,
    busy: String?,
    edit: (StaffEvent.Job) -> Unit,
    delete: (StaffEvent.Job) -> Unit,
    remove: (StaffEvent.Job, StaffEvent.Job.Holder) -> Unit,
    assign: (StaffEvent.Job, StaffEvent.Assignee) -> Unit,
    remind: (StaffEvent.Job, String) -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    val working = busy == "job-${job.id}"
    Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(start = 20.dp, end = 8.dp, top = 8.dp, bottom = 12.dp).testTag("job")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(job.title, style = BtType.bodyStrong, color = Palette.ink)
                Text(jobDetail(job, page.event.type), style = BtType.small, color = Palette.muted)
            }
            Box {
                if (working) {
                    Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Palette.primary) }
                } else {
                    IconButton(onClick = { menu = true }, enabled = busy == null, modifier = Modifier.testTag("jobMenu")) {
                        Icon(Icons.Filled.MoreVert, contentDescription = "${job.title} options", tint = Palette.primary)
                    }
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    val taken = job.holders.map { it.label }.toSet()
                    val choices = page.assignable.filter { it.label !in taken }
                    if (job.openSpots > 0 && choices.isNotEmpty()) {
                        DropdownMenuItem(
                            text = { Text("Put someone on it") },
                            leadingIcon = { Icon(Icons.Outlined.PersonAdd, null) },
                            onClick = { menu = false; picking = true },
                            modifier = Modifier.testTag("putOn"),
                        )
                    }
                    if (page.canRemindJobs && job.holders.isNotEmpty()) {
                        DropdownMenuItem(
                            text = { Text("Remind them") },
                            leadingIcon = { Icon(Icons.Outlined.Notifications, null) },
                            onClick = { menu = false; remind(job, "holders") },
                        )
                    }
                    if (page.canRemindJobs && job.mode == EventJob.Mode.Volunteer && job.openSpots > 0) {
                        DropdownMenuItem(
                            text = { Text(if (adult) "Ask players to sign up" else "Ask families to sign up") },
                            leadingIcon = { Icon(Icons.Outlined.Campaign, null) },
                            onClick = { menu = false; remind(job, "volunteers") },
                            modifier = Modifier.testTag("askVolunteers"),
                        )
                    }
                    DropdownMenuItem(text = { Text("Edit") }, leadingIcon = { Icon(Icons.Outlined.Edit, null) }, onClick = { menu = false; edit(job) }, modifier = Modifier.testTag("editJob"))
                    DropdownMenuItem(
                        text = { Text("Delete", color = Palette.danger) },
                        leadingIcon = { Icon(Icons.Outlined.Delete, null, tint = Palette.danger) },
                        onClick = { menu = false; delete(job) },
                        modifier = Modifier.testTag("deleteJob"),
                    )
                }
                // Who it can go to: families on the team that day, then staff
                DropdownMenu(expanded = picking, onDismissRequest = { picking = false }) {
                    val taken = job.holders.map { it.label }.toSet()
                    page.assignable.filter { it.label !in taken }.forEach { person ->
                        DropdownMenuItem(
                            text = { Text(person.label) },
                            leadingIcon = { Icon(if (person.kind == "staff") Icons.Outlined.VerifiedUser else Icons.Outlined.People, null) },
                            onClick = { picking = false; assign(job, person) },
                        )
                    }
                }
            }
        }
        job.holders.forEach { holder ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(if (holder.kind == "staff") Icons.Outlined.VerifiedUser else Icons.Outlined.People, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(16.dp))
                Text(holder.label, style = BtType.small, color = Palette.ink, modifier = Modifier.weight(1f))
                IconButton(onClick = { remove(job, holder) }, enabled = busy == null, modifier = Modifier.testTag("takeOff")) {
                    Icon(Icons.Filled.Cancel, contentDescription = "Take ${holder.label} off ${job.title}", tint = Palette.subtle)
                }
            }
        }
        if (job.openSpots > 0) {
            Text(if (job.openSpots == 1) "1 spot open" else "${job.openSpots} spots open", style = BtType.small, color = Palette.warning)
        }
    }
}

/** "During the game · Volunteers · 1 person · Orange slices" */
internal fun jobDetail(job: StaffEvent.Job, type: EventType): String = buildList {
    ScheduleFormat.timing(job.timing, type)?.let { add(it.replaceFirstChar { c -> c.uppercase() }) }
    add(if (job.mode == EventJob.Mode.Assigned) "Staff assign" else "Volunteers")
    add(if (job.spots == 1) "1 person" else "${job.spots} people")
    job.details?.takeIf { it.isNotBlank() }?.let { add(it) }
}.joinToString(" · ")

/** One answer group of Who's coming. `status` null is No reply yet. */
private data class ComingGroupKind(val title: String, val status: RsvpStatus?, val tint: Color) {
    fun matches(player: StaffEvent.Player) = if (status == null) player.waiting else player.status == status
}

private val comingGroups = listOf(
    ComingGroupKind("Going", RsvpStatus.Yes, Palette.success),
    ComingGroupKind("Maybe", RsvpStatus.Maybe, Palette.muted),
    ComingGroupKind("Can't go", RsvpStatus.No, Palette.muted),
    ComingGroupKind("No reply yet", null, Palette.warning),
)

@Composable
private fun ComingGroup(
    group: ComingGroupKind,
    players: List<StaffEvent.Player>,
    canAnswer: Boolean,
    adult: Boolean,
    busy: String?,
    openRemind: () -> Unit,
    answer: (StaffEvent.Player, RsvpStatus) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(horizontal = 4.dp).heightIn(min = 40.dp)) {
            Text(group.title, style = BtType.label, color = group.tint, modifier = Modifier.semantics { heading() })
            Text("${players.size}", style = BtType.label, color = Palette.subtle)
            Spacer(Modifier.weight(1f))
            if (group.status == null && canAnswer) {
                TextButton(onClick = openRemind, modifier = Modifier.testTag("remindWaiting")) {
                    Icon(Icons.Outlined.Notifications, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("Remind", style = BtType.label)
                }
            }
        }
        Card {
            players.forEachIndexed { index, player ->
                if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 20.dp))
                PlayerRow(player, canAnswer, adult, busy, answer)
            }
        }
    }
}

@Composable
private fun PlayerRow(player: StaffEvent.Player, canAnswer: Boolean, adult: Boolean, busy: String?, answer: (StaffEvent.Player, RsvpStatus) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 20.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.weight(1f)) {
            Text(player.jerseyNumber?.let { "${player.name} #$it" } ?: player.name, style = BtType.bodyStrong, color = Palette.ink)
            when {
                player.answeredBy != null -> Text("Answered by ${player.answeredBy}", style = BtType.small, color = Palette.muted)
                player.onApp -> Text(if (adult) "On the app" else "Family is on the app", style = BtType.small, color = Palette.muted)
                else -> Chip(if (adult) "Not on the app" else "Family not on the app", ChipTone.Neutral)
            }
        }
        if (canAnswer) {
            Box {
                if (busy == "rsvp-${player.id}") {
                    Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Palette.primary) }
                } else {
                    val now = if (player.waiting) "no reply" else player.status?.label ?: "no reply"
                    TextButton(
                        onClick = { open = true },
                        enabled = busy == null,
                        modifier = Modifier.semantics { contentDescription = "Answer for ${player.name}, now $now" }.testTag("answerFor"),
                    ) {
                        Text(if (player.waiting) "Answer" else player.status!!.label, style = BtType.label)
                        Icon(Icons.Filled.UnfoldMore, contentDescription = null, modifier = Modifier.size(16.dp))
                    }
                }
                DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    RsvpStatus.choices.forEach { status ->
                        DropdownMenuItem(
                            text = { Text(status.label) },
                            trailingIcon = { if (player.status == status) Icon(Icons.Filled.Check, contentDescription = "Current answer", tint = Palette.primary) },
                            onClick = { open = false; if (player.status != status) answer(player, status) },
                            modifier = Modifier.testTag("answer-${status.wire}"),
                        )
                    }
                }
            }
        }
    }
}
