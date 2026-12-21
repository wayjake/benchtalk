package app.benchtalk.android.screens.family

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.FamilyTask
import app.benchtalk.android.api.FamilyTasks
import app.benchtalk.android.api.familyTasks
import app.benchtalk.android.api.setTaskDone
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Palette
import app.benchtalk.android.screens.UpdateAvailableCard
import app.benchtalk.android.screens.openWeb
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** The To do tab's data (tasks.family). Every save answers with the whole list. */
class TodoModel(private val app: AppModel) {
    private val _list = MutableStateFlow<FamilyTasks?>(null)
    val list: StateFlow<FamilyTasks?> = _list.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)
    val actionError = MutableStateFlow<String?>(null)

    /** Rows with a Done or Undo on its way */
    val busy = MutableStateFlow<Set<String>>(emptySet())

    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.familyTasks() }
            if (_list.value != fresh) _list.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_list.value == null) loadError.value = failure.message
        } finally {
            loading.value = false
        }
    }

    suspend fun set(task: FamilyTask, done: Boolean) {
        if (task.id in busy.value) return
        busy.value += task.id
        try {
            _list.value = app.call { app.api.setTaskDone(task, done) }
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
            // Someone else's kids or a task that's gone: the list has moved on
            load()
        } finally {
            busy.value -= task.id
        }
    }
}

object TodoLogic {
    /** Still to do and waiting first, in the server's order; done ones behind Show done. */
    fun split(tasks: List<FamilyTask>): Pair<List<FamilyTask>, List<FamilyTask>> = tasks.partition { !it.isDone }

    /** The family can take back their own check, never a coach's. */
    fun canUndo(task: FamilyTask) = task.state != FamilyTask.State.Open && !task.confirmed

    /** "example.com" for a link's button, without www. */
    fun linkLabel(link: String): String {
        val host = runCatching { java.net.URI(link).host }.getOrNull() ?: return link
        return host.removePrefix("www.")
    }
}

