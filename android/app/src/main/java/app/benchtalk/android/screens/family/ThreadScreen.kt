package app.benchtalk.android.screens.family

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Done
import androidx.compose.material.icons.filled.DoneAll
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Flag
import androidx.compose.material.icons.outlined.MarkChatUnread
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import app.benchtalk.android.api.ConversationKind
import app.benchtalk.android.api.EventNotice
import app.benchtalk.android.api.EventType
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Message
import app.benchtalk.android.api.ReadReceipts
import app.benchtalk.android.api.ReportReason
import app.benchtalk.android.api.TaskNotice
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.ScreenGround
import app.benchtalk.android.design.elevation
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.launch

/** How often an open thread looks for new messages (no realtime yet). */
private const val POLL_MS = 5_000L

/**
 * One conversation, or the replies under one message. Messages oldest first,
 * newest at the bottom, with the box under them. While it's on screen it
 * reloads every few seconds and marks what's there read.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ThreadScreen(app: AppModel, model: ThreadModel, onBack: () -> Unit, openReplies: (rootId: String) -> Unit) {
    val header by model.header.collectAsStateWithLifecycle()
    val messages by model.messages.collectAsStateWithLifecycle()
    val outbox by model.outbox.collectAsStateWithLifecycle()
    val receipts by model.receipts.collectAsStateWithLifecycle()
    val hasOlder by model.hasOlder.collectAsStateWithLifecycle()
    val loadingOlder by model.loadingOlder.collectAsStateWithLifecycle()
    val busy by model.busy.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val gone by model.gone.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val list = rememberLazyListState()

    var draft by rememberSaveable(model.conversationId, model.rootId) { mutableStateOf("") }
    var acting by remember { mutableStateOf<Message?>(null) }
    var reporting by remember { mutableStateOf<Message?>(null) }
    var blocking by remember { mutableStateOf<Message.Sender?>(null) }
    var deleting by remember { mutableStateOf<Message?>(null) }
    var askingTerms by remember { mutableStateOf(false) }
    var shownReaders by remember { mutableStateOf<String?>(null) }
    var menu by remember { mutableStateOf(false) }

    BackHandler(onBack = onBack)

    // Look for new messages while the thread is on screen and the app is in front
    LaunchedEffect(model) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                model.load()
                model.markRead()
                delay(POLL_MS)
            }
        }
    }
    LaunchedEffect(gone) { if (gone) onBack() }

    // The list is upside down (newest at index 0), so the bottom stays put as
    // messages arrive; reaching the far end pages back.
    LaunchedEffect(list) {
        snapshotFlow { list.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0 }
            .distinctUntilChanged()
            .filter { it >= list.layoutInfo.totalItemsCount - 3 }
            .collect { model.loadOlder() }
    }
    // A message you send scrolls into view
    LaunchedEffect(outbox.size) { if (outbox.isNotEmpty()) list.animateScrollToItem(0) }

    fun send() {
        val text = draft
        if (text.isBlank()) return
        if (app.needsTerms) {
            askingTerms = true
            return
        }
        draft = ""
        scope.launch { model.send(text) }
    }

    Column(Modifier.fillMaxSize().background(ScreenGround).statusBarsPadding().imePadding()) {
        // The top: back, who it's with, and Mark unread
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(end = 4.dp)) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
            }
            Column(Modifier.weight(1f)) {
                val title = if (model.rootId != null) "Thread" else header?.let { if (it.kind == ConversationKind.Channel) "# ${it.title}" else it.title } ?: ""
                Text(title, style = BtType.bodyStrong, color = Palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.semantics { heading() })
                val subtitle = if (model.rootId != null) header?.title else header?.subtitle
                subtitle?.takeIf { it.isNotBlank() }?.let { Text(it, style = BtType.caption, color = Palette.muted, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
            if (model.rootId == null && header != null) {
                Box {
                    IconButton(onClick = { menu = true }, modifier = Modifier.testTag("threadMenu")) {
                        Icon(Icons.Filled.MoreVert, contentDescription = "More", tint = Palette.ink)
                    }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(
                            text = { Text("Mark unread") },
                            leadingIcon = { Icon(Icons.Outlined.MarkChatUnread, null) },
                            onClick = {
                                menu = false
                                scope.launch { if (model.markUnread()) onBack() }
                            },
                        )
                    }
                }
            }
        }
        HorizontalDivider(color = Palette.line)

        Box(Modifier.weight(1f)) {
            when {
                header == null && loadError != null -> LoadFailed("Can't load this conversation", loadError!!, false) { scope.launch { model.load() } }
                header == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
                else -> LazyColumn(
                    state = list,
                    reverseLayout = true,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 12.dp),
                    modifier = Modifier.fillMaxSize().testTag("messages"),
                ) {
                    items(outbox.reversed(), key = { "out-${it.clientId}" }) { out ->
                        OutgoingRow(out, retry = { scope.launch { model.retry(out) } }, discard = { model.discard(out) })
                    }
                    val shown = messages.reversed()
                    items(shown.size, key = { shown[it].id }) { index ->
                        val message = shown[index]
                        val before = shown.getOrNull(index + 1)
                        MessageRow(
                            message = message,
                            showName = !message.mine && (before == null || before.sender.id != message.sender.id || before.sender.name != message.sender.name),
                            root = model.rootId != null && message.id == model.rootId,
                            receipts = receipts?.takeIf { model.rootId == null },
                            readersShown = shownReaders == message.id,
                            busy = message.id in busy,
                            reactionsOn = app.isOn(FeatureId.MessagesReactions),
                            gotItOn = app.isOn(FeatureId.AnnouncementsGotIt),
                            onTap = { shownReaders = if (shownReaders == message.id) null else message.id },
                            onLongPress = { if (!message.deleted) acting = message },
                            onReaction = { emoji -> scope.launch { model.toggle(emoji, message) } },
                            onGotIt = { scope.launch { model.gotIt(message) } },
                            onThread = if (model.rootId == null) ({ openReplies(message.id) }) else null,
                        )
                    }
                    if (shown.isEmpty() && outbox.isEmpty()) {
                        item(key = "empty") {
                            Text(header?.emptyText.orEmpty(), style = BtType.body, color = Palette.muted, modifier = Modifier.fillMaxWidth().padding(24.dp))
                        }
                    }
                    if (hasOlder || loadingOlder) {
                        item(key = "older") {
                            Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                                if (loadingOlder) CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                                else TextButton(onClick = { scope.launch { model.loadOlder() } }) { Text("Load earlier messages") }
                            }
                        }
                    }
                }
            }
        }

        // The box, or why there isn't one
        val note = model.cantSendNote
        if (header != null && model.canSend) {
            Composer(draft, { draft = it }, header?.placeholder ?: "Message", ::send)
        } else if (note != null) {
            Text(
                note,
                style = BtType.small,
                color = Palette.muted,
                modifier = Modifier.fillMaxWidth().background(Palette.surface2).navigationBarsPadding().padding(16.dp),
            )
        }
    }

    acting?.let { message ->
        MessageActions(
            message = message,
            reactions = if (app.isOn(FeatureId.MessagesReactions) && header?.canReply == true) header?.reactions.orEmpty() else emptyList(),
            canReplyInThread = model.rootId == null && header?.canReply == true && app.isOn(FeatureId.MessagesReactions),
            reportOn = app.isOn(FeatureId.MessagesReportBlock),
            onDismiss = { acting = null },
            onReaction = { emoji -> scope.launch { model.toggle(emoji, message) } },
            onReply = { openReplies(message.id) },
            onReport = { reporting = message },
            onDelete = { deleting = message },
        )
    }
    reporting?.let { message ->
        ReportDialog(
            what = "message",
            onDismiss = { reporting = null },
            onReport = { reason ->
                reporting = null
                scope.launch { if (model.report(message, reason) && message.sender.id != null) blocking = message.sender }
            },
        )
    }
    blocking?.let { sender ->
        AlertDialog(
            onDismissRequest = { blocking = null },
            title = { Text("Thanks for reporting it") },
            text = { Text("The coaches and BenchTalk will look at it. Do you also want to block ${sender.name}? You'll stop seeing what they post, and they aren't told.") },
            confirmButton = {
                TextButton(onClick = {
                    blocking = null
                    scope.launch { model.block(sender) }
                }, modifier = Modifier.testTag("block")) { Text("Block ${sender.firstName}", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { blocking = null }) { Text("Not now") } },
        )
    }
    deleting?.let { message ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text("Delete this message?") },
            text = { Text("It's deleted for everyone in the conversation.") },
            confirmButton = {
                TextButton(onClick = {
                    deleting = null
                    scope.launch { model.delete(message) }
                }) { Text("Delete", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text("Keep it") } },
        )
    }
    if (askingTerms) {
        TermsDialog(app, onDone = { agreed ->
            askingTerms = false
            if (agreed) send()
        })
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
private fun Composer(text: String, onChange: (String) -> Unit, placeholder: String, onSend: () -> Unit) {
    Row(
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .fillMaxWidth()
            .background(Palette.surface)
            .navigationBarsPadding()
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        TextField(
            value = text,
            onValueChange = onChange,
            placeholder = { Text(placeholder, style = BtType.body, color = Palette.subtle) },
            textStyle = BtType.body.copy(color = Palette.ink),
            maxLines = 6,
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            shape = RoundedCornerShape(22.dp),
            colors = TextFieldDefaults.colors(
                focusedContainerColor = Palette.surface2,
                unfocusedContainerColor = Palette.surface2,
                focusedIndicatorColor = Palette.surface2,
                unfocusedIndicatorColor = Palette.surface2,
                cursorColor = Palette.primary,
            ),
            modifier = Modifier.weight(1f).border(1.dp, Palette.field, RoundedCornerShape(22.dp)).testTag("composer"),
        )
        IconButton(
            onClick = onSend,
            enabled = text.isNotBlank(),
            modifier = Modifier
                .size(48.dp)
                .background(if (text.isNotBlank()) Palette.primary else Palette.surface2, RoundedCornerShape(50))
                .testTag("send"),
        ) {
            Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Send", tint = if (text.isNotBlank()) Palette.onPrimary else Palette.subtle)
        }
    }
}

/** A message sent from here that the server hasn't confirmed, or that didn't go out. */
@Composable
private fun OutgoingRow(out: ThreadModel.Outgoing, retry: () -> Unit, discard: () -> Unit) {
    Column(horizontalAlignment = Alignment.End, modifier = Modifier.fillMaxWidth()) {
        Bubble(mine = true, modifier = Modifier.semantics { contentDescription = "Sending: ${out.body}" }) {
            Text(out.body, style = BtType.body, color = Palette.onPrimary)
        }
        if (out.failed != null) {
            Text(out.failed, style = BtType.caption, color = Palette.danger, modifier = Modifier.padding(top = 2.dp))
            Row {
                TextButton(onClick = retry) { Text("Try again") }
                TextButton(onClick = discard) { Text("Delete", color = Palette.danger) }
            }
        } else {
            Text("Sending…", style = BtType.caption, color = Palette.subtle, modifier = Modifier.padding(top = 2.dp, end = 4.dp))
        }
    }
}

