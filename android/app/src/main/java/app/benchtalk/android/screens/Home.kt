package app.benchtalk.android.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Warning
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.BuildConfig
import app.benchtalk.android.api.ClientStatus
import app.benchtalk.android.api.FamilyKid
import app.benchtalk.android.api.Me
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.Pick
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.CenteredMessage
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Lockup
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.QuietButton
import app.benchtalk.android.design.RaisedButton
import app.benchtalk.android.design.SafeContent
import app.benchtalk.android.design.ScreenGround
import kotlinx.coroutines.launch
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Signed in: where to start, from /me. "Coaching" lists the teams in `staff`,
 * "Your family" the kids in `family`. Until each side is built in the app, a
 * pick opens the same place on the web (Phase 0, like iOS 0.1.0).
 */
@Composable
fun HomeScreen(model: AppModel, me: Me) {
    var picked by rememberSaveable(stateSaver = PickSaver) { mutableStateOf<Pick?>(null) }
    val open = picked
    if (open != null) {
        PickedScreen(model, open, me, onBack = { picked = null })
        BackHandler { picked = null }
        return
    }

    val scope = rememberCoroutineScope()
    val config by model.config.collectAsStateWithLifecycle()
    var refreshing by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().background(ScreenGround).padding(SafeContent)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 4.dp),
        ) {
            Lockup(tile = 32.dp)
            Spacer(Modifier.weight(1f))
            AccountMenu(model)
        }
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    refreshing = true
                    model.refresh()
                    refreshing = false
                }
            },
            modifier = Modifier.weight(1f),
        ) {
            Column(
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 24.dp),
            ) {
                Column(Modifier.padding(horizontal = 4.dp, vertical = 8.dp)) {
                    Heading(me.user.firstName?.let { "Hi, $it" } ?: "Hi there")
                    Text("Where do you want to start?", style = BtType.body, color = Palette.muted)
                }

                if (config?.client?.status == ClientStatus.UpdateAvailable) UpdateAvailableCard(model)

                if (me.staff.isNotEmpty()) {
                    PickSection("Coaching") {
                        me.staff.forEach { team ->
                            PickRow(team.name, team.detail, InitialsTile(team.name)) { picked = Pick.Staff(team.code) }
                        }
                    }
                }
                if (me.family.isNotEmpty()) {
                    PickSection("Your family") {
                        me.family.forEach { kid ->
                            PickRow(kid.title, kid.detail, InitialsTile(kid.name, round = true)) {
                                picked = Pick.Family(kid.playerId, kid.teamCode)
                            }
                        }
                    }
                }

                ConnectionCard(model)

                RaisedButton(
                    "Sign out",
                    onClick = { scope.launch { model.signOut() } },
                    modifier = Modifier.padding(top = 8.dp).testTag("signOut"),
                )
            }
        }
    }
}

private val PickSaver = androidx.compose.runtime.saveable.Saver<Pick?, String>(
    save = { it?.raw ?: "" },
    restore = { Pick.parse(it) },
)

/** "Riverside Rockets", and the last day for a guest: "Riverside Rockets · Guest until Dec 20". */
private val FamilyKid.detail: String
    get() {
        val day = guestLastDay ?: return teamName
        return "$teamName · Guest until ${day.format(DateTimeFormatter.ofPattern("MMM d"))}"
    }

@Composable
private fun PickSection(title: String, content: @Composable ColumnScope.() -> Unit) {
    Card {
        Text(
            title,
            style = BtType.label,
            color = Palette.muted,
            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 4.dp).semantics { heading() },
        )
        content()
        Spacer(Modifier.heightIn(min = 6.dp))
    }
}

/** A row in a card: a tile, a title and a line under it, a chevron. */
@Composable
private fun PickRow(title: String, detail: String, tile: @Composable () -> Unit, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 10.dp),
    ) {
        tile()
        Column(Modifier.weight(1f)) {
            Text(title, style = BtType.bodyStrong, color = Palette.ink)
            if (detail.isNotEmpty()) Text(detail, style = BtType.small, color = Palette.muted)
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = Palette.subtle)
    }
}

/** Two initials on a soft tile; round for people, square for teams. */
private fun InitialsTile(name: String, round: Boolean = false): @Composable () -> Unit = {
    val initials = name.split(' ').filter { it.isNotBlank() }.take(2).joinToString("") { it.first().uppercase() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(40.dp)
            .background(Palette.primarySoft, if (round) CircleShape else RoundedCornerShape(12.dp)),
    ) { Text(initials, style = BtType.label, color = Palette.primaryInk) }
}

/** The menu, top right: the legal links and signing out. Settings and the side switch come with Phase 1. */
@Composable
private fun AccountMenu(model: AppModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    val config by model.config.collectAsStateWithLifecycle()
    val links = config?.links
    Box {
        IconButton(onClick = { open = true }, modifier = Modifier.testTag("menu")) {
            Icon(Icons.Filled.Menu, contentDescription = "Menu", tint = Palette.ink)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            links?.privacy?.let { url -> DropdownMenuItem(text = { Text("Privacy policy") }, onClick = { open = false; openWeb(context, url) }) }
            links?.terms?.let { url -> DropdownMenuItem(text = { Text("Terms") }, onClick = { open = false; openWeb(context, url) }) }
            links?.support?.let { url -> DropdownMenuItem(text = { Text("Help and support") }, onClick = { open = false; openWeb(context, url) }) }
            if (links != null) HorizontalDivider(color = Palette.line)
            DropdownMenuItem(
                text = { Text("Sign out", color = Palette.danger) },
                leadingIcon = { Icon(Icons.AutoMirrored.Filled.ExitToApp, contentDescription = null, tint = Palette.danger) },
                onClick = {
                    open = false
                    scope.launch { model.signOut() }
                },
            )
        }
    }
}

