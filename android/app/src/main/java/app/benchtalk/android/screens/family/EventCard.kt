package app.benchtalk.android.screens.family

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.SportsSoccer
import androidx.compose.material.icons.filled.DirectionsRun
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Cancel
import androidx.compose.material.icons.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Notes
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material.icons.outlined.VolunteerActivism
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.EventChange
import app.benchtalk.android.api.EventJob
import app.benchtalk.android.api.EventPlayer
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.HomeAway
import app.benchtalk.android.api.RsvpStatus
import app.benchtalk.android.api.ScheduleEvent
import app.benchtalk.android.api.ScheduleKid
import app.benchtalk.android.api.TeamKind
import app.benchtalk.android.api.Tournament
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.elevation
import app.benchtalk.android.screens.openOutside
import kotlinx.coroutines.launch
import java.net.URLEncoder

// One game or practice on the family schedule (screen family-01-schedule in
// the UX flows; the iOS EventCard). The next game is the same card on plum
// (`hero`); the rest are white.

/** The colours a card's text and controls use: plum hero or white card. */
data class CardInk(val ink: Color, val muted: Color, val hero: Boolean) {
    companion object {
        val Card = CardInk(Palette.ink, Palette.muted, hero = false)
        val OnHero = CardInk(Palette.onGame, Palette.onGame.copy(alpha = 0.88f), hero = true)
    }
}

