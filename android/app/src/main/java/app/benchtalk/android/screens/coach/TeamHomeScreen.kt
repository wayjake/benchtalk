package app.benchtalk.android.screens.coach

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Campaign
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material.icons.outlined.People
import androidx.compose.material.icons.outlined.PersonAdd
import androidx.compose.material.icons.outlined.PersonOutline
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiError
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.HomeAway
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.TeamHome
import app.benchtalk.android.api.teamHome
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.RaisedButton
import app.benchtalk.android.screens.UpdateAvailableCard
import app.benchtalk.android.screens.family.DateTile
import app.benchtalk.android.screens.family.LoadFailed
import app.benchtalk.android.screens.family.ScheduleFormat
import app.benchtalk.android.screens.family.TileKind
import app.benchtalk.android.screens.openWeb
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** A team's Home for staff (schedule.overview). */
class TeamHomeModel(private val app: AppModel, val team: StaffTeam) {
    private val _home = MutableStateFlow<TeamHome?>(null)
    val home: StateFlow<TeamHome?> = _home.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)

    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.teamHome(team.id) }
            if (_home.value != fresh) _home.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_home.value == null) loadError.value = failure.message
            // Taken off the team's staff since: /me no longer lists it, and the coach side moves on
            if (failure.code == ApiError.Code.NotFound) app.refresh()
        } finally {
            loading.value = false
        }
    }
}

/**
 * Home, as the web's overview shows it: the next game with its lineup and
 * RSVPs, Needs you, the next two weeks and the roster. Needs you rows and the
 * roster open on the web until their screens are in the app.
 */
@Composable
fun TeamHomeScreen(
    app: AppModel,
    model: TeamHomeModel,
    list: LazyListState,
    padding: PaddingValues,
    topBar: @Composable () -> Unit,
    eventsOn: Boolean,
    openEvent: (EventType, String, String) -> Unit,
) {
    val home by model.home.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val web: (String) -> Unit = { path -> openWeb(context, app.client.web(path)) }
    val teamWeb: (String) -> Unit = { path -> web("dashboard/team/${model.team.code}/$path") }

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = home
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
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 24.dp),
                        modifier = Modifier.fillMaxSize().testTag("coachHome"),
                    ) {
                        if (app.updateAvailable) item(key = "update") { UpdateAvailableCard(app) }
                        item(key = "next") { NextGameCard(loaded, eventsOn, openEvent, teamWeb) }
                        item(key = "needs") { NeedsYouCard(loaded.needsYou) { web(it.webPath) } }
                        if (loaded.comingUp.isNotEmpty() || loaded.laterGames.isNotEmpty()) {
                            item(key = "coming") { ComingUpCard(loaded, eventsOn, openEvent) }
                        }
                        item(key = "roster") { RosterCard(loaded.roster) { teamWeb("roster") } }
                    }
                }
            }
            loadError != null -> LoadFailed("Can't load ${model.team.name}", loadError!!, loading) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }
}

@Composable
private fun NextGameCard(home: TeamHome, eventsOn: Boolean, openEvent: (EventType, String, String) -> Unit, teamWeb: (String) -> Unit) {
    val game = home.nextGame
    Card {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(20.dp)) {
            if (game == null) {
                Text("No games coming up", style = BtType.title, color = Palette.ink)
                Text(
                    if (home.hasPastGames) "Every scheduled game is in the past." else "Schedule a game to start planning lineups.",
                    style = BtType.body,
                    color = Palette.muted,
                )
                RaisedButton("Add a game", onClick = { teamWeb("games/new") })
                return@Column
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Next game", style = BtType.label, color = Palette.primary)
                ScheduleFormat.relative(game.date, home.today)?.let { Text("· $it", style = BtType.label, color = Palette.ink) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                DateTile(game.date, TileKind.Game)
                Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(game.title, style = BtType.title, color = Palette.ink, modifier = Modifier.weight(1f, fill = false))
                        when (game.homeAway) {
                            HomeAway.Home -> Chip("Home", ChipTone.Primary)
                            HomeAway.Away -> Chip("Away", ChipTone.Neutral)
                            else -> {}
                        }
                    }
                    Text(listOfNotNull(ScheduleFormat.longDate(game.date), ScheduleFormat.time(game.time)).joinToString(" · "), style = BtType.small, color = Palette.muted)
                    ScheduleFormat.time(game.arriveBy)?.let { IconLine(Icons.Outlined.Timer, "Arrive $it", Palette.ink, Modifier.testTag("nextGameArrive")) }
                    game.field?.let { IconLine(Icons.Outlined.Place, it, Palette.muted) }
                }
            }
            LineupProgress(game.plannedQuarters.orEmpty().toSet(), game.lineup ?: "Not started")
            game.rsvps?.let { IconLine(Icons.Outlined.People, it.summary, Palette.ink, Modifier.testTag("nextGameRsvps")) }
            if (eventsOn) {
                RaisedButton(
                    "Who's coming and jobs",
                    onClick = { openEvent(EventType.Game, game.id, game.title) },
                    modifier = Modifier.fillMaxWidth().testTag("nextGameEvent"),
                )
            }
            RaisedButton("Plan the lineup", onClick = { teamWeb("games/${game.id}/lineup") }, modifier = Modifier.fillMaxWidth().testTag("nextGameLineup"))
        }
    }
}

