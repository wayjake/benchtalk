package app.benchtalk.android.screens.family

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts.RequestPermission
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.ChatBubble
import androidx.compose.material.icons.filled.Checklist
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.SportsSoccer
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Media
import app.benchtalk.android.feed.ComposeModel
import app.benchtalk.android.api.Me
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.PushRoute
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Card
import app.benchtalk.android.design.Chip
import app.benchtalk.android.design.ChipTone
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Lockup
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.QuietButton
import app.benchtalk.android.design.ScreenGround
import app.benchtalk.android.design.elevation
import app.benchtalk.android.screens.openWeb
import app.benchtalk.android.screens.settings.BlockedPeopleScreen
import app.benchtalk.android.screens.settings.DeleteAccountScreen
import app.benchtalk.android.screens.settings.SettingsModel
import app.benchtalk.android.screens.settings.SettingsScreen
import kotlinx.coroutines.launch

/** The family side's tabs, in order (Decision 6). */
enum class FamilyTab(val label: String, val icon: ImageVector, val webPath: String, val coming: String) {
    Schedule("Schedule", Icons.Filled.CalendarMonth, "family", ""),
    Messages("Messages", Icons.Filled.ChatBubble, "family/messages", "The team chat and your messages with the coaches are coming to the app next. Until then, they're on the web."),
    Feed("Feed", Icons.Filled.PhotoLibrary, "family/feed", "The team's photos and videos are coming to the app soon. Until then, they're on the web."),
    Todo("To do", Icons.Filled.Checklist, "family/todo", "What the coaches need from you is coming to the app soon. Until then, it's on the web."),
    Finances("Finances", Icons.Filled.CreditCard, "family/finances", "What you owe and paying with Venmo or Zelle are coming to the app soon. Until then, they're on the web."),
}

/** What the family side keeps while the app runs (AppModel.keep): the tab, the pushed screens, each tab's model and scroll. */
private class FamilyState(app: AppModel) {
    val tab = mutableStateOf(FamilyTab.Schedule)
    val stack = mutableStateListOf<Pushed>()
    val schedule = ScheduleModel(app)
    val messages = MessagesModel(app)
    val todo = TodoModel(app)
    val finances = FinancesModel(app)
    val feed = FeedModel(app)
    val scheduleList = LazyListState()
    val messagesList = LazyListState()
    val todoList = LazyListState()
    val financesList = LazyListState()
    val feedList = LazyListState()
}

/** A screen pushed over the tabs. Each keeps its model, so Back returns to it as it was. */
private sealed interface Pushed {
    data class Thread(val model: ThreadModel) : Pushed
    data class Settings(val model: SettingsModel) : Pushed
    data object Blocked : Pushed
    data object DeleteAccount : Pushed
    data class Claim(val form: ClaimForm) : Pushed
    data class Post(val model: PostModel) : Pushed
    data class Video(val media: Media) : Pushed
    data class Compose(val model: ComposeModel) : Pushed
}

/**
 * The family side (Decision 6): Schedule · Messages · Feed · To do ·
 * Finances, with Settings under the menu. While a tab's feature is off
 * (/config) it says it's coming and opens the same page on the web.
 */
