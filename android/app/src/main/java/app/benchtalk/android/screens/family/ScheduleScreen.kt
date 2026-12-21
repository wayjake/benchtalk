package app.benchtalk.android.screens.family

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.WifiOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.FamilySchedule
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.screens.UpdateAvailableCard
import kotlinx.coroutines.launch

/**
 * The family Schedule tab: the next game on plum at the top, then every
 * tournament, game and practice from today on, on every team the family has
 * kids on. Reloads on pull, and when the app comes back to the foreground
 * (FamilyHome), as there's no realtime in the app yet.
 */
@Composable
fun ScheduleScreen(app: AppModel, model: ScheduleModel, list: LazyListState, padding: PaddingValues, topBar: @Composable () -> Unit) {
    val schedule by model.schedule.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = schedule
        when {
            loaded != null -> {
                var refreshing by remember { mutableStateOf(false) }
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = {
                        scope.launch {
                            refreshing = true
                            model.load()
                            refreshing = false
                        }
                    },
                    modifier = Modifier.weight(1f),
                ) { ScheduleList(app, loaded, model, list) }
            }
            loadError != null -> LoadFailed("Can't load the schedule", loadError!!, loading) { scope.launch { model.load() } }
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
private fun ScheduleList(app: AppModel, schedule: FamilySchedule, model: ScheduleModel, list: LazyListState) {
    val teams = schedule.kids.map { it.teamId }.toSet()
    fun teamName(teamId: String) = if (teams.size > 1) schedule.kids.firstOrNull { it.teamId == teamId }?.teamName else null
    val next = schedule.nextGame
    val items = remember(schedule) { ScheduleItem.list(schedule, next?.key) }
    val rsvpOn = app.isOn(FeatureId.ScheduleRsvp)
    val jobsOn = app.isOn(FeatureId.ScheduleJobs)

    LazyColumn(
        state = list,
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
        modifier = Modifier.fillMaxSize().testTag("schedule"),
    ) {
        item(key = "heading") { Heading("Schedule", Modifier.padding(start = 4.dp, top = 8.dp)) }
        if (app.updateAvailable) item(key = "update") { UpdateAvailableCard(app) }
        items(schedule.guestTeams, key = { "guest-${it.teamId}" }) { guest ->
            Text(
                "You're a guest ${if (teams.size > 1) "on ${guest.teamName} " else ""}through ${ScheduleFormat.shortDate(guest.lastDay)}, so the schedule ends there.",
                style = BtType.small,
                color = Palette.muted,
                modifier = Modifier.fillMaxWidth().background(Palette.surface2, RoundedCornerShape(14.dp)).padding(14.dp),
            )
        }
        if (next != null) {
            item(key = "next-${next.key}") {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Next game", style = BtType.label, color = Palette.muted, modifier = Modifier.padding(start = 4.dp))
                    EventCard(next, schedule.kids, schedule.today, teamName(next.teamId), rsvpOn, jobsOn, model, hero = true)
                }
            }
        }
        if (items.isEmpty() && next == null) {
            item(key = "empty") {
                EmptyCard(Icons.Outlined.CalendarMonth, "Nothing scheduled yet", "New games and practices show up here as soon as the coach adds them.")
            }
        }
        items(items, key = { it.key }) { item ->
            when (item) {
                is ScheduleItem.TournamentRow -> TournamentCard(item.tournament, teamName(item.tournament.teamId))
                is ScheduleItem.EventRow -> EventCard(item.event, schedule.kids, schedule.today, teamName(item.event.teamId), rsvpOn, jobsOn, model)
            }
        }
    }
}

/** The first load failed and there's nothing to show: why, and Try again. */
@Composable
fun LoadFailed(title: String, message: String, busy: Boolean, retry: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        modifier = Modifier.fillMaxSize().padding(24.dp),
    ) {
        EmptyCard(Icons.Outlined.WifiOff, title, message)
        PrimaryButton("Try again", onClick = retry, busy = busy, modifier = Modifier.testTag("tryAgain"))
    }
}