@Composable
private fun IconLine(icon: ImageVector, text: String, color: androidx.compose.ui.graphics.Color, modifier: Modifier = Modifier) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = modifier.semantics(mergeDescendants = true) {}) {
        Icon(icon, contentDescription = null, tint = Palette.muted, modifier = Modifier.size(16.dp))
        Text(text, style = BtType.small, color = color)
    }
}

/** One segment per quarter, green once it has players on the field. */
@Composable
private fun LineupProgress(planned: Set<Int>, label: String) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.clearAndSetSemantics { contentDescription = "Lineup: $label" }) {
        Row {
            Text("Lineup", style = BtType.label, color = Palette.ink, modifier = Modifier.weight(1f))
            Text(label, style = BtType.small, color = Palette.muted)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            (1..4).forEach { quarter ->
                val done = quarter in planned
                Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(6.dp)
                            .background(if (done) Palette.success else Palette.surface2, CircleShape)
                            .then(if (done) Modifier else Modifier.border(1.dp, Palette.line, CircleShape)),
                    )
                    Text("Q$quarter", style = BtType.caption, color = if (done) Palette.success else Palette.subtle)
                }
            }
        }
    }
}

/** What's waiting on this staff member; each opens on the web for now. */
@Composable
private fun NeedsYouCard(items: List<TeamHome.NeedsYou>, open: (TeamHome.NeedsYou) -> Unit) {
    Card {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 4.dp),
        ) {
            Text("Needs you", style = BtType.label, color = Palette.muted, modifier = Modifier.semantics { heading() })
            if (items.isNotEmpty()) Chip("${items.size}", ChipTone.Primary)
        }
        if (items.isEmpty()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, bottom = 16.dp, top = 4.dp),
            ) {
                Icon(Icons.Outlined.CheckCircle, contentDescription = null, tint = Palette.success, modifier = Modifier.size(20.dp))
                Text("You're all caught up.", style = BtType.body, color = Palette.muted)
            }
            return@Card
        }
        items.forEachIndexed { index, item ->
            if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 56.dp))
            Row(
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 56.dp)
                    .clickable(onClickLabel = "Open on the web") { open(item) }
                    .padding(horizontal = 20.dp, vertical = 12.dp)
                    .semantics(mergeDescendants = true) {}
                    .testTag("needsYou"),
            ) {
                Icon(
                    item.icon,
                    contentDescription = null,
                    tint = if (item.kind == TeamHome.NeedsYou.Kind.Unmatched) Palette.warning else Palette.primary,
                    modifier = Modifier.size(22.dp),
                )
                Column(Modifier.weight(1f)) {
                    Text(item.title, style = BtType.bodyStrong, color = Palette.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    item.detail?.let { Text(it, style = BtType.small, color = Palette.muted, maxLines = 2, overflow = TextOverflow.Ellipsis) }
                }
                Icon(Icons.Outlined.OpenInBrowser, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(18.dp))
            }
        }
        Spacer(Modifier.height(6.dp))
    }
}