private val GameGradient get() = Brush.linearGradient(listOf(Palette.game, lerp(Palette.game, Palette.ink, 0.2f)))

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun EventCard(
    event: ScheduleEvent,
    kids: List<ScheduleKid>,
    today: String,
    teamName: String?,
    rsvpOn: Boolean,
    jobsOn: Boolean,
    model: ScheduleModel,
    hero: Boolean = false,
) {
    val ink = if (hero) CardInk.OnHero else CardInk.Card
    val shape = RoundedCornerShape(if (hero) 24.dp else 20.dp)
    val game = event.type == EventType.Game
    Column(
        Modifier
            .fillMaxWidth()
            .alpha(if (event.cancelled) 0.75f else 1f)
            .elevation(if (hero) 2 else 1, shape)
            .clip(shape)
            .then(if (hero) Modifier.background(GameGradient) else Modifier.background(Palette.surface))
            // The card's kind as an edge, so it reads as one event top to bottom (as on the web)
            .drawBehind { if (!hero) drawRect(if (game) Palette.game else Palette.practice, size = Size(4.dp.toPx(), size.height)) }
            .testTag("event-${event.key}"),
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.padding(if (hero) 18.dp else 16.dp).semantics(mergeDescendants = true) {},
        ) {
            DateTile(event.date, if (game) TileKind.Game else TileKind.Practice, onHero = hero)
            Summary(event, today, teamName, ink)
        }
        if (jobsOn && event.jobs.isNotEmpty()) JobsSection(event, ink, model)
        if (rsvpOn && !event.cancelled && event.players.isNotEmpty()) RsvpSection(event, kids, ink, model)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Summary(event: ScheduleEvent, today: String, teamName: String?, ink: CardInk) {
    val game = event.type == EventType.Game
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                val kindInk = if (ink.hero) ink.ink else if (game) Palette.game else Palette.practice
                Icon(if (game) Icons.Filled.SportsSoccer else Icons.Filled.DirectionsRun, null, tint = kindInk, modifier = Modifier.size(14.dp))
                Text(if (game) "GAME" else "PRACTICE", style = BtType.caption, color = kindInk)
            }
            if (teamName != null) Text(teamName, style = BtType.caption, color = ink.muted)
            if (game && event.homeAway != null && event.homeAway != HomeAway.Unknown) {
                SmallChip(if (event.homeAway == HomeAway.Home) "Home" else "Away", Tone.Neutral)
            }
            val soon = ScheduleFormat.relative(event.date, today)
            if (event.cancelled) SmallChip("Cancelled", Tone.Danger)
            else if (soon != null) SmallChip(soon, Tone.Primary)
            if (event.changes.isNotEmpty()) SmallChip("Changed", Tone.Warning)
        }
        Text(
            if (game) event.title else ScheduleFormat.longDate(event.date),
            style = BtType.title,
            color = ink.ink,
            textDecoration = if (event.cancelled) TextDecoration.LineThrough else null,
        )
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            val dateChange = event.change(EventChange.Field.Date)
            if (dateChange?.was != null) {
                Detail(Icons.Outlined.CalendarMonth, ink) { WasNow(null, ScheduleFormat.shortDate(dateChange.was!!), ScheduleFormat.shortDate(event.date), ink) }
            } else if (game) {
                Detail(Icons.Outlined.CalendarMonth, ink) { DetailText(ScheduleFormat.longDate(event.date), ink) }
            }
            Detail(Icons.Filled.Schedule, ink) {
                val now = ScheduleFormat.eventTime(event.type, event.time, event.endTime) ?: "Time TBD"
                val change = event.change(EventChange.Field.Time)
                if (change != null) WasNow(null, ScheduleFormat.eventTime(event.type, change.was, change.wasEnd) ?: "Time TBD", now, ink)
                else DetailText(now, ink)
            }
            val arriveChange = event.change(EventChange.Field.ArriveBy)
            if (event.arriveBy != null || arriveChange != null) {
                Detail(Icons.Outlined.Timer, ink) {
                    val now = ScheduleFormat.time(event.arriveBy)
                    when {
                        arriveChange != null && now != null -> WasNow("Arrive by", ScheduleFormat.time(arriveChange.was), now, ink)
                        arriveChange != null -> ScheduleFormat.time(arriveChange.was)?.let { was ->
                            Text(
                                "Arrive by $was",
                                style = BtType.label,
                                color = ink.ink,
                                textDecoration = TextDecoration.LineThrough,
                                modifier = Modifier.semantics { contentDescription = "No arrival time now, was $was" },
                            )
                        }
                        now != null -> Text("Arrive by $now", style = BtType.label, color = ink.ink)
                    }
                }
            }
            val placeChange = event.change(EventChange.Field.Location)
            if (event.location != null || placeChange != null) {
                Detail(Icons.Outlined.Place, ink) {
                    val now = event.location ?: "Place to be set"
                    if (placeChange != null) WasNow(null, placeChange.was, now, ink)
                    else if (event.location != null) MapLink(now, ink)
                    else DetailText(now, ink)
                }
            }
            event.tournament?.let { tournament -> Detail(Icons.Filled.EmojiEvents, ink) { DetailText("Part of ${tournament.name}", ink) } }
            event.notes?.takeIf { it.isNotBlank() }?.let { notes -> Detail(Icons.Outlined.Notes, ink) { DetailText(notes, ink) } }
        }
    }
}

@Composable
private fun Detail(icon: ImageVector, ink: CardInk, content: @Composable () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Top) {
        Icon(icon, contentDescription = null, tint = ink.muted, modifier = Modifier.padding(top = 2.dp).size(16.dp))
        Box(Modifier.weight(1f)) { content() }
    }
}

@Composable
private fun DetailText(text: String, ink: CardInk) = Text(text, style = BtType.small, color = ink.muted)

/** A place opens in the phone's maps app (Google Maps, or whatever handles geo:). */
@Composable
private fun MapLink(place: String, ink: CardInk) {
    val context = LocalContext.current
    Text(
        place,
        style = BtType.small,
        color = ink.muted,
        textDecoration = TextDecoration.Underline,
        modifier = Modifier
            .clickable(role = Role.Button, onClickLabel = "Open in Maps") {
                openOutside(context, "geo:0,0?q=" + URLEncoder.encode(place, "UTF-8"))
            },
    )
}

