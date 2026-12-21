package app.benchtalk.android.screens.family

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.CreditCard
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material.icons.outlined.HourglassEmpty
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.FamilyFinances
import app.benchtalk.android.api.FinanceTeam
import app.benchtalk.android.api.HistoryLine
import app.benchtalk.android.api.Invoice
import app.benchtalk.android.api.Money
import app.benchtalk.android.api.PayAccount
import app.benchtalk.android.api.PayInfo
import app.benchtalk.android.api.PendingClaim
import app.benchtalk.android.api.Share
import app.benchtalk.android.api.cancelClaim
import app.benchtalk.android.api.claimPayment
import app.benchtalk.android.api.familyFinances
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.RaisedButton
import app.benchtalk.android.screens.UpdateAvailableCard
import app.benchtalk.android.screens.openWeb
import app.benchtalk.android.screens.settings.PushedScaffold
import java.text.DecimalFormatSymbols
import java.util.UUID
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/** The Finances tab's data (finances.family). Claims answer with the whole page. */
class FinancesModel(private val app: AppModel) {
    private val _finances = MutableStateFlow<FamilyFinances?>(null)
    val finances: StateFlow<FamilyFinances?> = _finances.asStateFlow()
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)
    val actionError = MutableStateFlow<String?>(null)
    val cancelling = MutableStateFlow<Set<String>>(emptySet())

    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val fresh = app.call { app.api.familyFinances() }
            if (_finances.value != fresh) _finances.value = fresh
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_finances.value == null) loadError.value = failure.message
        } finally {
            loading.value = false
        }
    }

    suspend fun cancel(claim: PendingClaim) {
        if (claim.id in cancelling.value) return
        cancelling.value += claim.id
        try {
            _finances.value = app.call { app.api.cancelClaim(claim.id) }
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        } finally {
            cancelling.value -= claim.id
        }
    }

    /** Throws for the form to show; the page updates on success. */
    suspend fun claim(form: ClaimForm, cents: Long) {
        _finances.value = app.call { app.api.claimPayment(form.teamId, Money.plain(cents), form.method.value, form.note.value, form.clientKey) }
    }
}

/**
 * "I sent a payment", kept while it's open (it's a pushed screen), so its
 * [clientKey] stays the same across retries and a rotation.
 */
class ClaimForm(val teamId: String, val teamName: String, suggested: Long?, method: String) {
    val amount = mutableStateOf(suggested?.let(Money::plain) ?: "")
    val method = mutableStateOf(method)
    val note = mutableStateOf("")
    val clientKey = "android-${UUID.randomUUID()}"
}

