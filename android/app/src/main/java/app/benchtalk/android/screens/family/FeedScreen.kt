package app.benchtalk.android.screens.family

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Comment
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.PhotoLibrary
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExtendedFloatingActionButton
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
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.ApiTime
import app.benchtalk.android.api.Author
import app.benchtalk.android.api.Media
import app.benchtalk.android.api.Post
import app.benchtalk.android.api.PostDetail
import app.benchtalk.android.api.ReportReason
import app.benchtalk.android.api.deletePost
import app.benchtalk.android.api.feed
import app.benchtalk.android.api.report
import app.benchtalk.android.api.setBlocked
import app.benchtalk.android.api.setLiked
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Palette
import app.benchtalk.android.screens.UpdateAvailableCard
import coil3.compose.AsyncImage
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** The Feed tab's posts (feed.view), newest first, paged back by post id. */
class FeedModel(private val app: AppModel) {
    private val _posts = MutableStateFlow<List<Post>?>(null)
    val posts: StateFlow<List<Post>?> = _posts.asStateFlow()
    val hasMore = MutableStateFlow(false)
    val loadError = MutableStateFlow<String?>(null)
    val loading = MutableStateFlow(false)
    val loadingMore = MutableStateFlow(false)
    val actionError = MutableStateFlow<String?>(null)

    /** The newest page, on first show, pull to refresh and coming back to the app. A failure keeps what's on screen. */
    suspend fun load() {
        if (loading.value) return
        loading.value = true
        try {
            val page = app.call { app.api.feed() }
            if (_posts.value != page.posts) _posts.value = page.posts
            hasMore.value = page.hasMore
            loadError.value = null
        } catch (failure: ApiFailure) {
            if (_posts.value == null) loadError.value = failure.message
        } finally {
            loading.value = false
        }
    }

    suspend fun loadOlder() {
        val oldest = _posts.value?.lastOrNull() ?: return
        if (!hasMore.value || loadingMore.value) return
        loadingMore.value = true
        try {
            val page = app.call { app.api.feed(before = oldest.id) }
            _posts.update { list -> list.orEmpty() + page.posts.filter { new -> list.orEmpty().none { it.id == new.id } } }
            hasMore.value = page.hasMore
        } catch (_: ApiFailure) {
            // Scrolling to the end again tries again
        } finally {
            loadingMore.value = false
        }
    }

    /** Shows the like straight away; the server's answer settles the count. */
    suspend fun like(post: Post, liked: Boolean) {
        replace(post.copy(stats = post.stats.copy(liked = liked, likes = (post.stats.likes + if (liked) 1 else -1).coerceAtLeast(0))))
        try {
            replace(app.call { app.api.setLiked(post.id, liked) }.post)
        } catch (failure: ApiFailure) {
            replace(post)
            actionError.value = failure.message
        }
    }

    fun replace(post: Post) = _posts.update { list -> list?.map { if (it.id == post.id) post else it } }

    fun added(detail: PostDetail) = _posts.update { list -> listOf(detail.post) + list.orEmpty().filter { it.id != detail.post.id } }

    fun removed(postId: String) = _posts.update { list -> list?.filter { it.id != postId } }

    suspend fun delete(post: Post): Boolean = try {
        app.call { app.api.deletePost(post.id) }
        removed(post.id)
        true
    } catch (failure: ApiFailure) {
        actionError.value = failure.message
        false
    }

    suspend fun report(kind: String, targetId: String, reason: ReportReason): Boolean = try {
        app.call { app.api.report(kind, targetId, reason) }
        true
    } catch (failure: ApiFailure) {
        actionError.value = failure.message
        false
    }

    /** Their posts and comments drop out everywhere. */
    suspend fun block(author: Author) {
        val userId = author.id ?: return
        try {
            app.call { app.api.setBlocked(userId, true) }
            _posts.update { list -> list?.filter { it.author.id != userId } }
            app.blocksChanged()
        } catch (failure: ApiFailure) {
            actionError.value = failure.message
        }
    }
}

object FeedFormat {
    fun when_(createdAt: String?): String = ApiTime.parse(createdAt)?.let { MessageFormat.listTime(it) } ?: ""

    fun likes(count: Int) = if (count == 1) "1 like" else "$count likes"

    fun comments(count: Int) = if (count == 1) "1 comment" else "$count comments"
}