/** The old value crossed out beside the new one, highlighted. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WasNow(prefix: String?, was: String?, now: String, ink: CardInk) {
    val description = listOfNotNull(prefix, now, was?.let { "changed from $it" }).joinToString(" ")
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.semantics(mergeDescendants = true) { contentDescription = description },
    ) {
        if (prefix != null) Text(prefix, style = BtType.small, color = ink.muted)
        if (was != null) Text(was, style = BtType.small, color = ink.muted, textDecoration = TextDecoration.LineThrough)
        Text(
            now,
            style = BtType.label,
            color = if (ink.hero) Palette.ink else Palette.warning,
            modifier = Modifier
                .background(if (ink.hero) Palette.surface else Palette.warningSoft, RoundedCornerShape(4.dp))
                .padding(horizontal = 4.dp),
        )
    }
}

enum class Tone { Neutral, Primary, Warning, Danger, Success }

@Composable
fun SmallChip(text: String, tone: Tone) {
    val (fill, ink) = when (tone) {
        Tone.Neutral -> Palette.surface2 to Palette.ink
        Tone.Primary -> Palette.primarySoft to Palette.primaryInk
        Tone.Warning -> Palette.warningSoft to Palette.warning
        Tone.Danger -> Palette.dangerSoft to Palette.danger
        Tone.Success -> Palette.successSoft to Palette.success
    }
    Text(
        text,
        style = BtType.caption,
        color = ink,
        modifier = Modifier.background(fill, RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 2.dp),
    )
}

// Date tile

enum class TileKind { Game, Practice, Other }

/** The day and date in a tile coloured by what the event is; the label beside it says it too. */
@Composable
fun DateTile(iso: String, kind: TileKind, onHero: Boolean = false) {
    val shape = RoundedCornerShape(12.dp)
    val ink = when {
        onHero -> Palette.onGame
        kind == TileKind.Game -> Palette.onGame
        kind == TileKind.Practice -> Palette.practiceInk
        else -> Palette.warning
    }
    val fill: Modifier = when {
        onHero -> Modifier.background(Palette.onGame.copy(alpha = 0.16f), shape).border(1.dp, Palette.onGame.copy(alpha = 0.22f), shape)
        kind == TileKind.Game -> Modifier.elevation(1, shape).background(GameGradient, shape)
        kind == TileKind.Practice -> Modifier.background(Palette.practiceSoft, shape)
        else -> Modifier.background(Palette.warningSoft, shape)
    }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier.size(width = 52.dp, height = 60.dp).then(fill).clearAndSetSemantics {},
    ) {
        Text(ScheduleFormat.weekdayShort(iso), style = BtType.caption, color = ink)
        Text(ScheduleFormat.dayOfMonth(iso), style = BtType.wordmark(24.sp), color = ink)
    }
}

// Tournament

/** The whole tournament as one card; its games follow as their own cards. */
@Composable
fun TournamentCard(tournament: Tournament, teamName: String?) {
    val shape = RoundedCornerShape(20.dp)
    val days = ScheduleFormat.days(tournament.startDate, tournament.endDate)
    val games = tournament.games?.takeIf { it > 0 }?.let { if (it == 1) "1 game, below" else "$it games, below" }
    Row(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .elevation(1, shape)
            .background(Palette.surface, shape)
            .padding(16.dp)
            .semantics(mergeDescendants = true) {},
    ) {
        DateTile(tournament.startDate, TileKind.Other)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Filled.EmojiEvents, null, tint = Palette.warning, modifier = Modifier.size(14.dp))
                Text(if (days > 1) "TOURNAMENT · $days DAYS" else "TOURNAMENT", style = BtType.caption, color = Palette.warning)
                if (teamName != null) Text(teamName, style = BtType.caption, color = Palette.muted)
            }
            Text(tournament.name, style = BtType.title, color = Palette.ink)
            Text(listOfNotNull(ScheduleFormat.dateSpan(tournament.startDate, tournament.endDate), games).joinToString(" · "), style = BtType.small, color = Palette.muted)
            tournament.location?.let { MapLink(it, CardInk.Card) }
            tournament.notes?.takeIf { it.isNotBlank() }?.let { Text(it, style = BtType.small, color = Palette.muted) }
        }
    }
}

// RSVP