/** What the app knows about the server and this device, for checking a build against a server. */
@Composable
private fun ConnectionCard(model: AppModel) {
    val config by model.config.collectAsStateWithLifecycle()
    val updateAvailable = config?.client?.status == ClientStatus.UpdateAvailable
    val rows = buildList {
        add("Server" to (config?.api?.let { "API v${it.version}" } ?: "Unknown"))
        add("This app" to model.client.label)
        config?.let { c -> add("Features on" to "${c.features.count { (_, on) -> on }} of ${c.features.size}") }
        model.tokenExpires?.let {
            val day = it.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
            add("Signed in on this phone until" to day)
        }
        if (BuildConfig.DEBUG) add("Talking to" to model.client.apiBase)
    }
    Card {
        Column(Modifier.padding(horizontal = 20.dp, vertical = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(bottom = 6.dp)) {
                Text("Connection", style = BtType.bodyStrong, color = Palette.ink, modifier = Modifier.weight(1f))
                if (updateAvailable) {
                    Chip("Update available", ChipTone.Warning, Icons.Filled.Warning)
                } else {
                    Chip("Up to date", ChipTone.Success, Icons.Filled.Check)
                }
            }
            rows.forEach { (label, value) ->
                Row(Modifier.padding(vertical = 3.dp).semantics(mergeDescendants = true) {}) {
                    Text(label, style = BtType.small, color = Palette.muted, modifier = Modifier.weight(1f))
                    Spacer(Modifier.width(8.dp))
                    Text(value, style = BtType.label, color = Palette.ink, textAlign = TextAlign.End)
                }
            }
        }
    }
}

/** A newer build is out; this one still works. */
@Composable
internal fun UpdateAvailableCard(model: AppModel) {
    val context = LocalContext.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(Palette.primarySoft, RoundedCornerShape(20.dp))
            .padding(16.dp),
    ) {
        Icon(Icons.Filled.Info, contentDescription = null, tint = Palette.primary)
        Column(Modifier.weight(1f)) {
            Text("A new version is out", style = BtType.bodyStrong, color = Palette.ink)
            Text("Update when you have a minute.", style = BtType.small, color = Palette.muted)
        }
        val config by model.config.collectAsStateWithLifecycle()
        config?.client?.storeUrl?.let { store ->
            TextButton(onClick = { openOutside(context, store) }) { Text("Update", style = BtType.label) }
        }
    }
}

/** Where a pick leads until that side is in the app: it says so and opens the same place on the web. */
@Composable
private fun PickedScreen(model: AppModel, pick: Pick, me: Me, onBack: () -> Unit) {
    val context = LocalContext.current
    LaunchedEffect(pick) { model.lastPick = pick }
    val (title, url, message) = when (pick) {
        is Pick.Staff -> Triple(
            me.staff.firstOrNull { it.code == pick.teamCode }?.name ?: "Your team",
            model.client.web("dashboard/team/${pick.teamCode}"),
            "Coaching in the app comes after the family side: schedule, messages, roster and finances. Until then, everything is on the web.",
        )
        is Pick.Family -> Triple(
            me.family.firstOrNull { it.playerId == pick.playerId && it.teamCode == pick.teamCode }?.title ?: "Your family",
            model.client.web("family"),
            "The schedule with RSVPs, messages, the feed, to-dos and finances are coming to the app next. Until then, they're on the web.",
        )
    }
    Column(Modifier.fillMaxSize().background(ScreenGround).padding(SafeContent)) {
        IconButton(onClick = onBack, modifier = Modifier.padding(start = 4.dp)) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
        ) {
            Heading(title)
            Card {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp), modifier = Modifier.padding(20.dp)) {
                    Chip("On its way", ChipTone.Primary)
                    Text(message, style = BtType.body, color = Palette.ink)
                    PrimaryButton("Open on the web", onClick = { openWeb(context, url) }, modifier = Modifier.testTag("openWeb"))
                }
            }
        }
    }
}

/** Signed in, but on no team's staff and with no kids yet. */
@Composable
fun NothingYetScreen(model: AppModel, me: Me) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var checking by remember { mutableStateOf(false) }
    CenteredMessage(
        icon = Icons.Filled.Info,
        title = "Nothing here yet",
        message = "You're signed in as ${me.user.email}, but no team has you on its roster or staff yet. Ask your coach to add this email, or start a team of your own.",
    ) {
        PrimaryButton("Check again", busy = checking, onClick = {
            scope.launch {
                checking = true
                model.refresh()
                checking = false
            }
        })
        RaisedButton("Start a team", onClick = { openWeb(context, model.client.web("user/signup")) })
        QuietButton("Sign out", onClick = { scope.launch { model.signOut() } })
    }
}