/** The Feed tab: the team's photos and videos, likes and comments, and New post. */
@Composable
fun FeedScreen(
    app: AppModel,
    model: FeedModel,
    list: LazyListState,
    padding: PaddingValues,
    topBar: @Composable () -> Unit,
    canPost: Boolean,
    openPost: (Post) -> Unit,
    openVideo: (Media) -> Unit,
    newPost: () -> Unit,
) {
    val posts by model.posts.collectAsStateWithLifecycle()
    val loadError by model.loadError.collectAsStateWithLifecycle()
    val loading by model.loading.collectAsStateWithLifecycle()
    val actionError by model.actionError.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    Box(Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
        Column(Modifier.fillMaxSize()) {
            topBar()
            val loaded = posts
            when {
                loaded != null -> {
                    var refreshing by remember { mutableStateOf(false) }
                    PullToRefreshBox(
                        isRefreshing = refreshing,
                        onRefresh = { scope.launch { refreshing = true; model.load(); refreshing = false } },
                        modifier = Modifier.weight(1f),
                    ) { FeedList(app, loaded, model, list, openPost, openVideo) }
                }
                loadError != null -> LoadFailed("Can't load the feed", loadError!!, loading) { scope.launch { model.load() } }
                else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) }
            }
        }
        if (canPost && posts != null) {
            ExtendedFloatingActionButton(
                onClick = newPost,
                containerColor = Palette.primary,
                contentColor = Palette.onPrimary,
                icon = { Icon(Icons.Filled.Add, contentDescription = null) },
                text = { Text("New post", style = BtType.label) },
                modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp).testTag("newPost"),
            )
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
private fun FeedList(app: AppModel, posts: List<Post>, model: FeedModel, list: LazyListState, openPost: (Post) -> Unit, openVideo: (Media) -> Unit) {
    val loadingMore by model.loadingMore.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    // Near the end: the next page
    LaunchedEffect(list, posts.size) {
        snapshotFlow { list.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0 }
            .distinctUntilChanged()
            .filter { it >= list.layoutInfo.totalItemsCount - 3 }
            .collect { model.loadOlder() }
    }
    LazyColumn(
        state = list,
        verticalArrangement = Arrangement.spacedBy(12.dp),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp),
        modifier = Modifier.fillMaxSize().testTag("feed"),
    ) {
        item(key = "heading") { Text("Feed", style = BtType.display, color = Palette.ink, modifier = Modifier.padding(start = 4.dp, top = 8.dp).semantics { heading() }) }
        if (app.updateAvailable) item(key = "update") { UpdateAvailableCard(app) }
        if (posts.isEmpty()) {
            item(key = "empty") { EmptyCard(Icons.Outlined.PhotoLibrary, "No posts yet", "Photos and videos from games and practices show up here.") }
        }
        items(posts, key = { it.id }) { post ->
            PostCard(
                post = post,
                onOpen = { openPost(post) },
                onVideo = openVideo,
                onLike = { liked -> scope.launch { model.like(post, liked) } },
                actions = { PostMenu(post, model) },
            )
        }
        if (loadingMore) item(key = "more") { Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Palette.primary) } }
    }
}