/**
 * Each kid's Going / Maybe / Can't go. Once every kid has an answer it folds
 * to one line with Change, so a long schedule isn't a wall of buttons.
 */
@Composable
private fun RsvpSection(event: ScheduleEvent, kids: List<ScheduleKid>, ink: CardInk, model: ScheduleModel) {
    val scope = rememberCoroutineScope()
    // Opened with Change. With several kids it stays open until Done.
    var changing by rememberSaveable(event.key) { mutableStateOf(false) }
    val allAnswered = event.players.all { it.answer != null }
    val open = event.canAnswer && (changing || !allAnswered)
    fun kid(playerId: String) = kids.firstOrNull { it.playerId == playerId }
    fun name(playerId: String) = kid(playerId)?.let { if (it.teamKind == TeamKind.Adult) "You" else it.firstName } ?: "Your player"

    Column(Modifier.fillMaxWidth()) {
        HorizontalDivider(color = if (ink.hero) Palette.onGame.copy(alpha = 0.2f) else Palette.line)
        Column(
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.padding(horizontal = if (ink.hero) 18.dp else 16.dp, vertical = 12.dp),
        ) {
            if (open) {
                event.players.forEach { player ->
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                            val adult = kid(player.playerId)?.teamKind == TeamKind.Adult
                            Text(if (adult) "Are you going?" else "Is ${name(player.playerId)} going?", style = BtType.label, color = ink.ink)
                            player.answer?.byName?.let { Text("· answered by $it", style = BtType.caption, color = ink.muted) }
                        }
                        RsvpControl(player.answer?.status, ink, name(player.playerId), Modifier.testTag("rsvp-${player.playerId}-${event.key}")) { status ->
                            scope.launch { model.answer(status, player.playerId, event) }
                            if (event.players.size == 1) changing = false
                        }
                    }
                }
                if (changing && event.players.size > 1 && allAnswered) {
                    TextButton(onClick = { changing = false }, modifier = Modifier.align(Alignment.End)) {
                        Text("Done", style = BtType.label, color = if (ink.hero) ink.ink else Palette.primary)
                    }
                }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.weight(1f)) {
                        event.players.forEach { Answered(it, name(it.playerId), ink) }
                    }
                    if (event.canAnswer) {
                        val names = event.players.joinToString(", ") { name(it.playerId) }
                        TextButton(
                            onClick = { changing = true },
                            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = "Change the answer for $names" }
                                .testTag("change-${event.key}"),
                        ) { Text("Change", style = BtType.label, color = if (ink.hero) ink.ink else Palette.primary) }
                    }
                }
            }
        }
    }
}

@Composable
private fun Answered(player: EventPlayer, who: String, ink: CardInk) {
    val status = player.answer?.status
    val (icon, phrase) = when (status) {
        RsvpStatus.Yes -> Icons.Filled.CheckCircle to if (who == "You") "You're going" else "$who is going"
        RsvpStatus.No -> Icons.Outlined.Cancel to if (who == "You") "You can't go" else "$who can't go"
        RsvpStatus.Maybe -> Icons.Outlined.HelpOutline to "$who: maybe"
        else -> Icons.Outlined.HelpOutline to "$who: no answer yet"
    }
    // Going is the one confirmed state; maybe and can't go are settled answers, not problems
    val color = if (status == RsvpStatus.Yes && !ink.hero) Palette.success else ink.ink
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(phrase, style = BtType.label, color = color)
        player.answer?.byName?.let { Text("· by $it", style = BtType.caption, color = ink.muted) }
    }
}

