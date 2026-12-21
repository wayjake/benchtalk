package app.benchtalk.android.screens.coach

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.outlined.AccessTime
import androidx.compose.material.icons.outlined.AttachMoney
import androidx.compose.material.icons.outlined.CalendarToday
import androidx.compose.material.icons.outlined.DirectionsRun
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.Handshake
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Notes
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material.icons.outlined.People
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.SportsSoccer
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.HomeAway
import app.benchtalk.android.api.Money
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.TeamKind
import app.benchtalk.android.api.TeamSchedule
import app.benchtalk.android.api.teamSchedule
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.RaisedButton
import app.benchtalk.android.design.elevation
import app.benchtalk.android.screens.family.DateTile
import app.benchtalk.android.screens.family.LoadFailed
import app.benchtalk.android.screens.family.ScheduleFormat
import app.benchtalk.android.screens.family.TileKind
import app.benchtalk.android.screens.openWeb
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** The coach Schedule's data. */
class CoachScheduleModel(private val app: AppModel, val team: StaffTeam) {
    private val _schedule = MutableStateFlow<TeamSchedule?>(null)
    val schedule: StateFlow<TeamSchedule?> = _schedule.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)

    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.teamSchedule(team.id) }
            if (_schedule.value != fresh) _schedule.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_schedule.value == null) loadError.value = failure.message
            if (failure.code == ApiError.Code.NotFound) app.refresh()
        } finally {
            loading.value = false
        }
    }
}

/**
 * The coach Schedule (screen coach-02-schedule), as the web's Schedule shows
 * it: games and practices from today on with who's coming, their jobs and
 * expenses, tournaments above their games, and past games. An event opens its
 * page; adding, editing and tournaments open on the web until the forms are
 * in the app (schedule.staff).
 */
@Composable
fun CoachScheduleScreen(
    app: AppModel,
    model: CoachScheduleModel,
    list: LazyListState,
    padding: PaddingValues,
    topBar: @Composable () -> Unit,
    openEvent: (EventType, String, String) -> Unit,
) {
    val schedule by model.schedule.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val web: (String) -> Unit = { openWeb(context, app.client.web(it)) }
    var showPast by rememberSaveable { mutableStateOf(false) }

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = schedule
        when {
            loaded != null -> {
                var refreshing by remember { mutableStateOf(false) }
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = { scope.launch { refreshing = true; model.load(); refreshing = false } },
                    modifier = Modifier.weight(1f),
                ) {
                    LazyColumn(
                        state = list,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                        modifier = Modifier.fillMaxSize().testTag("coachSchedule"),
                    ) {
                        item(key = "header") { Header(loaded.webPaths, model.team.kind == TeamKind.Adult, web) }
                        if (loaded.upcoming.isEmpty()) item(key = "empty") { Empty(loaded, web) }
                        items(loaded.upcoming, key = { it.key }) { item ->
                            when (item) {
                                is TeamSchedule.Item.EventRow -> StaffEventRow(item.event, loaded.today) {
                                    openEvent(item.event.type, item.event.id, item.event.title)
                                }
                                is TeamSchedule.Item.TournamentRow -> TournamentRow(item.tournament) { web(item.tournament.webPath) }
                            }
                        }
                        if (loaded.past.isNotEmpty()) {
                            item(key = "pastHeader") {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .heightIn(min = 48.dp)
                                        .clickable { showPast = !showPast }
                                        .padding(horizontal = 4.dp)
                                        .testTag("pastGames"),
                                ) {
                                    Text("Past games", style = BtType.label, color = Palette.muted)
                                    Chip("${loaded.past.size}", ChipTone.Neutral)
                                    Spacer(Modifier.weight(1f))
                                    Icon(if (showPast) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown, contentDescription = null, tint = Palette.subtle)
                                }
                            }
                            if (showPast) item(key = "past") { PastGames(loaded.past, web) }
                        }
                    }
                }
            }
            loadError != null -> LoadFailed("Can't load the schedule", loadError!!, loading) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }
}