@Composable
private fun Bubble(mine: Boolean, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(18.dp, 18.dp, if (mine) 4.dp else 18.dp, if (mine) 18.dp else 4.dp)
    Box(
        modifier
            .widthIn(max = 300.dp)
            .then(if (mine) Modifier.background(Palette.primary, shape) else Modifier.elevation(1, shape).background(Palette.surface, shape))
            .padding(horizontal = 14.dp, vertical = 10.dp),
    ) { content() }
}

/**
 * One message: who sent it, the words, an announcement's Got it, a schedule
 * or task card, reactions, and its replies. Press and hold for reactions,
 * Reply in thread, Copy, Report and Delete. Your own messages show one tick
 * once sent and two once someone has read them; a tap shows who read it.
 */
@OptIn(ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
private fun MessageRow(
    message: Message,
    showName: Boolean,
    root: Boolean,
    receipts: ReadReceipts?,
    readersShown: Boolean,
    busy: Boolean,
    reactionsOn: Boolean,
    gotItOn: Boolean,
    onTap: () -> Unit,
    onLongPress: () -> Unit,
    onReaction: (String) -> Unit,
    onGotIt: () -> Unit,
    onThread: (() -> Unit)?,
) {
    val mine = message.mine
    Column(
        horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = if (showName) 8.dp else 0.dp, bottom = if (root) 12.dp else 0.dp)
            .testTag("message-${message.id}"),
    ) {
        if (showName) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 4.dp, bottom = 2.dp)) {
                Text(message.sender.name, style = BtType.caption, color = Palette.muted)
                message.sender.role?.label?.let { SmallChip(it, Tone.Primary) }
            }
        }
        Bubble(
            mine = mine && !message.deleted,
            modifier = Modifier.combinedClickable(onClick = onTap, onLongClick = onLongPress, onLongClickLabel = "Reply, react or report"),
        ) {
            val ink = if (mine && !message.deleted) Palette.onPrimary else Palette.ink
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (message.deleted) {
                    Text("This message was deleted", style = BtType.body.copy(fontStyle = FontStyle.Italic), color = Palette.muted)
                } else {
                    message.announcement?.let { Text(it.subject, style = BtType.bodyStrong, color = ink) }
                    val body = message.announcement?.let { message.body.removePrefix(it.subject).trimStart() } ?: message.body
                    if (body.isNotBlank()) Text(body, style = BtType.body, color = ink)
                    message.eventNotice?.let { EventNoticeCard(it) }
                    message.taskNotice?.let { TaskNoticeCard(it) }
                    if (gotItOn && message.announcement?.wantsGotIt == true) {
                        TextButton(
                            onClick = onGotIt,
                            enabled = !busy,
                            modifier = Modifier.background(Palette.primarySoft, RoundedCornerShape(12.dp)).testTag("gotIt"),
                        ) { Text(if (busy) "Saving…" else "Got it", style = BtType.label, color = Palette.primary) }
                    } else if (message.announcement?.acknowledged == true) {
                        Text("You said Got it", style = BtType.caption, color = if (mine) ink else Palette.success)
                    }
                }
            }
        }
        // Under the bubble: reactions, replies, time and ticks
        if (reactionsOn && message.reactions.isNotEmpty()) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(top = 4.dp)) {
                message.reactions.forEach { reaction ->
                    Text(
                        "${reaction.emoji} ${reaction.count}",
                        style = BtType.caption,
                        color = if (reaction.mine) Palette.primaryInk else Palette.ink,
                        modifier = Modifier
                            .heightIn(min = 32.dp)
                            .background(if (reaction.mine) Palette.primarySoft else Palette.surface, RoundedCornerShape(50))
                            .border(1.dp, if (reaction.mine) Palette.primary else Palette.line, RoundedCornerShape(50))
                            .clickable(role = Role.Button, enabled = !busy) { onReaction(reaction.emoji) }
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                            .semantics { contentDescription = "${reaction.emoji} from ${reaction.names.joinToString(", ")}" },
                    )
                }
            }
        }
        val thread = message.thread
        if (onThread != null && thread != null && thread.count > 0) {
            TextButton(onClick = onThread, modifier = Modifier.testTag("replies-${message.id}")) {
                Icon(Icons.Outlined.ChatBubbleOutline, null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.size(6.dp))
                Text(if (thread.count == 1) "1 reply" else "${thread.count} replies", style = BtType.label)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)) {
            message.sentAt?.let { Text(MessageFormat.messageTime(it), style = BtType.caption, color = Palette.subtle) }
            if (message.viaEmail) Text("· by email", style = BtType.caption, color = Palette.subtle)
            if (mine && receipts != null && receipts.appliesTo(message)) {
                val read = receipts.readersOf(message.id, message.sender.id).isNotEmpty()
                Icon(
                    if (read) Icons.Filled.DoneAll else Icons.Filled.Done,
                    contentDescription = if (read) "Read" else "Sent",
                    tint = if (read) Palette.primary else Palette.subtle,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
        if (readersShown && receipts != null && receipts.appliesTo(message)) Readers(message, receipts)
    }
}

/** Under a tapped message: when the other person read it, or who has seen it and when. */
@Composable
private fun Readers(message: Message, receipts: ReadReceipts) {
    val readers = receipts.readersOf(message.id, message.sender.id)
    val text = if (receipts.kind == ConversationKind.Direct) {
        readers.firstOrNull()?.let { reader -> reader.at?.let { "Read ${MessageFormat.readTime(it)}" } ?: "Read" } ?: "Not read yet"
    } else if (readers.isEmpty()) {
        "Not seen yet"
    } else {
        "Seen by ${readers.size}: " + readers.joinToString(", ") { reader -> reader.name + (reader.at?.let { " (${MessageFormat.readTime(it)})" } ?: "") }
    }
    Text(text, style = BtType.caption, color = Palette.muted, modifier = Modifier.padding(horizontal = 4.dp))
}

/** A schedule change: the event now, and what it was, crossed out. */
@Composable
private fun EventNoticeCard(notice: EventNotice) {
    fun line(snapshot: EventNotice.Snapshot) =
        listOfNotNull(ScheduleFormat.shortDate(snapshot.date), ScheduleFormat.timeRange(snapshot.start, snapshot.end), snapshot.location?.takeIf { it.isNotBlank() })
            .joinToString(" · ")
    val (label, tone) = when (notice.kind) {
        EventNotice.Kind.Cancelled -> "Cancelled" to Tone.Danger
        EventNotice.Kind.Restored -> "Back on" to Tone.Success
        else -> "Changed" to Tone.Warning
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(4.dp),
        modifier = Modifier.fillMaxWidth().background(Palette.surface2, RoundedCornerShape(14.dp)).padding(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            SmallChip(label, tone)
            Text(if (notice.eventType == EventType.Game) notice.title ?: "Game" else "Practice", style = BtType.bodyStrong, color = Palette.ink)
        }
        Text(
            line(notice.after),
            style = BtType.small,
            color = Palette.ink,
            textDecoration = if (notice.kind == EventNotice.Kind.Cancelled) TextDecoration.LineThrough else null,
        )
        val before = notice.before
        if (notice.kind == EventNotice.Kind.Changed && before != null && line(before) != line(notice.after)) {
            Text(line(before), style = BtType.small, color = Palette.muted, textDecoration = TextDecoration.LineThrough, modifier = Modifier.semantics { contentDescription = "Was ${line(before)}" })
        }
        notice.laterInSeries?.takeIf { it > 0 }?.let { Text(if (it == 1) "And 1 later practice" else "And $it later practices", style = BtType.caption, color = Palette.muted) }
    }
}

/** A task reminder: what's still to do. */
@Composable
private fun TaskNoticeCard(notice: TaskNotice) {
    Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.fillMaxWidth().background(Palette.surface2, RoundedCornerShape(14.dp)).padding(12.dp),
    ) {
        SmallChip("To do", Tone.Primary)
        notice.items.forEach { item ->
            Column {
                Text(item.title, style = BtType.bodyStrong, color = Palette.ink)
                val detail = listOfNotNull(item.dueDate?.let { "Due ${ScheduleFormat.shortDate(it)}" }, item.kidNames.takeIf { it.isNotEmpty() }?.joinToString(", "))
                if (detail.isNotEmpty()) Text(detail.joinToString(" · "), style = BtType.small, color = Palette.muted)
            }
        }
        if (notice.more > 0) Text(if (notice.more == 1) "And 1 more" else "And ${notice.more} more", style = BtType.caption, color = Palette.muted)
    }
}

