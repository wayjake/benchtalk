package app.benchtalk.android.screens.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.Household
import app.benchtalk.android.api.HouseholdSaved
import app.benchtalk.android.api.addToHousehold
import app.benchtalk.android.api.households
import app.benchtalk.android.api.inviteToHousehold
import app.benchtalk.android.api.removeFromHousehold
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.RaisedButton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/**
 * Settings → Your family (roster.household): for each youth team, the kids
 * and the parents and guardians who can see them. Families add another
 * parent (who gets an invite email), send an invite again, or remove one,
 * with no coach approval. Staff, and the person signed in, only the coach changes.
 */
class HouseholdModel(private val app: AppModel) {
    val households = MutableStateFlow<List<Household>>(emptyList())

    /** "teamId:email" of the change on its way; one at a time */
    val busy = MutableStateFlow<String?>(null)

    /** What the last change said, per team: the server's message, and whether it's a warning. */
    val notes = MutableStateFlow<Map<String, Pair<String, Boolean>>>(emptyMap())
    val errors = MutableStateFlow<Map<String, String>>(emptyMap())

    suspend fun load() {
        try {
            households.value = app.call { app.api.households() }.households
        } catch (_: ApiFailure) {
            // The rest of Settings still works; the card just isn't there
        }
    }

    /** The refusal to show in the form, or null once it's saved. */
    suspend fun add(teamId: String, name: String, email: String): String? =
        change(teamId, email.trim()) { app.api.addToHousehold(teamId, name.trim(), email.trim()) }

    suspend fun invite(teamId: String, email: String) {
        change(teamId, email) { app.api.inviteToHousehold(teamId, email) }?.let { errors.value += teamId to it }
    }

    suspend fun remove(teamId: String, email: String) {
        change(teamId, email) { app.api.removeFromHousehold(teamId, email) }?.let { errors.value += teamId to it }
    }

    private suspend fun change(teamId: String, email: String, call: suspend () -> HouseholdSaved): String? {
        if (busy.value != null) return null
        busy.value = "$teamId:$email"
        errors.value -= teamId
        notes.value -= teamId
        return try {
            val saved = app.call { call() }
            households.value = saved.households
            if (saved.message.isNotBlank()) notes.value += teamId to (saved.message to saved.warning)
            null
        } catch (failure: ApiFailure) {
            failure.message
        } finally {
            busy.value = null
        }
    }

    companion object {
        /** "Ava", "Ava & Leo", "Ava, Leo & Mia" */
        fun kidNames(household: Household): String {
            val first = household.kids.map { firstName(it.name) }
            if (first.size <= 1) return first.firstOrNull() ?: ""
            return first.dropLast(1).joinToString(", ") + " & " + first.last()
        }

        fun firstName(name: String?): String = name?.trim()?.split(' ')?.firstOrNull()?.takeIf { it.isNotEmpty() } ?: ""
    }
}

@Composable
fun HouseholdCard(household: Household, showTeam: Boolean, model: HouseholdModel) {
    val busy by model.busy.collectAsStateWithLifecycle()
    val notes by model.notes.collectAsStateWithLifecycle()
    val errors by model.errors.collectAsStateWithLifecycle()
    var adding by rememberSaveable { mutableStateOf(false) }

    Card(Modifier.testTag("household-${household.teamId}")) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("Your family", style = BtType.bodyStrong, color = Palette.ink, modifier = Modifier.semantics { heading() })
            if (showTeam) Text(household.teamName, style = BtType.small, color = Palette.muted)
        }
        household.kids.forEach { kid ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp),
            ) {
                Box(Modifier.size(36.dp).background(Palette.primarySoft, CircleShape), contentAlignment = Alignment.Center) {
                    Text(initials(kid.name), style = BtType.caption, color = Palette.primaryInk)
                }
                Text(kid.name, style = BtType.bodyStrong, color = Palette.ink)
            }
        }
        Text(
            "PARENTS AND GUARDIANS",
            style = BtType.caption,
            color = Palette.muted,
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp).semantics { heading(); contentDescription = "Parents and guardians" },
        )
        household.members.forEach { member ->
            HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 16.dp))
            MemberRow(member, household, model, busy != null)
        }
        HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 16.dp))
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            RaisedButton("Add a parent or guardian", onClick = { adding = true }, modifier = Modifier.fillMaxWidth().testTag("addFamilyMember"))
            val error = errors[household.teamId]
            val note = notes[household.teamId]
            when {
                error != null -> ErrorBanner(error)
                note != null -> Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    val tint = if (note.second) Palette.warning else Palette.success
                    Icon(if (note.second) Icons.Outlined.Warning else Icons.Outlined.CheckCircle, contentDescription = null, tint = tint, modifier = Modifier.size(18.dp))
                    Text(note.first, style = BtType.small, color = tint, modifier = Modifier.testTag("householdNote"))
                }
            }
            Text("Missing a player? Ask their coach to add your email to their contacts.", style = BtType.caption, color = Palette.muted)
        }
    }

    if (adding) AddMemberDialog(household, model, onDone = { adding = false })
}

