package app.benchtalk.android.screens.family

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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Tag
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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiTime
import app.benchtalk.android.api.ConversationKind
import app.benchtalk.android.api.ConversationRow
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Palette
import kotlinx.coroutines.launch

/**
 * The family Messages tab: the team chat and channels, then private threads
 * and groups, then the staff they haven't written to yet. Reloads on pull,
 * on coming back, and on coming back from a thread (FamilyHome).
 */
@Composable
fun MessagesScreen(model: MessagesModel, list: LazyListState, padding: PaddingValues, topBar: @Composable () -> Unit, open: (conversationId: String) -> Unit) {
    val conversations by model.list.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val opening by model.opening.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Column(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        topBar()
        val loaded = conversations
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
                ) {
                    LazyColumn(
                        state = list,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
                        modifier = Modifier.fillMaxSize().testTag("conversations"),
                    ) {
                        item(key = "heading") { Heading("Messages", Modifier.padding(start = 4.dp, top = 8.dp)) }
                        if (loaded.conversations.isEmpty()) {
                            item(key = "empty") {
                                EmptyCard(Icons.Outlined.ChatBubbleOutline, "No conversations yet", "The team chat and your messages with the coaches show up here.")
                            }
                        }
                        model.sections(loaded).forEach { (title, rows) ->
                            item(key = "section-$title") {
                                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(title, style = BtType.label, color = Palette.muted, modifier = Modifier.padding(start = 4.dp))
                                    Card {
                                        rows.forEachIndexed { index, row ->
                                            if (index > 0) HorizontalDivider(color = Palette.line, modifier = Modifier.padding(start = 72.dp))
                                            ConversationRowView(row, busy = opening == row.rowId) {
                                                scope.launch { model.conversationId(row)?.let(open) }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            loadError != null -> LoadFailed("Can't load your messages", loadError!!, loading) { scope.launch { model.load() } }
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

/** One conversation: a tile, its name and badge, the latest message, when it came, and how many are unread. */
@Composable
private fun ConversationRowView(row: ConversationRow, busy: Boolean, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 64.dp)
            .clickable(enabled = !busy, role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp)
            .semantics(mergeDescendants = true) {}
            .testTag("conversation-${row.rowId}"),
    ) {
        ConversationTile(row)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    row.shownTitle,
                    style = if (row.unread > 0) BtType.bodyStrong else BtType.body,
                    color = Palette.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                row.staffRole?.label?.let { SmallChip(it, Tone.Primary) }
            }
            // The latest message, or for a staff member not written to yet, who they are
            val preview = row.lastMessagePreview?.takeIf { it.isNotBlank() } ?: row.subtitle
            Text(preview, style = BtType.small, color = Palette.muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            ApiTime.parse(row.lastMessageAt)?.let { Text(MessageFormat.listTime(it), style = BtType.caption, color = Palette.subtle) }
            if (busy) {
                CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
            } else if (row.unread > 0) {
                Text(
                    if (row.unread > 99) "99+" else row.unread.toString(),
                    style = BtType.caption,
                    color = Palette.onPrimary,
                    modifier = Modifier.background(Palette.primary, RoundedCornerShape(50)).padding(horizontal = 8.dp, vertical = 2.dp),
                )
            }
        }
    }
}

@Composable
private fun ConversationTile(row: ConversationRow) {
    val shape = if (row.kind == ConversationKind.Direct) CircleShape else RoundedCornerShape(12.dp)
    Box(contentAlignment = Alignment.Center, modifier = Modifier.size(44.dp).background(Palette.primarySoft, shape)) {
        when (row.kind) {
            ConversationKind.Team -> Icon(Icons.Outlined.Groups, null, tint = Palette.primary)
            ConversationKind.Channel -> Icon(Icons.Outlined.Tag, null, tint = Palette.primary)
            ConversationKind.Group -> Icon(Icons.Outlined.Groups, null, tint = Palette.primary)
            else -> {
                val initials = row.title.split(' ').filter { it.isNotBlank() }.take(2).joinToString("") { it.first().uppercase() }
                Text(initials, style = BtType.label, color = Palette.primaryInk)
            }
        }
    }
}