/** Delete (theirs, or staff) and Report (anyone else's), then the offer to block. */
@Composable
fun PostMenu(post: Post, model: FeedModel, onDeleted: () -> Unit = {}) {
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    var reporting by remember { mutableStateOf(false) }
    var blocking by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    if (!post.canDelete && !post.canReport) return
    Box {
        IconButton(onClick = { open = true }, modifier = Modifier.testTag("postMenu")) {
            Icon(Icons.Filled.MoreVert, contentDescription = "More", tint = Palette.muted)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (post.canReport) DropdownMenuItem(text = { Text("Report") }, onClick = { open = false; reporting = true }, modifier = Modifier.testTag("reportPost"))
            if (post.canDelete) DropdownMenuItem(text = { Text("Delete post", color = Palette.danger) }, onClick = { open = false; deleting = true }, modifier = Modifier.testTag("deletePost"))
        }
    }
    if (reporting) {
        ReportDialog(what = "post", onDismiss = { reporting = false }, onReport = { reason ->
            reporting = false
            scope.launch { if (model.report("post", post.id, reason) && post.author.id != null) blocking = true }
        })
    }
    if (blocking) BlockAsk(post.author, onDismiss = { blocking = false }) { scope.launch { model.block(post.author); onDeleted() } }
    if (deleting) {
        AlertDialog(
            onDismissRequest = { deleting = false },
            title = { Text("Delete this post?") },
            text = { Text("Its photos and videos are deleted too, for everyone on the team.") },
            confirmButton = {
                TextButton(onClick = {
                    deleting = false
                    scope.launch { if (model.delete(post)) onDeleted() }
                }) { Text("Delete", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { deleting = false }) { Text("Keep it") } },
        )
    }
}

/** After a report: block its author too? */
@Composable
fun BlockAsk(author: Author, onDismiss: () -> Unit, onBlock: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Thanks for reporting it") },
        text = { Text("The coaches and BenchTalk will look at it. Do you also want to block ${author.name}? You'll stop seeing what they post, and they aren't told.") },
        confirmButton = {
            TextButton(onClick = { onDismiss(); onBlock() }, modifier = Modifier.testTag("block")) { Text("Block ${author.firstName}", color = Palette.danger) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Not now") } },
    )
}

/** One post: who and when, its photos and videos, the caption, likes and comments. */
@Composable
fun PostCard(
    post: Post,
    onOpen: (() -> Unit)?,
    onVideo: (Media) -> Unit,
    onLike: (Boolean) -> Unit,
    actions: @Composable () -> Unit,
) {
    Card(Modifier.testTag("post-${post.id}")) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 16.dp, end = 4.dp, top = 12.dp, bottom = 8.dp)) {
            AuthorAvatar(post.author)
            Column(Modifier.weight(1f).padding(start = 10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(post.author.name, style = BtType.bodyStrong, color = Palette.ink, maxLines = 1)
                    post.author.role?.label?.let { Text(it, style = BtType.caption, color = Palette.primaryInk, modifier = Modifier.background(Palette.primarySoft, CircleShape).padding(horizontal = 8.dp, vertical = 2.dp)) }
                }
                Text(listOfNotNull(post.teamName, FeedFormat.when_(post.createdAt).ifEmpty { null }).joinToString(" · "), style = BtType.caption, color = Palette.muted)
            }
            actions()
        }
        if (post.media.isNotEmpty()) MediaPager(post.media, onVideo)
        post.caption?.let { Text(it, style = BtType.body, color = Palette.ink, modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp)) }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 4.dp, end = 12.dp, top = 4.dp, bottom = 4.dp)) {
            val liked = post.stats.liked
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .clickable { onLike(!liked) }
                    .heightIn(min = 48.dp)
                    .padding(horizontal = 12.dp)
                    .semantics { contentDescription = if (liked) "Unlike" else "Like"; stateDescription = FeedFormat.likes(post.stats.likes) }
                    .testTag("like"),
            ) {
                Icon(if (liked) Icons.Filled.Favorite else Icons.Outlined.FavoriteBorder, contentDescription = null, tint = if (liked) Palette.danger else Palette.muted)
                Text(post.stats.likes.toString(), style = BtType.label, color = Palette.muted)
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .then(if (onOpen != null) Modifier.clickable(onClick = onOpen) else Modifier)
                    .heightIn(min = 48.dp)
                    .padding(horizontal = 12.dp)
                    .semantics { contentDescription = FeedFormat.comments(post.stats.comments) }
                    .testTag("comments"),
            ) {
                Icon(Icons.AutoMirrored.Outlined.Comment, contentDescription = null, tint = Palette.muted)
                Text(post.stats.comments.toString(), style = BtType.label, color = Palette.muted)
            }
        }
    }
}

@Composable
fun AuthorAvatar(author: Author, size: Int = 36) {
    val initials = author.name.split(' ').filter { it.isNotBlank() }.take(2).joinToString("") { it.first().uppercase() }
    Box(Modifier.size(size.dp).background(Palette.primarySoft, CircleShape), contentAlignment = Alignment.Center) {
        Text(initials, style = BtType.caption, color = Palette.primaryInk)
    }
}

/** A post's photos and videos, one at a time, swiped sideways, with dots. Shaped by the first one. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MediaPager(media: List<Media>, onVideo: (Media) -> Unit) {
    val aspect = media.first().aspect
    if (media.size == 1) {
        MediaTile(media.first(), aspect, onVideo)
        return
    }
    val pager = rememberPagerState { media.size }
    Box {
        HorizontalPager(state = pager, modifier = Modifier.fillMaxWidth()) { page -> MediaTile(media[page], aspect, onVideo) }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.align(Alignment.BottomCenter).padding(10.dp)) {
            repeat(media.size) { index ->
                Box(Modifier.size(7.dp).clip(CircleShape).background(if (index == pager.currentPage) Color.White else Color.White.copy(alpha = 0.5f)))
            }
        }
    }
}

@Composable
private fun MediaTile(media: Media, aspect: Float, onVideo: (Media) -> Unit) {
    val video = media.type == Media.Type.Video
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxWidth()
            .aspectRatio(aspect)
            .background(Palette.surface2)
            .then(if (video) Modifier.clickable { onVideo(media) }.semantics { contentDescription = "Play video" } else Modifier.semantics { contentDescription = "Photo" }),
    ) {
        media.picture?.let { AsyncImage(model = it, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
        if (video) {
            Box(Modifier.size(56.dp).background(Color.Black.copy(alpha = 0.55f), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.PlayArrow, contentDescription = null, tint = Color.White, modifier = Modifier.size(32.dp))
            }
        }
    }
}