@Composable
fun FamilyHome(app: AppModel, me: Me) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // Kept on the app model, so a rotation, the photo picker or Venmo come back to the same place
    val kept = app.keep("family") { FamilyState(app) }
    val scope = rememberCoroutineScope()
    var tab by kept.tab
    val stack = kept.stack
    val schedule = kept.schedule
    val messages = kept.messages
    val todo = kept.todo
    val scheduleList = kept.scheduleList
    val messagesList = kept.messagesList
    val todoList = kept.todoList
    val finances = kept.finances
    val financesList = kept.financesList
    val financesOn = app.isOn(FeatureId.FinancesFamily)
    val feed = kept.feed
    val feedList = kept.feedList
    val feedOn = app.isOn(FeatureId.FeedView)
    val postOn = feedOn && app.isOn(FeatureId.FeedPost)
    var askingTermsToPost by remember { mutableStateOf(false) }
    val messagesOn = app.isOn(FeatureId.MessagesInbox)
    val todoOn = app.isOn(FeatureId.TasksFamily)
    val tasks by todo.list.collectAsStateWithLifecycle()
    // Kept here so the badge shows before the tab is opened
    val conversations by messages.list.collectAsStateWithLifecycle()
    val arrivals by app.push.arrivals.collectAsStateWithLifecycle()
    val pending by app.push.pending.collectAsStateWithLifecycle()
    val blocks by app.blocksVersion.collectAsStateWithLifecycle()

    // Everything loads on show and again on each return to the foreground
    LaunchedEffect(Unit) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            launch { schedule.load() }
            if (messagesOn) launch { messages.load() }
            if (todoOn) launch { todo.load() }
            if (financesOn) launch { finances.load() }
            if (feedOn) launch { feed.load() }
        }
    }
    // A push while the app is open, or a block: the badge and lists catch up
    LaunchedEffect(arrivals, blocks) {
        if (arrivals > 0 || blocks > 0) {
            schedule.load()
            if (messagesOn) messages.load()
            if (todoOn) todo.load()
            if (financesOn) finances.load()
            if (feedOn) feed.load()
        }
    }

    fun openThread(conversationId: String, replyTo: String? = null) {
        messages.markSeen(conversationId)
        stack += Pushed.Thread(ThreadModel(app, conversationId))
        if (replyTo != null) stack += Pushed.Thread(ThreadModel(app, conversationId, rootId = replyTo))
    }

    fun openPost(postId: String) {
        stack += Pushed.Post(PostModel(app, postId, feed))
    }

    fun newPost() {
        if (app.needsTerms) {
            askingTermsToPost = true
            return
        }
        val teams = (app.me?.family.orEmpty()).map { it.teamId to it.teamName }.distinctBy { it.first }
        stack += Pushed.Compose(ComposeModel(app, context.applicationContext, teams))
    }

    fun pop() {
        val top = stack.removeLastOrNull()
        // Coming back from a thread: the list shows what changed (unread, latest)
        if (top is Pushed.Thread && messagesOn) app.push.arrived()
    }

    // A tapped notification: its tab, and its conversation when it names one
    LaunchedEffect(pending) {
        val route = pending ?: return@LaunchedEffect
        app.push.pending.value = null
        when (route) {
            PushRoute.Schedule -> { stack.clear(); tab = FamilyTab.Schedule }
            is PushRoute.Messages -> {
                stack.clear()
                tab = FamilyTab.Messages
                if (messagesOn && route.conversationId != null) openThread(route.conversationId, route.replyTo)
            }
            is PushRoute.Feed -> {
                stack.clear()
                tab = FamilyTab.Feed
                if (feedOn && route.postId != null) openPost(route.postId)
            }
            PushRoute.Todo -> { stack.clear(); tab = FamilyTab.Todo }
            PushRoute.Finances -> { stack.clear(); tab = FamilyTab.Finances }
            is PushRoute.Web -> openWeb(context, app.client.web(route.path))
        }
    }

    val topBar: @Composable () -> Unit = {
        TopBar(app, me, openSettings = { stack += Pushed.Settings(SettingsModel(app)) })
    }

    // Deeper slides in from the right; back slides it away again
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
            is Pushed.Thread -> ThreadScreen(app, top.model, onBack = ::pop, openReplies = { rootId ->
                stack += Pushed.Thread(ThreadModel(app, top.model.conversationId, rootId = rootId))
            })
            is Pushed.Settings -> SettingsScreen(app, top.model, onBack = ::pop, openBlocked = { stack += Pushed.Blocked }, openDelete = { stack += Pushed.DeleteAccount })
            Pushed.Blocked -> BlockedPeopleScreen(app, onBack = ::pop)
            Pushed.DeleteAccount -> DeleteAccountScreen(app, onBack = ::pop)
            is Pushed.Claim -> ClaimScreen(app, finances, top.form, onBack = ::pop)
            is Pushed.Post -> PostScreen(app, top.model, feed, onBack = ::pop, openVideo = { stack += Pushed.Video(it) })
            is Pushed.Video -> VideoScreen(top.media, onBack = ::pop)
            is Pushed.Compose -> ComposeScreen(app, top.model, onPosted = { detail ->
                feed.added(detail)
                stack.remove(top)
                scope.launch { feedList.scrollToItem(0) }
            }, onBack = { stack.remove(top) })
            null -> Scaffold(
                containerColor = Palette.canvas,
                bottomBar = {
                    NavigationBar(containerColor = Palette.surface, modifier = Modifier.elevation(2, RoundedCornerShape(0.dp))) {
                        FamilyTab.entries.forEach { item ->
                            val unread = when (item) {
                                FamilyTab.Messages -> conversations?.conversations?.sumOf { it.unread } ?: 0
                                FamilyTab.Todo -> tasks?.open ?: 0
                                else -> 0
                            }
                            NavigationBarItem(
                                selected = tab == item,
                                onClick = { tab = item },
                                icon = {
                                    BadgedBox(badge = { if (unread > 0) Badge { Text(if (unread > 99) "99+" else unread.toString()) } }) {
                                        Icon(item.icon, contentDescription = null)
                                    }
                                },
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
                        FamilyTab.Schedule -> ScheduleScreen(app, schedule, scheduleList, padding, topBar)
                        FamilyTab.Messages ->
                            if (messagesOn) MessagesScreen(messages, messagesList, padding, topBar, open = { openThread(it) })
                            else ComingTab(app, tab, padding, topBar)
                        FamilyTab.Feed ->
                            if (feedOn) FeedScreen(
                                app, feed, feedList, padding, topBar,
                                canPost = postOn,
                                openPost = { openPost(it.id) },
                                openVideo = { stack += Pushed.Video(it) },
                                newPost = ::newPost,
                            )
                            else ComingTab(app, tab, padding, topBar)
                        FamilyTab.Todo ->
                            if (todoOn) TodoScreen(app, todo, todoList, padding, topBar)
                            else ComingTab(app, tab, padding, topBar)
                        FamilyTab.Finances ->
                            if (financesOn) FinancesScreen(app, finances, financesList, padding, topBar, openClaim = { team ->
                                val methods = finances.finances.value?.methods.orEmpty()
                                stack += Pushed.Claim(ClaimForm(team.teamId, team.teamName, team.claim?.suggestedCents, team.claim?.method ?: methods.firstOrNull()?.id ?: "venmo"))
                            })
                            else ComingTab(app, tab, padding, topBar)
                    }
                }
            }
        }
    }

    if (askingTermsToPost) {
        TermsDialog(app, onDone = { agreed ->
            askingTermsToPost = false
            if (agreed) newPost()
        })
    }

    NotifyAsk(app)
}

