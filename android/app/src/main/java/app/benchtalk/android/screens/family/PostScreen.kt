package app.benchtalk.android.screens.family

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.Comment
import app.benchtalk.android.api.Media
import app.benchtalk.android.api.PostDetail
import app.benchtalk.android.api.comment
import app.benchtalk.android.api.deleteComment
import app.benchtalk.android.api.post
import app.benchtalk.android.api.setLiked
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.ScreenGround
import app.benchtalk.android.screens.openWeb
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/** One post with its likes and comments. Changes flow back to the feed's copy. */
class PostModel(private val app: AppModel, val postId: String, private val feed: FeedModel) {
    val detail = MutableStateFlow<PostDetail?>(null)
    val loadError = MutableStateFlow<String?>(null)
    val actionError = MutableStateFlow<String?>(null)
    val sending = MutableStateFlow(false)

    /** Made once per comment and kept until it posts, so a retry posts once */
    private var clientId: String? = null

    suspend fun load() {
        try {
            set(app.call { app.api.post(postId) })
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (detail.value == null) loadError.value = failure.message
        }
    }

    private fun set(fresh: PostDetail) {
        detail.value = fresh
        feed.replace(fresh.post)
    }

    suspend fun like(liked: Boolean) {
        val before = detail.value ?: return
        val post = before.post
        detail.value = before.copy(post = post.copy(stats = post.stats.copy(liked = liked, likes = (post.stats.likes + if (liked) 1 else -1).coerceAtLeast(0))))
        try {
            set(app.call { app.api.setLiked(postId, liked) })
        } catch (failure: ApiFailure) {
            detail.value = before
            actionError.value = failure.message
        }
    }

    /** True once it's posted; the box keeps the words otherwise. */
    suspend fun send(body: String): Boolean {
        if (sending.value) return false
        sending.value = true
        val id = clientId ?: UUID.randomUUID().toString().also { clientId = it }
        return try {
            set(app.call { app.api.comment(postId, id, body.trim()) })
            clientId = null
            true
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
            false
        } finally {
            sending.value = false
        }
    }

    suspend fun delete(comment: Comment) {
        try {
            set(app.call { app.api.deleteComment(postId, comment.id) })
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        }
    }
}