/** Press and hold: react, reply in a thread, copy, report or delete. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MessageActions(
    message: Message,
    reactions: List<String>,
    canReplyInThread: Boolean,
    reportOn: Boolean,
    onDismiss: () -> Unit,
    onReaction: (String) -> Unit,
    onReply: () -> Unit,
    onReport: () -> Unit,
    onDelete: () -> Unit,
) {
    val clipboard = LocalClipboardManager.current
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = Palette.surface, contentWindowInsets = { WindowInsets(0) }) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 8.dp)) {
            if (reactions.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.SpaceEvenly, modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp)) {
                    reactions.forEach { emoji ->
                        val mine = message.reactions.any { it.emoji == emoji && it.mine }
                        Box(
                            contentAlignment = Alignment.Center,
                            modifier = Modifier
                                .size(48.dp)
                                .background(if (mine) Palette.primarySoft else Palette.surface2, RoundedCornerShape(50))
                                .clickable(role = Role.Button) {
                                    onDismiss()
                                    onReaction(emoji)
                                }
                                .testTag("react-$emoji"),
                        ) { Text(emoji, style = BtType.title) }
                    }
                }
                HorizontalDivider(color = Palette.line)
            }
            val colors = ListItemDefaults.colors(containerColor = Palette.surface)
            if (canReplyInThread) {
                ListItem(
                    headlineContent = { Text("Reply in thread") },
                    leadingContent = { Icon(Icons.Outlined.ChatBubbleOutline, null) },
                    colors = colors,
                    modifier = Modifier.clickable { onDismiss(); onReply() }.testTag("replyInThread"),
                )
            }
            if (message.body.isNotBlank()) {
                ListItem(
                    headlineContent = { Text("Copy") },
                    leadingContent = { Icon(Icons.Outlined.ContentCopy, null) },
                    colors = colors,
                    modifier = Modifier.clickable { clipboard.setText(AnnotatedString(message.body)); onDismiss() },
                )
            }
            if (reportOn && message.canReport) {
                ListItem(
                    headlineContent = { Text("Report", color = Palette.danger) },
                    leadingContent = { Icon(Icons.Outlined.Flag, null, tint = Palette.danger) },
                    colors = colors,
                    modifier = Modifier.clickable { onDismiss(); onReport() }.testTag("report"),
                )
            }
            if (message.canDelete) {
                ListItem(
                    headlineContent = { Text("Delete", color = Palette.danger) },
                    leadingContent = { Icon(Icons.Outlined.Delete, null, tint = Palette.danger) },
                    colors = colors,
                    modifier = Modifier.clickable { onDismiss(); onDelete() },
                )
            }
        }
    }
}

/** Why it's being reported (REPORT_REASON_LABELS). */
@Composable
fun ReportDialog(what: String, onDismiss: () -> Unit, onReport: (ReportReason) -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Report this $what") },
        text = {
            Column {
                Text("What's wrong with it? The team's coaches and BenchTalk are told; the person isn't.", style = BtType.small, color = Palette.muted)
                Spacer(Modifier.size(8.dp))
                ReportReason.entries.forEach { reason ->
                    Text(
                        reason.label,
                        style = BtType.body,
                        color = Palette.ink,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 48.dp)
                            .clickable(role = Role.Button) { onReport(reason) }
                            .padding(vertical = 12.dp)
                            .testTag("reason-${reason.wire}"),
                    )
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}