/** "Schedule", and Add: games, practices and tournaments, on the web for now. */
@Composable
private fun Header(paths: TeamSchedule.WebPaths?, adult: Boolean, web: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = 4.dp, top = 8.dp)) {
        Text("Schedule", style = BtType.display, color = Palette.ink, modifier = Modifier.weight(1f).semantics { heading() })
        Box {
            TextButton(onClick = { open = true }, modifier = Modifier.testTag("addMenu")) {
                Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("Add", style = BtType.label)
            }
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                listOfNotNull(
                    paths?.addGame?.let { Triple("Add a game", Icons.Outlined.SportsSoccer, it) },
                    paths?.addPractice?.let { Triple("Add a practice", Icons.Outlined.DirectionsRun, it) },
                    paths?.addTournament?.let { Triple("Add a tournament", Icons.Outlined.EmojiEvents, it) },
                    paths?.jobsByFamily?.let { Triple(if (adult) "Jobs by player" else "Jobs by family", Icons.Outlined.Handshake, it) },
                ).forEach { (title, icon, path) ->
                    DropdownMenuItem(
                        text = { Text(title) },
                        leadingIcon = { Icon(icon, null) },
                        trailingIcon = { Icon(Icons.Outlined.OpenInBrowser, contentDescription = "Opens on the web", tint = Palette.subtle, modifier = Modifier.size(18.dp)) },
                        onClick = { open = false; web(path) },
                    )
                }
            }
        }
    }
}

@Composable
private fun Empty(schedule: TeamSchedule, web: (String) -> Unit) {
    Card {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(20.dp)) {
            Text(if (schedule.past.isEmpty()) "Nothing scheduled yet" else "Nothing coming up", style = BtType.title, color = Palette.ink)
            Text(
                if (schedule.past.isEmpty()) "Schedule a game to start planning lineups, or add your practices." else "Everything scheduled is in the past.",
                style = BtType.body,
                color = Palette.muted,
            )
            schedule.webPaths?.addGame?.let { path -> RaisedButton("Add a game", onClick = { web(path) }) }
        }
    }
}