private fun initials(name: String): String =
    name.trim().split(' ').filter { it.isNotEmpty() }.take(2).joinToString("") { it.first().uppercase() }

@Composable
private fun MemberRow(member: Household.Member, household: Household, model: HouseholdModel, anyBusy: Boolean) {
    val scope = rememberCoroutineScope()
    val busy by model.busy.collectAsStateWithLifecycle()
    var confirmRemove by remember { mutableStateOf(false) }
    val first = HouseholdModel.firstName(member.name).ifEmpty { member.email }
    val (status, tone) = when (member.status) {
        Household.Member.Status.Joined -> "On the app" to ChipTone.Success
        Household.Member.Status.Invited -> "Invited" to ChipTone.Neutral
        Household.Member.Status.Expired -> "Invite expired" to ChipTone.Warning
        else -> "Not invited yet" to ChipTone.Warning
    }
    Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp).testTag("member-${member.email}"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                val name = member.name ?: member.email
                Text(if (member.isYou) "$name (you)" else name, style = BtType.bodyStrong, color = Palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(member.email, style = BtType.small, color = Palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (!member.isYou) Chip(status, tone)
        }
        if (member.staff && !member.isYou) Text("On the team staff. Ask your coach to make changes.", style = BtType.caption, color = Palette.muted)
        if (member.canInvite || member.canRemove) {
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                if (member.canInvite) {
                    TextButton(
                        onClick = { scope.launch { model.invite(household.teamId, member.email) } },
                        enabled = !anyBusy,
                        modifier = Modifier.heightIn(min = 44.dp).semantics { contentDescription = "Send $first an invite" }.testTag("sendInvite"),
                    ) { Text(if (busy == "${household.teamId}:${member.email}") "Sending…" else "Send invite", style = BtType.label, color = if (anyBusy) Palette.subtle else Palette.primary) }
                }
                if (member.canRemove) {
                    TextButton(
                        onClick = { confirmRemove = true },
                        enabled = !anyBusy,
                        modifier = Modifier.heightIn(min = 44.dp).semantics { contentDescription = "Remove $first" }.testTag("removeMember"),
                    ) { Text("Remove", style = BtType.label, color = if (anyBusy) Palette.subtle else Palette.danger) }
                }
            }
        }
    }
    if (confirmRemove) {
        AlertDialog(
            onDismissRequest = { confirmRemove = false },
            title = { Text("Remove $first?") },
            text = { Text("They'll lose access to ${HouseholdModel.kidNames(household)}'s schedule, messages and finances on ${household.teamName}.") },
            confirmButton = {
                TextButton(onClick = {
                    confirmRemove = false
                    scope.launch { model.remove(household.teamId, member.email) }
                }) { Text("Remove", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmRemove = false }) { Text("Cancel") } },
        )
    }
}

/** Name and email of another parent or guardian; they get an invite email. */
@Composable
private fun AddMemberDialog(household: Household, model: HouseholdModel, onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    var name by rememberSaveable { mutableStateOf("") }
    var email by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var saving by remember { mutableStateOf(false) }
    val ready = name.isNotBlank() && "@" in email && !saving
    fun save() {
        if (!ready) return
        scope.launch {
            saving = true
            val refused = model.add(household.teamId, name, email)
            saving = false
            if (refused == null) onDone() else error = refused
        }
    }
    AlertDialog(
        onDismissRequest = { if (!saving) onDone() },
        title = { Text("Add to your family") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    "They'll get an email invite to join BenchTalk as ${HouseholdModel.kidNames(household)}'s family, and see the same schedule, messages and finances you do.",
                    style = BtType.small,
                    color = Palette.muted,
                )
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it; error = null },
                    label = { Text("Name") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Next),
                    modifier = Modifier.fillMaxWidth().testTag("memberName"),
                )
                OutlinedTextField(
                    value = email,
                    onValueChange = { email = it; error = null },
                    label = { Text("Email") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Send),
                    keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSend = { save() }),
                    modifier = Modifier.fillMaxWidth().testTag("memberEmail"),
                )
                error?.let { ErrorBanner(it) }
            }
        },
        confirmButton = {
            TextButton(onClick = ::save, enabled = ready, modifier = Modifier.testTag("addAndInvite")) { Text(if (saving) "Adding…" else "Add and invite") }
        },
        dismissButton = { TextButton(onClick = onDone, enabled = !saving) { Text("Cancel") } },
    )
}