/** The Finances tab: what's owed, how to pay it, invoices, shares and history. */
@Composable
fun FinancesScreen(app: AppModel, model: FinancesModel, list: LazyListState, padding: PaddingValues, topBar: @Composable () -> Unit, openClaim: (FinanceTeam) -> Unit) {
    val finances by model.finances.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = finances
        when {
            loaded != null -> {
                var refreshing by remember { mutableStateOf(false) }
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = { scope.launch { refreshing = true; model.load(); refreshing = false } },
                    modifier = Modifier.weight(1f),
                ) { FinancesList(app, loaded, model, list, openClaim) }
            }
            loadError != null -> LoadFailed("Can't load your finances", loadError!!, loading) { scope.launch { model.load() } }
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
private fun FinancesList(app: AppModel, data: FamilyFinances, model: FinancesModel, list: LazyListState, openClaim: (FinanceTeam) -> Unit) {
    LazyColumn(
        state = list,
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
        modifier = Modifier.fillMaxSize().testTag("finances"),
    ) {
        item(key = "heading") {
            Column(Modifier.padding(start = 4.dp, top = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Finances", style = BtType.display, color = Palette.ink, modifier = Modifier.semantics { heading() })
                Text("What you owe the team, what you've paid, and anything coming back to you.", style = BtType.small, color = Palette.muted)
            }
        }
        if (app.updateAvailable) item(key = "update") { UpdateAvailableCard(app) }
        if (data.teams.isEmpty()) {
            item(key = "empty") { EmptyCard(Icons.Outlined.CreditCard, "Nothing to pay yet", "When the coach sends an invoice, it shows up here.") }
        }
        data.teams.forEach { team ->
            if (data.multipleTeams) {
                item(key = "team-${team.teamId}") {
                    Text(team.teamName, style = BtType.title, color = Palette.ink, modifier = Modifier.padding(start = 4.dp, top = 8.dp).semantics { heading() })
                }
            }
            item(key = "summary-${team.teamId}") { Card { Summary(team, model, openClaim) } }
            if (team.invoices.isNotEmpty()) {
                item(key = "invoices-${team.teamId}") { SectionTitle("Invoices") }
                team.invoices.forEach { invoice -> item(key = "invoice-${invoice.id}") { InvoiceCard(invoice) } }
            }
            if (team.shares.isNotEmpty()) {
                item(key = "shares-${team.teamId}") {
                    Card {
                        Text("Your shares", style = BtType.bodyStrong, color = Palette.ink, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 4.dp))
                        team.shares.forEachIndexed { index, share ->
                            if (index > 0) HorizontalDivider(color = Palette.line)
                            ShareRow(share)
                        }
                    }
                }
            }
            if (team.history.isNotEmpty()) item(key = "history-${team.teamId}") { History(team.history) }
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(text, style = BtType.bodyStrong, color = Palette.ink, modifier = Modifier.padding(start = 4.dp, top = 4.dp).semantics { heading() })
}

@Composable
private fun Summary(team: FinanceTeam, model: FinancesModel, openClaim: (FinanceTeam) -> Unit) {
    val cancelling by model.cancelling.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        when {
            team.nothingYet -> Text("Nothing to pay yet. When the coach sends an invoice, it shows up here.", style = BtType.body, color = Palette.muted)
            team.owedCents > 0 -> {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("You owe", style = BtType.small, color = Palette.muted)
                    Text(Money.format(team.owedCents), style = BtType.display, color = Palette.ink, modifier = Modifier.testTag("owed"))
                }
                PayOptions(team.pay ?: PayInfo(), team.owedCents)
            }
            team.dueBackCents > 0 -> Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("The team owes you", style = BtType.small, color = Palette.muted)
                Text(Money.format(team.dueBackCents), style = BtType.display, color = Palette.success)
                Text("The coach pays it back, or it counts toward your next invoice.", style = BtType.small, color = Palette.muted)
            }
            else -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = Palette.success)
                Text("You're all paid up.", style = BtType.bodyStrong, color = Palette.success)
            }
        }
        team.pending.forEach { claim ->
            PendingRow(claim, claim.id in cancelling) { scope.launch { model.cancel(claim) } }
        }
        if (team.claim != null) {
            HorizontalDivider(color = Palette.line)
            RaisedButton("I sent a payment", onClick = { openClaim(team) }, modifier = Modifier.fillMaxWidth().testTag("sentPayment"))
        }
    }
}

/** How to pay: a button per Venmo account, and Zelle details to copy. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PayOptions(pay: PayInfo, cents: Long) {
    val context = LocalContext.current
    val venmo = pay.accounts.filter { it.provider == PayAccount.Provider.Venmo }
    val zelle = pay.accounts.filter { it.provider == PayAccount.Provider.Zelle }
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        if (pay.accounts.isEmpty()) {
            Text("Pay the coach the way they asked (cash, check, Venmo or Zelle), then tell them below.", style = BtType.small, color = Palette.muted)
        }
        if (venmo.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                venmo.forEach { account ->
                    account.payUrl?.let { url ->
                        PrimaryButton(
                            "Pay ${Money.format(cents)} on Venmo${if (venmo.size > 1) " to ${account.label}" else ""}",
                            onClick = { openOutside(context, url) },
                            modifier = Modifier.fillMaxWidth().testTag("payVenmo"),
                        )
                    }
                }
                Text(
                    "Or send it yourself to ${venmo.joinToString(" or ") { it.label }} with the note below, so the coach knows it's from you.",
                    style = BtType.small,
                    color = Palette.muted,
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    venmo.forEach { CopyChip(it.label) }
                    CopyChip(pay.note)
                }
            }
        }
        zelle.forEachIndexed { index, account ->
            val another = venmo.isNotEmpty() || index > 0
            if (another) HorizontalDivider(color = Palette.line)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(if (another) "Or pay with Zelle" else "Pay with Zelle", style = BtType.bodyStrong, color = Palette.ink)
                Text(
                    "In your bank's app, send ${Money.format(cents)} with Zelle to ${account.label}${account.name?.let { " ($it)" } ?: ""}. Put the note in the memo, so the coach knows it's from you.",
                    style = BtType.small,
                    color = Palette.muted,
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    CopyChip(Money.plain(cents), label = Money.format(cents))
                    CopyChip(account.handle)
                    CopyChip(pay.note)
                }
            }
        }
    }
}

/** Venmo's link opens the Venmo app when it's installed, else the browser. */
private fun openOutside(context: Context, url: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri()))
    } catch (_: ActivityNotFoundException) {
        openWeb(context, url)
    }
}