/** The To do tab: what the coaches asked the family for, and Done. */
@Composable
fun TodoScreen(app: AppModel, model: TodoModel, list: LazyListState, padding: PaddingValues, topBar: @Composable () -> Unit) {
    val tasks by model.list.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = tasks
        when {
            loaded != null -> {
                var refreshing by remember { mutableStateOf(false) }
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = { scope.launch { refreshing = true; model.load(); refreshing = false } },
                    modifier = Modifier.weight(1f),
                ) { TodoList(app, loaded, model, list) }
            }
            loadError != null -> LoadFailed("Can't load your to do list", loadError!!, loading) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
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

@Composable
private fun TodoList(app: AppModel, data: FamilyTasks, model: TodoModel, list: LazyListState) {
    val who = if (data.justMe) "you" else "your family"
    val (current, finished) = remember(data) { TodoLogic.split(data.tasks) }
    var showDone by rememberSaveable { mutableStateOf(false) }
    val busy by model.busy.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    LazyColumn(
        state = list,
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
        modifier = Modifier.fillMaxSize().testTag("todo"),
    ) {
        item(key = "heading") {
            Column(Modifier.padding(start = 4.dp, top = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("To do", style = BtType.display, color = Palette.ink, modifier = Modifier.semantics { heading() })
                Text("Forms, fees and anything else the coaches need from $who.", style = BtType.small, color = Palette.muted)
            }
        }
        if (app.updateAvailable) item(key = "update") { UpdateAvailableCard(app) }
        if (data.tasks.isEmpty()) {
            item(key = "empty") { EmptyCard(Icons.Outlined.Checklist, "Nothing to do", "When a coach asks $who for something, it shows up here.") }
        } else {
            item(key = "card") {
                Card(Modifier.animateContentSize()) {
                    if (current.isEmpty()) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text("All caught up", style = BtType.title, color = Palette.ink)
                            Text("Everything the coaches asked for is done. Thanks!", style = BtType.small, color = Palette.muted)
                        }
                    }
                    val shown = if (showDone) current + finished else current
                    shown.forEachIndexed { index, task ->
                        if (index > 0 || current.isEmpty()) HorizontalDivider(color = Palette.line)
                        TodoRow(task, data.today, data.multipleTeams, task.id in busy, onSet = { done -> scope.launch { model.set(task, done) } })
                    }
                    if (finished.isNotEmpty()) {
                        HorizontalDivider(color = Palette.line)
                        Text(
                            if (showDone) "Hide done" else "Show ${finished.size} done",
                            style = BtType.label,
                            color = Palette.primary,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { showDone = !showDone }
                                .heightIn(min = 48.dp)
                                .padding(horizontal = 16.dp, vertical = 14.dp)
                                .testTag("showDone"),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun TodoRow(task: FamilyTask, today: String, showTeam: Boolean, busy: Boolean, onSet: (Boolean) -> Unit) {
    val context = LocalContext.current
    val forWhom = if (task.kidNames.isEmpty()) "" else " (${task.kidNames.joinToString(" & ")})"
    Row(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp).testTag("task-${task.id}"),
    ) {
        val (icon, tint, words) = when (task.state) {
            FamilyTask.State.Done -> Triple(Icons.Filled.CheckCircle, Palette.success, "Done")
            FamilyTask.State.Waiting -> Triple(Icons.Filled.Schedule, Palette.warning, "Waiting for the coach")
            else -> Triple(Icons.Outlined.Circle, Palette.lineStrong, "To do")
        }
        Icon(icon, contentDescription = words, tint = tint, modifier = Modifier.padding(top = 1.dp).size(24.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                task.title,
                style = BtType.bodyStrong,
                color = if (task.isDone) Palette.muted else Palette.ink,
                textDecoration = if (task.isDone) TextDecoration.LineThrough else null,
            )
            val line = listOf(task.kidNames.joinToString(" & "), if (showTeam) task.teamName else "").filter { it.isNotEmpty() }.joinToString(" · ")
            val due = if (task.state == FamilyTask.State.Open) task.dueDate?.let { ScheduleFormat.due(it, today) } else null
            if (line.isNotEmpty() || due != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (line.isNotEmpty()) Text(line, style = BtType.caption, color = Palette.muted)
                    if (due != null) Chip(due.first, if (due.second) ChipTone.Danger else ChipTone.Neutral)
                }
            }
            if (task.state == FamilyTask.State.Waiting) Text("Waiting for the coach to confirm", style = BtType.caption, color = Palette.warning)
            if (!task.isDone) {
                task.details?.let { Text(it, style = BtType.small, color = Palette.muted) }
                task.link?.let { link ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.heightIn(min = 44.dp).clickable { openWeb(context, link) },
                    ) {
                        Icon(Icons.AutoMirrored.Outlined.OpenInNew, contentDescription = null, tint = Palette.primary, modifier = Modifier.size(18.dp))
                        Text(TodoLogic.linkLabel(link), style = BtType.label, color = Palette.primary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
        when {
            task.state == FamilyTask.State.Open -> Text(
                "Done",
                style = BtType.label,
                color = Palette.onPrimary,
                modifier = Modifier
                    .background(if (busy) Palette.lineStrong else Palette.primary, RoundedCornerShape(50))
                    .clickable(enabled = !busy) { onSet(true) }
                    .defaultMinSize(minHeight = 44.dp)
                    .padding(horizontal = 16.dp, vertical = 12.dp)
                    .semantics { contentDescription = "Done: ${task.title}$forWhom" }
                    .testTag("done"),
            )
            TodoLogic.canUndo(task) -> Text(
                "Undo",
                style = BtType.label,
                color = Palette.muted,
                modifier = Modifier
                    .clickable(enabled = !busy) { onSet(false) }
                    .defaultMinSize(minWidth = 44.dp, minHeight = 44.dp)
                    .padding(horizontal = 8.dp, vertical = 12.dp)
                    .semantics { contentDescription = "Undo: ${task.title}$forWhom" }
                    .testTag("undo"),
            )
            else -> Box(Modifier.width(0.dp))
        }
    }
}
