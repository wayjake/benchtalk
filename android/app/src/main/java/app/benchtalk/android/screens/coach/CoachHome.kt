package app.benchtalk.android.screens.coach

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.FamilyRestroom
import androidx.compose.material.icons.outlined.Handshake
import androidx.compose.material.icons.outlined.OpenInBrowser
import androidx.compose.material.icons.outlined.PeopleOutline
import androidx.compose.material.icons.outlined.PhotoLibrary
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.launch
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Me
import app.benchtalk.android.api.StaffTeam
import app.benchtalk.android.api.TeamKind
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.Pick
import app.benchtalk.android.app.PushRoute
import app.benchtalk.android.app.Side
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.ScreenGround
import app.benchtalk.android.design.elevation
import app.benchtalk.android.screens.AccountMenu
import app.benchtalk.android.screens.openWeb
import app.benchtalk.android.screens.settings.BlockedPeopleScreen
import app.benchtalk.android.screens.settings.DeleteAccountScreen
import app.benchtalk.android.screens.settings.SettingsModel
import app.benchtalk.android.screens.settings.SettingsScreen

/** The coach side's tabs, in order (Decision 5, decided 2026-12-15). */
enum class CoachTab(val label: String, val icon: ImageVector, val webPath: String, val coming: String) {
    Home("Home", Icons.Filled.Home, "", ""),
    Schedule("Schedule", Icons.Filled.CalendarMonth, "games", "Who's coming, the jobs on each event, and adding and editing games and practices are coming to the app. Until then, they're on the web."),
    Messages("Messages", Icons.Filled.ChatBubble, "messages", "The team chat, your threads with families and announcements are coming to the app soon. Until then, they're on the web."),
    Finances("Finances", Icons.Filled.CreditCard, "finances", "Payments to confirm, expenses and invoices are coming to the app soon. Until then, they're on the web."),
    Team("Team", Icons.Filled.Groups, "", ""),
}

/** What one team's coach side keeps while the app runs (AppModel.keep, per team): the tab, pushed screens, models, scroll. */
private class CoachState(app: AppModel, team: StaffTeam) {
    val tab = mutableStateOf(CoachTab.Home)
    val stack = mutableStateListOf<Pushed>()
    val home = TeamHomeModel(app, team)
    val schedule = CoachScheduleModel(app, team)
    val homeList = LazyListState()
    val scheduleList = LazyListState()
}

/** A screen pushed over the tabs. Each keeps its model, so Back returns to it as it was. */
private sealed interface Pushed {
    data class Event(val model: StaffEventModel) : Pushed
    data class Remind(val model: RemindModel) : Pushed
    data class Settings(val model: SettingsModel) : Pushed
    data object Blocked : Pushed
    data object DeleteAccount : Pushed
}