/** Tap to copy: shows a check for a moment. */
@Composable
private fun CopyChip(text: String, label: String? = null) {
    val context = LocalContext.current
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) {
        if (copied) {
            delay(1500)
            copied = false
        }
    }
    val shown = label ?: text
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .background(Palette.surface2, RoundedCornerShape(10.dp))
            .clickable {
                val clipboard = context.getSystemService(ClipboardManager::class.java)
                clipboard?.setPrimaryClip(ClipData.newPlainText(shown, text))
                copied = true
            }
            .heightIn(min = 44.dp)
            .padding(horizontal = 12.dp)
            .semantics { contentDescription = if (copied) "Copied $shown" else "Copy $shown" },
    ) {
        Text(shown, style = BtType.label.copy(fontFamily = FontFamily.Monospace), color = Palette.ink, maxLines = 2)
        Icon(
            if (copied) Icons.Filled.CheckCircle else Icons.Outlined.ContentCopy,
            contentDescription = null,
            tint = if (copied) Palette.success else Palette.muted,
            modifier = Modifier.size(18.dp),
        )
    }
}

/** "You sent $50.00 on Zelle. Waiting for the coach to confirm it arrived." */
@Composable
private fun PendingRow(claim: PendingClaim, cancelling: Boolean, onCancel: () -> Unit) {
    val words = "You sent ${Money.format(claim.amountCents)} on ${claim.methodLabel}"
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxWidth().background(Palette.warningSoft, RoundedCornerShape(14.dp)).padding(12.dp),
    ) {
        Icon(Icons.Outlined.HourglassEmpty, contentDescription = null, tint = Palette.warning)
        Text("$words. Waiting for the coach to confirm it arrived.", style = BtType.small, color = Palette.ink, modifier = Modifier.weight(1f))
        Text(
            "Cancel",
            style = BtType.label,
            color = if (cancelling) Palette.subtle else Palette.ink,
            modifier = Modifier
                .clickable(enabled = !cancelling, onClick = onCancel)
                .heightIn(min = 44.dp)
                .padding(horizontal = 12.dp, vertical = 12.dp)
                .semantics { contentDescription = "Cancel: ${words.replaceFirst("You", "you")}" }
                .testTag("cancelClaim"),
        )
    }
}

/** One invoice: open ones start expanded. */
@Composable
private fun InvoiceCard(invoice: Invoice) {
    var expanded by rememberSaveable(invoice.id) { mutableStateOf(invoice.isOpen) }
    val tone = when (invoice.status) {
        Invoice.Status.Paid, Invoice.Status.MoneyBack -> ChipTone.Success
        Invoice.Status.PartPaid -> ChipTone.Warning
        else -> ChipTone.Danger
    }
    Card(Modifier.animateContentSize()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier
                .fillMaxWidth()
                .clickable { expanded = !expanded }
                .heightIn(min = 60.dp)
                .padding(horizontal = 20.dp)
                .semantics { stateDescription = if (expanded) "Expanded" else "Collapsed" }
                .testTag("invoice-${invoice.number}"),
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Invoice #${invoice.number}", style = BtType.bodyStrong, color = Palette.ink)
                Text(ScheduleFormat.shortDate(invoice.issuedOn), style = BtType.caption, color = Palette.muted)
            }
            Chip(invoice.label, tone)
            Text(Money.signed(invoice.totalCents), style = BtType.bodyStrong, color = if (invoice.totalCents < 0) Palette.success else Palette.ink)
            Icon(Icons.Outlined.ExpandMore, contentDescription = null, tint = Palette.subtle, modifier = Modifier.rotate(if (expanded) 0f else -90f))
        }
        if (expanded) {
            HorizontalDivider(color = Palette.line)
            Column(Modifier.padding(horizontal = 20.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                invoice.lines.forEach { line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(line.label, style = BtType.small, color = Palette.muted)
                            line.refundableText?.let { Text(it, style = BtType.caption, color = Palette.subtle) }
                        }
                        Text(Money.signed(line.amountCents), style = BtType.small, color = if (line.amountCents < 0) Palette.success else Palette.ink)
                    }
                }
                invoice.footnote?.let { Text(it, style = BtType.caption, color = Palette.muted, modifier = Modifier.padding(top = 4.dp)) }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ShareRow(share: Share) {
    Column(Modifier.padding(horizontal = 20.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                buildAnnotatedString {
                    withStyle(SpanStyle(color = Palette.muted)) { append("Your share of ") }
                    withStyle(SpanStyle(color = Palette.ink)) { append(share.itemName) }
                    share.kidName?.let { withStyle(SpanStyle(color = Palette.muted)) { append("  $it") } }
                },
                style = BtType.bodyStrong,
                modifier = Modifier.weight(1f),
            )
            Text(Money.format(share.chargedCents), style = BtType.bodyStrong, color = Palette.ink)
        }
        share.details?.let { Text(it, style = BtType.small, color = Palette.muted) }
        share.refundableText?.let { Text(it, style = BtType.small, color = Palette.muted) }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), itemVerticalAlignment = Alignment.CenterVertically) {
            Chip(share.label, if (share.status == Share.Status.Owed) ChipTone.Danger else ChipTone.Success)
            if (share.coveredCents > 0 && share.coveredCents < share.chargedCents) Chip("${Money.format(share.coveredCents)} covered by the team", ChipTone.Neutral)
            if (share.refundedCents > 0) Chip("${Money.format(share.refundedCents)} refunded", ChipTone.Primary)
            share.dueDate?.let { Text("Due ${ScheduleFormat.shortDate(it)}", style = BtType.caption, color = Palette.muted) }
        }
    }
}