@Composable
fun PostScreen(app: AppModel, model: PostModel, feed: FeedModel, onBack: () -> Unit, openVideo: (Media) -> Unit) {
    val detail by model.detail.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val sending by model.sending.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var draft by remember(model) { mutableStateOf("") }
    var askingTerms by remember { mutableStateOf(false) }
    var acting by remember { mutableStateOf<Comment?>(null) }
    var reporting by remember { mutableStateOf<Comment?>(null) }
    var blocking by remember { mutableStateOf<Comment?>(null) }
    BackHandler(onBack = onBack)
    LaunchedEffect(model) { model.load() }

    fun send() {
        if (draft.isBlank()) return
        if (app.needsTerms) {
            askingTerms = true
            return
        }
        val text = draft
        scope.launch { if (model.send(text)) draft = "" }
    }

    Column(Modifier.fillMaxSize().background(ScreenGround).statusBarsPadding().imePadding()) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("back")) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
            }
            Text("Post", style = BtType.title, color = Palette.ink, modifier = Modifier.semantics { heading() })
        }
        val loaded = detail
        when {
            loaded != null -> {
                val list = rememberLazyListState()
                LazyColumn(
                    state = list,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 16.dp),
                    modifier = Modifier.weight(1f).testTag("post"),
                ) {
                    item(key = "post") {
                        PostCard(
                            post = loaded.post,
                            onOpen = null,
                            onVideo = openVideo,
                            onLike = { liked -> scope.launch { model.like(liked) } },
                            actions = { PostMenu(loaded.post, feed, onDeleted = onBack) },
                        )
                    }
                    loaded.likedBy?.let { item(key = "likedBy") { Text("Liked by $it", style = BtType.small, color = Palette.muted, modifier = Modifier.padding(horizontal = 4.dp)) } }
                    if (loaded.comments.isEmpty()) {
                        item(key = "none") { Text("No comments yet.", style = BtType.small, color = Palette.muted, modifier = Modifier.padding(horizontal = 4.dp)) }
                    }
                    items(loaded.comments, key = { it.id }) { comment ->
                        CommentRow(comment, onLongPress = if (comment.canDelete || comment.canReport) ({ acting = comment }) else null)
                    }
                }
                HorizontalDivider(color = Palette.line)
                Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.fillMaxWidth().background(Palette.surface).navigationBarsPadding().padding(8.dp)) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { if (it.length <= 1000) draft = it },
                        placeholder = { Text("Add a comment") },
                        maxLines = 5,
                        modifier = Modifier.weight(1f).testTag("commentBox"),
                    )
                    IconButton(onClick = ::send, enabled = draft.isNotBlank() && !sending, modifier = Modifier.testTag("sendComment")) {
                        if (sending) CircularProgressIndicator(color = Palette.primary, modifier = Modifier.padding(10.dp))
                        else Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Send", tint = if (draft.isNotBlank()) Palette.primary else Palette.subtle)
                    }
                }
            }
            loadError != null -> LoadFailed("Can't open this post", loadError!!, false) { scope.launch { model.load() } }
            else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
        }
    }

    acting?.let { comment ->
        AlertDialog(
            onDismissRequest = { acting = null },
            title = { Text("This comment") },
            text = { Text(comment.body, maxLines = 3) },
            confirmButton = {
                Row {
                    if (comment.canReport) TextButton(onClick = { acting = null; reporting = comment }) { Text("Report") }
                    if (comment.canDelete) TextButton(onClick = { acting = null; scope.launch { model.delete(comment) } }) { Text("Delete", color = Palette.danger) }
                }
            },
            dismissButton = { TextButton(onClick = { acting = null }) { Text("Cancel") } },
        )
    }
    reporting?.let { comment ->
        ReportDialog(what = "comment", onDismiss = { reporting = null }, onReport = { reason ->
            reporting = null
            scope.launch { if (feed.report("comment", comment.id, reason) && comment.author.id != null) blocking = comment }
        })
    }
    blocking?.let { comment ->
        BlockAsk(comment.author, onDismiss = { blocking = null }) {
            scope.launch {
                feed.block(comment.author)
                if (detail?.post?.author?.id == comment.author.id) onBack() else model.load()
            }
        }
    }
    if (askingTerms) TermsDialog(app, onDone = { agreed -> askingTerms = false; if (agreed) send() })
    actionError?.let { message ->
        AlertDialog(
            onDismissRequest = { model.actionError.value = null },
            title = { Text("That didn't work") },
            text = { Text(message) },
            confirmButton = { TextButton(onClick = { model.actionError.value = null }) { Text("OK") } },
        )
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun CommentRow(comment: Comment, onLongPress: (() -> Unit)?) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onLongPress != null) Modifier.combinedClickable(onClick = onLongPress, onLongClick = onLongPress, onLongClickLabel = "Report or delete") else Modifier)
            .padding(horizontal = 4.dp, vertical = 4.dp)
            .testTag("comment-${comment.id}"),
    ) {
        AuthorAvatar(comment.author, size = 32)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(comment.author.name, style = BtType.label, color = Palette.ink)
                comment.author.role?.label?.let { Text(it, style = BtType.caption, color = Palette.primaryInk) }
                Text(FeedFormat.when_(comment.createdAt), style = BtType.caption, color = Palette.muted)
            }
            Text(comment.body, style = BtType.body, color = Palette.ink)
        }
    }
}

/** A video, full screen, playing from the file host. If it can't play here, the browser can try. */
// Decoder fallback is marked unstable in Media3; it's been there since ExoPlayer 2
@androidx.annotation.OptIn(UnstableApi::class)
@Composable
fun VideoScreen(media: Media, onBack: () -> Unit) {
    val context = LocalContext.current
    var failed by remember(media.url) { mutableStateOf(false) }
    val player = remember(media.url) {
        // A decoder that fails (some phones, the emulator) hands over to the next one, often the software one
        ExoPlayer.Builder(context, DefaultRenderersFactory(context).setEnableDecoderFallback(true)).build().apply {
            setMediaItem(MediaItem.fromUri(media.url))
            prepare()
            playWhenReady = true
        }
    }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlayerError(error: PlaybackException) {
                failed = true
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
        }
    }
    BackHandler(onBack = onBack)
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (failed) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.align(Alignment.Center).padding(32.dp),
            ) {
                Text("This video can't play on this phone.", style = BtType.bodyStrong, color = Color.White)
                TextButton(onClick = { openWeb(context, media.url) }, modifier = Modifier.testTag("openVideoWeb")) { Text("Open it in the browser", color = Color.White) }
            }
        } else {
            AndroidView(
                factory = { PlayerView(it).apply { this.player = player; setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING) } },
                modifier = Modifier.fillMaxSize().navigationBarsPadding().testTag("video"),
            )
        }
        IconButton(onClick = onBack, modifier = Modifier.statusBarsPadding().padding(8.dp).testTag("closeVideo")) {
            Icon(Icons.Filled.Close, contentDescription = "Close", tint = Color.White)
        }
    }
}