/**
 * The coach side (Decision 5): Home · Schedule · Messages · Finances · Team,
 * with the team's name at the top opening the team switcher. A tab that isn't
 * in the app yet says so and opens the same page on the web, as on iOS.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CoachHome(app: AppModel, me: Me, team: StaffTeam) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val kept = app.keep("coach-${team.id}") { CoachState(app, team) }
    var tab by kept.tab
    val stack = kept.stack
    var switching by remember { mutableStateOf(false) }
    val pending by app.push.pending.collectAsStateWithLifecycle()
    val arrivals by app.push.arrivals.collectAsStateWithLifecycle()
    val eventsOn = app.isOn(FeatureId.ScheduleEvent)
    val canSwitchTeams = me.staff.size > 1 && app.isOn(FeatureId.AccountTeams)

    LaunchedEffect(team.code) { app.lastPick = Pick.Staff(team.code) }

    // Home and the Schedule load on show and on each return to the foreground
    LaunchedEffect(Unit) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            launch { kept.home.load() }
            if (eventsOn) launch { kept.schedule.load() }
        }
    }
    LaunchedEffect(arrivals) {
        if (arrivals > 0) {
            launch { kept.home.load() }
            if (eventsOn) launch { kept.schedule.load() }
        }
    }

    fun openEvent(type: EventType, id: String, title: String) {
        stack += Pushed.Event(StaffEventModel(app, team, type, id, title))
    }

    fun changed() {
        app.background.launch { kept.home.load() }
        if (eventsOn) app.background.launch { kept.schedule.load() }
    }

    // A tapped notification
    LaunchedEffect(pending) {
        val route = pending ?: return@LaunchedEffect
        when (route) {
            is PushRoute.Coach -> {
                if (route.teamCode != team.code && me.staff.any { it.code == route.teamCode }) {
                    // Another team's: switch to it, and that team's coach side opens the rest
                    app.pickTeam(route.teamCode)
                    return@LaunchedEffect
                }
                app.push.pending.value = null
                val event = route.event
                when {
                    route.teamCode != team.code -> openWeb(context, app.client.web(route.url))
                    route.rest.isEmpty() -> { stack.clear(); tab = CoachTab.Home }
                    event != null && eventsOn -> {
                        stack.clear()
                        tab = CoachTab.Schedule
                        openEvent(if (event.first == "game") EventType.Game else EventType.Practice, event.second, "")
                    }
                    route.rest == listOf("games") && eventsOn -> { stack.clear(); tab = CoachTab.Schedule }
                    else -> openWeb(context, app.client.web(route.url))
                }
            }
            is PushRoute.Web -> {
                app.push.pending.value = null
                openWeb(context, app.client.web(route.path))
            }
            else -> {
                // A family notification: the family side takes it when this person has one
                if (me.family.isNotEmpty() && app.canSwitchSides) {
                    app.show(Side.Family)
                } else {
                    app.push.pending.value = null
                }
            }
        }
    }

    val topBar: @Composable () -> Unit = {
        CoachTopBar(app, me, team, switchTeam = if (canSwitchTeams) ({ switching = true }) else null) {
            stack += Pushed.Settings(SettingsModel(app))
        }
    }

    AnimatedContent(
        targetState = stack.toList(),
        contentKey = { it.lastOrNull() },
        transitionSpec = {
            if (targetState.size >= initialState.size) slideInHorizontally { it } togetherWith fadeOut()
            else fadeIn() togetherWith slideOutHorizontally { it }
        },
        label = "pushed",
    ) { shown ->
        when (val top = shown.lastOrNull()) {
            is Pushed.Event -> StaffEventScreen(
                app, top.model,
                onBack = { stack.remove(top) },
                changed = ::changed,
                openRemind = { stack += Pushed.Remind(RemindModel(app, team, top.model.type, top.model.eventId)) },
            )
            is Pushed.Remind -> RemindScreen(app, top.model, adult = team.kind == TeamKind.Adult, onBack = { stack.remove(top) }, sent = { message ->
                stack.remove(top)
                (stack.lastOrNull() as? Pushed.Event)?.model?.reminded(message)
                changed()
            })
            is Pushed.Settings -> SettingsScreen(app, top.model, onBack = { stack.remove(top) }, openBlocked = { stack += Pushed.Blocked }, openDelete = { stack += Pushed.DeleteAccount })
            Pushed.Blocked -> BlockedPeopleScreen(app, onBack = { stack.remove(Pushed.Blocked) })
            Pushed.DeleteAccount -> DeleteAccountScreen(app, onBack = { stack.remove(Pushed.DeleteAccount) })
            null -> Scaffold(
                containerColor = Palette.canvas,
                bottomBar = {
                    NavigationBar(containerColor = Palette.surface, modifier = Modifier.elevation(2, RoundedCornerShape(0.dp))) {
                        CoachTab.entries.forEach { item ->
                            NavigationBarItem(
                                selected = tab == item,
                                onClick = { tab = item },
                                icon = { Icon(item.icon, contentDescription = null) },
                                label = { Text(item.label, style = BtType.caption, maxLines = 1) },
                                colors = NavigationBarItemDefaults.colors(
                                    selectedIconColor = Palette.primary,
                                    selectedTextColor = Palette.primary,
                                    indicatorColor = Palette.primarySoft,
                                    unselectedIconColor = Palette.muted,
                                    unselectedTextColor = Palette.muted,
                                ),
                                modifier = Modifier.testTag("tab-${item.name.lowercase()}"),
                            )
                        }
                    }
                },
            ) { padding ->
                Box(Modifier.fillMaxSize().background(ScreenGround)) {
                    when (tab) {
                        CoachTab.Home -> TeamHomeScreen(
                            app, kept.home, kept.homeList, padding, topBar,
                            eventsOn = eventsOn,
                            openEvent = ::openEvent,
                        )
                        CoachTab.Schedule ->
                            if (eventsOn) CoachScheduleScreen(app, kept.schedule, kept.scheduleList, padding, topBar, openEvent = ::openEvent)
                            else CoachWebTab(app, team, tab, padding, topBar)
                        CoachTab.Messages, CoachTab.Finances -> CoachWebTab(app, team, tab, padding, topBar)
                        CoachTab.Team -> TeamTab(app, team, padding, topBar)
                    }
                }
            }
        }
    }

    if (switching) {
        TeamSwitcher(me.staff, current = team.code, onDismiss = { switching = false }) { picked ->
            switching = false
            if (picked.code != team.code) app.pickTeam(picked.code)
        }
    }
}

/** The team at the left (opening the switcher when there's more than one), the menu at the right. */
@Composable
private fun CoachTopBar(app: AppModel, me: Me, team: StaffTeam, switchTeam: (() -> Unit)?, openSettings: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().statusBarsPadding().padding(start = 12.dp, end = 4.dp, top = 4.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier
                .weight(1f)
                .heightIn(min = 48.dp)
                .then(if (switchTeam != null) Modifier.clickable(onClickLabel = "Switch team", onClick = switchTeam) else Modifier)
                .padding(horizontal = 4.dp)
                .testTag(if (switchTeam != null) "teamSwitcher" else "teamName"),
        ) {
            TeamTile(team.name, 32.dp)
            Text(team.name, style = BtType.bodyStrong, color = Palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            if (switchTeam != null) Icon(Icons.Filled.KeyboardArrowDown, contentDescription = null, tint = Palette.muted)
        }
        AccountMenu(app, me, Side.Staff, openSettings)
    }
}