private val TeamHome.NeedsYou.icon: ImageVector
    get() = when (kind) {
        TeamHome.NeedsYou.Kind.Unread, TeamHome.NeedsYou.Kind.MoreUnread -> Icons.Outlined.ChatBubbleOutline
        TeamHome.NeedsYou.Kind.Announcement -> Icons.Outlined.Campaign
        TeamHome.NeedsYou.Kind.Unmatched -> Icons.Outlined.Email
        TeamHome.NeedsYou.Kind.Invite -> Icons.Outlined.PersonAdd
        else -> Icons.Outlined.PersonOutline
    }

/** A row of Coming up: the next two weeks, then later games not already in them. */
private data class ComingRow(
    val key: String,
    val date: String,
    val kind: TileKind,
    val title: String,
    val whenText: String,
    val place: String?,
    val rsvps: String?,
    val type: EventType,
    val id: String,
)

private fun rows(home: TeamHome): List<ComingRow> {
    val listed = home.comingUp.filter { it.type == EventType.Game }.map { it.id }.toSet()
    val near = home.comingUp.map { event ->
        ComingRow(
            key = event.key,
            date = event.date,
            kind = if (event.type == EventType.Practice) TileKind.Practice else TileKind.Game,
            title = event.title,
            whenText = listOfNotNull(
                ScheduleFormat.shortDate(event.date),
                ScheduleFormat.timeRange(event.time, event.endTime),
                ScheduleFormat.time(event.arriveBy)?.let { "Arrive $it" },
            ).joinToString(" · "),
            place = event.location,
            rsvps = event.rsvps?.summary,
            type = event.type,
            id = event.id,
        )
    }
    val far = home.laterGames.filter { it.id !in listed }.map { game ->
        ComingRow(
            key = "later-${game.id}",
            date = game.date,
            kind = TileKind.Game,
            title = game.title,
            whenText = listOfNotNull(ScheduleFormat.shortDate(game.date), ScheduleFormat.time(game.time)).joinToString(" · "),
            place = game.field,
            rsvps = null,
            type = EventType.Game,
            id = game.id,
        )
    }
    return near + far
}

/** The next two weeks of games and practices, with who's answered. */
@Composable
private fun ComingUpCard(home: TeamHome, eventsOn: Boolean, openEvent: (EventType, String, String) -> Unit) {
    val rows = remember(home) { rows(home) }
    Card {
        Text(
            "Coming up",
            style = BtType.label,
            color = Palette.muted,
            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 4.dp).semantics { heading() },
        )
        rows.forEachIndexed { index, row ->
            if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 86.dp))
            val opens = eventsOn && row.type != EventType.Unknown
            Row(
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .then(if (opens) Modifier.clickable { openEvent(row.type, row.id, row.title) } else Modifier)
                    .padding(horizontal = 20.dp, vertical = 10.dp)
                    .semantics(mergeDescendants = true) {}
                    .testTag("comingUp"),
            ) {
                DateTile(row.date, row.kind)
                Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
                    Text(row.title, style = BtType.bodyStrong, color = Palette.ink)
                    Text(row.whenText, style = BtType.small, color = Palette.muted)
                    row.place?.let { Text(it, style = BtType.small, color = Palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    row.rsvps?.let { Text(it, style = BtType.caption, color = Palette.subtle) }
                }
                if (opens) Box(Modifier.padding(top = 4.dp)) { RowChevron() }
            }
        }
        Spacer(Modifier.height(6.dp))
    }
}

/** How many players, and their names; opens the Roster on the web. */
@Composable
private fun RosterCard(players: List<TeamHome.Player>, open: () -> Unit) {
    Card {
        Column(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClickLabel = "Open on the web", onClick = open)
                .padding(20.dp)
                .testTag("homeRoster"),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Roster", style = BtType.label, color = Palette.muted)
                Chip("${players.size}", ChipTone.Neutral)
                Spacer(Modifier.weight(1f))
                Icon(Icons.Outlined.OpenInBrowser, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(18.dp))
            }
            if (players.isEmpty()) {
                Text("No players yet. Add them on the web.", style = BtType.body, color = Palette.muted)
            } else {
                Text(
                    players.joinToString(", ") { player -> player.jerseyNumber?.let { "${player.name} #$it" } ?: player.name },
                    style = BtType.small,
                    color = Palette.ink,
                    maxLines = 4,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