/** The logo, and the menu top right. */
@Composable
private fun TopBar(app: AppModel, me: Me, openSettings: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().statusBarsPadding().padding(start = 16.dp, end = 4.dp, top = 4.dp),
    ) {
        Lockup(tile = 32.dp)
        Spacer(Modifier.weight(1f))
        AccountMenu(app, me, openSettings)
    }
}

/** Settings, the coach side on the web for staff, the legal links, Sign out. */
@Composable
private fun AccountMenu(app: AppModel, me: Me, openSettings: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    val config by app.config.collectAsStateWithLifecycle()
    val links = config?.links
    Box {
        IconButton(onClick = { open = true }, modifier = Modifier.testTag("menu")) {
            Icon(Icons.Filled.Menu, contentDescription = "Menu", tint = Palette.ink)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            Text(me.user.name ?: me.user.email, style = BtType.label, color = Palette.muted, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            if (app.isOn(FeatureId.AccountSettings)) {
                DropdownMenuItem(
                    text = { Text("Settings") },
                    leadingIcon = { Icon(Icons.Outlined.Settings, null) },
                    onClick = { open = false; openSettings() },
                    modifier = Modifier.testTag("settings"),
                )
            }
            // Coaching isn't in the Android app yet: each team opens on the web
            me.staff.forEach { team ->
                DropdownMenuItem(
                    text = { Text("Coach ${team.name}") },
                    leadingIcon = { Icon(Icons.Outlined.SportsSoccer, null) },
                    onClick = { open = false; openWeb(context, app.client.web("dashboard/team/${team.code}")) },
                )
            }
            HorizontalDivider(color = Palette.line)
            links?.privacy?.let { url -> DropdownMenuItem(text = { Text("Privacy policy") }, onClick = { open = false; openWeb(context, url) }) }
            links?.terms?.let { url -> DropdownMenuItem(text = { Text("Terms") }, onClick = { open = false; openWeb(context, url) }) }
            links?.support?.let { url -> DropdownMenuItem(text = { Text("Help and support") }, onClick = { open = false; openWeb(context, url) }) }
            HorizontalDivider(color = Palette.line)
            DropdownMenuItem(
                text = { Text("Sign out", color = Palette.danger) },
                leadingIcon = { Icon(Icons.AutoMirrored.Filled.ExitToApp, contentDescription = null, tint = Palette.danger) },
                onClick = {
                    open = false
                    scope.launch { app.signOut() }
                },
                modifier = Modifier.testTag("signOutMenu"),
            )
        }
    }
}

/** A tab that isn't in the app yet: what it will hold, and the web page now. */
@Composable
private fun ComingTab(app: AppModel, tab: FamilyTab, padding: PaddingValues, topBar: @Composable () -> Unit) {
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
                    PrimaryButton("Open on the web", onClick = { openWeb(context, app.client.web(tab.webPath)) }, modifier = Modifier.testTag("openWeb"))
                }
            }
        }
    }
}