/** Two initials on a soft square, for a team. */
@Composable
fun TeamTile(name: String, size: Dp = 40.dp) {
    val initials = name.split(' ').filter { it.isNotBlank() }.take(2).joinToString("") { it.first().uppercase() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.size(size).background(Palette.primarySoft, RoundedCornerShape(size / 3.4f)),
    ) { Text(initials, style = if (size < 36.dp) BtType.caption else BtType.label, color = Palette.primaryInk) }
}

/** Every team they coach (archived ones aren't listed: /me leaves them out). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TeamSwitcher(teams: List<StaffTeam>, current: String, onDismiss: () -> Unit, pick: (StaffTeam) -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = Palette.surface) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 16.dp)) {
            Text("Your teams", style = BtType.title, color = Palette.ink, modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp).semantics { heading() })
            teams.forEach { team ->
                val isCurrent = team.code == current
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 60.dp)
                        .clickable { pick(team) }
                        .padding(horizontal = 24.dp, vertical = 8.dp)
                        .semantics { selected = isCurrent }
                        .testTag("team-${team.code}"),
                ) {
                    TeamTile(team.name)
                    Column(Modifier.weight(1f)) {
                        Text(team.name, style = BtType.bodyStrong, color = Palette.ink)
                        if (team.detail.isNotEmpty()) Text(team.detail, style = BtType.small, color = Palette.muted)
                    }
                    if (isCurrent) Icon(Icons.Filled.Check, contentDescription = "Current team", tint = Palette.primary)
                }
            }
        }
    }
}

/** A coach tab that isn't in the app yet: what's coming, and the page on the web. */
@Composable
private fun CoachWebTab(app: AppModel, team: StaffTeam, tab: CoachTab, padding: PaddingValues, topBar: @Composable () -> Unit) {
    val context = LocalContext.current
    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        Column(
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
        ) {
            Heading(tab.label, Modifier.padding(start = 4.dp, top = 8.dp))
            Card {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp), modifier = Modifier.padding(20.dp)) {
                    Chip("On its way", ChipTone.Primary, tab.icon)
                    Text(tab.coming, style = BtType.body, color = Palette.ink)
                    PrimaryButton(
                        "Open on the web",
                        onClick = { openWeb(context, app.client.web("dashboard/team/${team.code}/${tab.webPath}")) },
                        modifier = Modifier.testTag("openWeb"),
                    )
                }
            }
        }
    }
}

/** The Team tab: the team's pages, each on the web until it's in the app. */
@Composable
private fun TeamTab(app: AppModel, team: StaffTeam, padding: PaddingValues, topBar: @Composable () -> Unit) {
    val context = LocalContext.current
    val adult = team.kind == TeamKind.Adult
    data class Row(val title: String, val detail: String, val icon: ImageVector, val path: String)
    val rows = listOf(
        Row("Roster", "Players, photos and positions", Icons.Outlined.PeopleOutline, "roster"),
        Row(if (adult) "Players on the app" else "Families", if (adult) "Invite players and see who's joined" else "Invite families and see who's joined", Icons.Outlined.FamilyRestroom, "families"),
        Row("Tasks", "Forms, fees and sign-ups", Icons.Outlined.Checklist, "tasks"),
        Row(if (adult) "Jobs by player" else "Jobs by family", "Who's done what, and who's signed up", Icons.Outlined.Handshake, "jobs"),
        Row("Feed", "The team's photos and videos", Icons.Outlined.PhotoLibrary, "feed"),
        Row("Team settings", "Details, arrival times and staff", Icons.Outlined.Settings, "settings"),
    )
    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        Column(
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp),
        ) {
            Heading("Team", Modifier.padding(start = 4.dp, top = 8.dp))
            Card {
                rows.forEachIndexed { index, row ->
                    if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 60.dp))
                    androidx.compose.foundation.layout.Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 60.dp)
                            .clickable(onClickLabel = "Open on the web") { openWeb(context, app.client.web("dashboard/team/${team.code}/${row.path}")) }
                            .padding(horizontal = 16.dp, vertical = 12.dp)
                            .semantics(mergeDescendants = true) {}
                            .testTag("team-${row.path}"),
                    ) {
                        Icon(row.icon, contentDescription = null, tint = Palette.primary, modifier = Modifier.size(24.dp))
                        Column(Modifier.weight(1f)) {
                            Text(row.title, style = BtType.bodyStrong, color = Palette.ink)
                            Text(row.detail, style = BtType.small, color = Palette.muted)
                        }
                        Icon(Icons.Outlined.OpenInBrowser, contentDescription = null, tint = Palette.subtle, modifier = Modifier.size(18.dp))
                    }
                }
            }
            Text("These open on the web until they're in the app.", style = BtType.caption, color = Palette.subtle, modifier = Modifier.padding(horizontal = 4.dp))
        }
    }
}

/** The chevron used on rows that open a screen. */
@Composable
internal fun RowChevron() {
    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = Palette.subtle)
}