/** Three answers side by side, 48dp tall, the picked one filled with its colour. */
@Composable
private fun RsvpControl(selection: RsvpStatus?, ink: CardInk, who: String, modifier: Modifier, pick: (RsvpStatus) -> Unit) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        modifier = modifier
            .fillMaxWidth()
            .background(if (ink.hero) Palette.ink.copy(alpha = 0.18f) else Palette.surface2, shape)
            .padding(4.dp),
    ) {
        RsvpStatus.choices.forEach { status ->
            val picked = selection == status
            val tint = when (status) {
                RsvpStatus.Yes -> Palette.success
                RsvpStatus.Maybe -> Palette.warning
                else -> Palette.danger
            }
            val fill by animateColorAsState(if (picked) tint else Color.Transparent, label = "rsvp")
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(fill)
                    .selectable(selected = picked, role = Role.RadioButton, onClick = { pick(status) })
                    .semantics { contentDescription = "$who: ${status.label}" }
                    .testTag("rsvp-${status.wire}"),
            ) {
                Text(status.label, style = BtType.label, color = if (picked) Palette.surface else ink.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

// Jobs

/** Snacks, setting up the goals: who has each job and what's open. */
@Composable
private fun JobsSection(event: ScheduleEvent, ink: CardInk, model: ScheduleModel) {
    val scope = rememberCoroutineScope()
    val busy by model.busyJobs.collectAsStateWithLifecycle()
    var givingBack by remember { mutableStateOf<EventJob?>(null) }
    Column(Modifier.fillMaxWidth()) {
        HorizontalDivider(color = if (ink.hero) Palette.onGame.copy(alpha = 0.2f) else Palette.line)
        Column(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.padding(horizontal = if (ink.hero) 18.dp else 16.dp, vertical = 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Outlined.VolunteerActivism, null, tint = ink.muted, modifier = Modifier.size(14.dp))
                Text("JOBS", style = BtType.caption, color = ink.muted)
            }
            event.jobs.forEach { job ->
                val working = job.id in busy
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
                        Text(listOfNotNull(job.title, ScheduleFormat.timing(job.timing, event.type)).joinToString(" · "), style = BtType.label, color = ink.ink)
                        Text(who(job), style = BtType.small, color = if (job.mine != null && !ink.hero) Palette.success else ink.muted)
                        job.details?.takeIf { it.isNotBlank() }?.let { Text(it, style = BtType.small, color = ink.muted) }
                    }
                    if (job.canTake) {
                        val pill = RoundedCornerShape(50)
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .heightIn(min = 48.dp)
                                .widthIn(min = 96.dp)
                                .elevation(1, pill)
                                .background(Palette.surface, pill)
                                .clip(pill)
                                .clickable(enabled = !working, role = Role.Button) { scope.launch { model.take(job) } }
                                .semantics { contentDescription = "I'll do ${job.title.lowercase()}" }
                                .padding(horizontal = 16.dp)
                                .testTag("take-${job.id}"),
                        ) {
                            if (working) CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                            else Text("I'll do it", style = BtType.label, color = if (ink.hero) Palette.game else Palette.primary)
                        }
                    } else if (job.canGiveBack) {
                        TextButton(
                            onClick = { givingBack = job },
                            enabled = !working,
                            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = "Can't do ${job.title.lowercase()}" },
                        ) { Text("Can't do it", style = BtType.label, color = if (ink.hero) ink.ink else Palette.primary) }
                    }
                }
            }
        }
    }
    givingBack?.let { job ->
        AlertDialog(
            onDismissRequest = { givingBack = null },
            title = { Text("Give back ${job.title.lowercase()}?") },
            text = { Text("The coaches will hear that it needs someone.") },
            confirmButton = {
                TextButton(onClick = {
                    givingBack = null
                    scope.launch { model.giveBack(job) }
                }) { Text("Can't do it", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { givingBack = null }) { Text("Keep it") } },
        )
    }
}

/** "You", "You, Mia's family", "Ava's family · 1 spot open", "Coaches will assign" */
private fun who(job: EventJob): String {
    val names = job.holders.filter { !it.mine }.map { it.label }.toMutableList()
    if (job.mine != null) names.add(0, "You")
    val parts = listOf(names.joinToString(", ")).filter { it.isNotEmpty() }.toMutableList()
    if (job.openSpots > 0) {
        parts += if (job.mode == EventJob.Mode.Volunteer) (if (job.openSpots == 1) "1 spot open" else "${job.openSpots} spots open") else "Coaches will assign"
    }
    return parts.joinToString(" · ")
}