/** An empty state inside a card. */
@Composable
fun EmptyCard(icon: ImageVector, title: String, message: String) {
    Card {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.fillMaxWidth().padding(24.dp),
        ) {
            Box(contentAlignment = Alignment.Center, modifier = Modifier.size(52.dp).background(Palette.primarySoft, RoundedCornerShape(14.dp))) {
                Icon(icon, contentDescription = null, tint = Palette.primary)
            }
            Text(title, style = BtType.bodyStrong, color = Palette.ink, textAlign = TextAlign.Center)
            Text(message, style = BtType.small, color = Palette.muted, textAlign = TextAlign.Center)
        }
    }
}

/**
 * The app's own ask before Android's (Fiverr and Rocket Money's pattern in
 * docs/native-app.md): what they'll get, then Turn on or Not now. Shown once,
 * after the first RSVP or message.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun NotifyAsk(app: AppModel) {
    val asking by app.push.asking.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val permission = rememberLauncherForActivityResult(RequestPermission()) { scope.launch { app.refreshPush() } }
    if (!asking) return
    ModalBottomSheet(onDismissRequest = { app.push.asking.value = false }, containerColor = Palette.surface) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp), modifier = Modifier.navigationBarsPadding().padding(24.dp)) {
            Icon(Icons.Outlined.NotificationsActive, contentDescription = null, tint = Palette.primary, modifier = Modifier.size(34.dp))
            Heading("Know when practice moves")
            Text(
                "Get a notification when the schedule changes, a coach writes to you or the team, or something needs your answer. You choose which kinds in Settings.",
                style = BtType.body,
                color = Palette.muted,
            )
            PrimaryButton("Turn on notifications", modifier = Modifier.testTag("allowNotifications"), onClick = {
                app.push.asking.value = false
                if (Build.VERSION.SDK_INT >= 33) permission.launch(Manifest.permission.POST_NOTIFICATIONS) else scope.launch { app.refreshPush() }
            })
            QuietButton("Not now", modifier = Modifier.testTag("notNowNotifications"), onClick = { app.push.asking.value = false })
        }
    }
}