/** One game or practice: a coloured edge for its kind, its details, who's coming, jobs and expenses. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun StaffEventRow(event: TeamSchedule.Event, today: String, open: () -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    val game = event.type == EventType.Game
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(IntrinsicSize.Min)
            .elevation(1, shape)
            .clip(shape)
            .background(Palette.surface)
            .clickable(onClick = open)
            .testTag("staffEvent"),
    ) {
        Box(Modifier.width(4.dp).fillMaxHeight().background(if (game) Palette.game else Palette.practice))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.weight(1f).padding(14.dp)) {
            Box(Modifier.alpha(if (event.cancelled) 0.6f else 1f)) { DateTile(event.date, if (game) TileKind.Game else TileKind.Practice) }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(if (game) "GAME" else "PRACTICE", style = BtType.caption, color = if (game) Palette.game else Palette.practiceInk, modifier = Modifier.align(Alignment.CenterVertically))
                    when (event.homeAway) {
                        HomeAway.Home -> Chip("Home", ChipTone.Neutral)
                        HomeAway.Away -> Chip("Away", ChipTone.Neutral)
                        else -> {}
                    }
                    if (event.weekly) Chip("Weekly", ChipTone.Neutral)
                    if (event.cancelled) Chip("Cancelled", ChipTone.Danger)
                    else ScheduleFormat.relative(event.date, today)?.let { Chip(it, ChipTone.Primary) }
                }
                Text(
                    if (game) event.title else ScheduleFormat.longDate(event.date),
                    style = BtType.bodyStrong,
                    color = Palette.ink,
                    textDecoration = if (event.cancelled) TextDecoration.LineThrough else null,
                )
                if (game) Line(Icons.Outlined.CalendarToday, ScheduleFormat.longDate(event.date))
                Line(Icons.Outlined.AccessTime, ScheduleFormat.eventTime(event.type, event.time, event.endTime) ?: "Time TBD")
                ScheduleFormat.time(event.arriveBy)?.let { Line(Icons.Outlined.Timer, "Arrive $it") }
                event.location?.let { Line(Icons.Outlined.Place, it) }
                event.tournament?.let { Line(Icons.Outlined.EmojiEvents, "Part of ${it.name}") }
                event.familyNotes?.takeIf { it.isNotBlank() }?.let { Line(Icons.Outlined.Notes, it, maxLines = 2) }
                event.coachNotes?.takeIf { it.isNotBlank() }?.let { notes ->
                    Line(Icons.Outlined.Lock, notes, maxLines = 2, modifier = Modifier.semantics { contentDescription = "Coach notes, only staff see these: $notes" })
                }
                event.rsvps?.let { Line(Icons.Outlined.People, it.summary, strong = true) }
                event.jobs.forEach { Line(Icons.Outlined.Handshake, it.summary) }
                event.expenses.forEach { Line(Icons.Outlined.AttachMoney, "${it.name} · ${Money.format(it.cents)}") }
            }
            Box(Modifier.padding(top = 4.dp)) { RowChevron() }
        }
    }
}

@Composable
private fun Line(icon: ImageVector, text: String, modifier: Modifier = Modifier, maxLines: Int = Int.MAX_VALUE, strong: Boolean = false) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = modifier.semantics(mergeDescendants = true) {}) {
        Icon(icon, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(16.dp).padding(top = 2.dp))
        Text(text, style = BtType.small, color = if (strong) Palette.ink else Palette.muted, maxLines = maxLines, overflow = TextOverflow.Ellipsis)
    }
}

/** A tournament above its games; its page is on the web for now. */
@Composable
private fun TournamentRow(tournament: TeamSchedule.Tournament, open: () -> Unit) {
    val games = when (tournament.games) {
        0 -> null
        1 -> "1 game"
        else -> "${tournament.games} games"
    }
    Card {
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClickLabel = "Open on the web", onClick = open)
                .padding(14.dp)
                .semantics(mergeDescendants = true) {}
                .testTag("tournament"),
        ) {
            DateTile(tournament.startDate, TileKind.Other)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(Icons.Filled.EmojiEvents, contentDescription = null, tint = Palette.warning, modifier = Modifier.size(14.dp))
                    Text("TOURNAMENT", style = BtType.caption, color = Palette.warning)
                }
                Text(tournament.name, style = BtType.title, color = Palette.ink)
                Text(
                    listOfNotNull(ScheduleFormat.dateSpan(tournament.startDate, tournament.endDate), games, tournament.location).joinToString(" · "),
                    style = BtType.small,
                    color = Palette.muted,
                )
            }
            Icon(Icons.Outlined.OpenInBrowser, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(18.dp).padding(top = 4.dp))
        }
    }
}

/** Past games, the most recent first; each opens its lineup on the web. */
@Composable
private fun PastGames(games: List<TeamSchedule.PastGame>, web: (String) -> Unit) {
    Card(Modifier.animateContentSize()) {
        games.forEachIndexed { index, game ->
            if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 86.dp))
            val lineup = game.lineupPath
            Row(
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .then(if (lineup != null) Modifier.clickable(onClickLabel = "Open the lineup on the web") { web(lineup) } else Modifier)
                    .padding(horizontal = 20.dp, vertical = 10.dp)
                    .semantics(mergeDescendants = true) {},
            ) {
                DateTile(game.date, TileKind.Game)
                Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
                    Text(game.title, style = BtType.bodyStrong, color = Palette.ink)
                    Text(listOfNotNull(ScheduleFormat.shortDate(game.date), ScheduleFormat.time(game.time)).joinToString(" · "), style = BtType.small, color = Palette.muted)
                    game.location?.let { Text(it, style = BtType.small, color = Palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    game.coachNotes?.takeIf { it.isNotBlank() }?.let { Text(it, style = BtType.caption, color = Palette.subtle, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                }
                if (lineup != null) Icon(Icons.Outlined.OpenInBrowser, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(18.dp).padding(top = 4.dp))
            }
        }
    }
}