@Composable
private fun History(rows: List<HistoryLine>) {
    var shown by rememberSaveable { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.animateContentSize()) {
        Text(
            if (shown) "Hide history" else "Show history",
            style = BtType.label,
            color = Palette.primary,
            modifier = Modifier.fillMaxWidth().clickable { shown = !shown }.heightIn(min = 44.dp).padding(horizontal = 4.dp, vertical = 12.dp).testTag("showHistory"),
        )
        if (shown) {
            Card {
                rows.forEachIndexed { index, row ->
                    if (index > 0) HorizontalDivider(color = Palette.line)
                    Row(Modifier.padding(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(
                                buildAnnotatedString {
                                    withStyle(SpanStyle(color = Palette.ink)) { append(row.text) }
                                    row.kidName?.let { withStyle(SpanStyle(color = Palette.muted)) { append(" · $it") } }
                                },
                                style = BtType.small,
                            )
                            row.memo?.let { Text(it, style = BtType.small, color = Palette.muted) }
                            Text(ScheduleFormat.shortDate(row.occurredOn), style = BtType.caption, color = Palette.muted)
                        }
                        Text(Money.signed(row.amountCents), style = BtType.bodyStrong, color = if (row.amountCents < 0) Palette.success else Palette.ink)
                    }
                }
            }
        }
    }
}

/** "I sent a payment": how much, how, and a note for the coach. Nothing is recorded until the coach confirms it arrived. */
@Composable
fun ClaimScreen(app: AppModel, model: FinancesModel, form: ClaimForm, onBack: () -> Unit) {
    val finances by model.finances.collectAsStateWithLifecycle()
    val methods = finances?.methods.orEmpty()
    val scope = rememberCoroutineScope()
    var amount by form.amount
    var method by form.method
    var note by form.note
    var sending by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val separator = remember { DecimalFormatSymbols.getInstance().decimalSeparator }
    val cents = Money.parse(Money.normalized(amount, separator))?.takeIf { it > 0 }

    PushedScaffold(title = "I sent a payment", onBack = onBack) {
        Column(
            verticalArrangement = Arrangement.spacedBy(18.dp),
            modifier = Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(20.dp),
        ) {
            Text("Tell the coach what you sent. They confirm it once it's in their account.", style = BtType.small, color = Palette.muted)
            OutlinedTextField(
                value = amount,
                onValueChange = { amount = it; error = null },
                label = { Text("How much you sent") },
                prefix = { Text("$") },
                singleLine = true,
                isError = amount.isNotBlank() && cents == null,
                supportingText = if (amount.isNotBlank() && cents == null) ({ Text("Enter dollars, like 85 or 85.50") }) else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                modifier = Modifier.fillMaxWidth().testTag("claimAmount"),
            )
            Column {
                Text("How you sent it", style = BtType.label, color = Palette.ink)
                methods.forEach { option ->
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.fillMaxWidth().clickable { method = option.id }.heightIn(min = 48.dp).testTag("method-${option.id}"),
                    ) {
                        RadioButton(selected = method == option.id, onClick = { method = option.id }, colors = RadioButtonDefaults.colors(selectedColor = Palette.primary))
                        Text(option.label, style = BtType.body, color = Palette.ink)
                    }
                }
            }
            OutlinedTextField(
                value = note,
                onValueChange = { if (it.length <= 300) note = it },
                label = { Text("Anything the coach should know") },
                minLines = 2,
                modifier = Modifier.fillMaxWidth().testTag("claimNote"),
            )
            error?.let { ErrorBanner(it) }
        }
        PrimaryButton(
            cents?.let { "Tell the coach: ${Money.format(it)}" } ?: "Tell the coach",
            busy = sending,
            enabled = cents != null && !sending,
            onClick = {
                val value = cents ?: return@PrimaryButton
                scope.launch {
                    sending = true
                    error = null
                    try {
                        model.claim(form, value)
                        onBack()
                    } catch (failure: ApiFailure) {
                        error = failure.message
                    } finally {
                        sending = false
                    }
                }
            },
            modifier = Modifier.fillMaxWidth().navigationBarsPadding().imePadding().padding(16.dp).testTag("sendClaim"),
        )
    }
}
