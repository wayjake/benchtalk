package app.benchtalk.android.screens.family

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.AddPhotoAlternate
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.benchtalk.android.api.PostDetail
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.feed.ComposeModel
import app.benchtalk.android.screens.settings.PushedScaffold
import coil3.compose.AsyncImage
import kotlinx.coroutines.launch

/**
 * New post: pick up to 10 photos and videos (the system Photo Picker, so
 * the app asks for no media permission), a caption, and Post. Each file
 * uploads as soon as it's picked; Post waits until they all have.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ComposeScreen(app: AppModel, model: ComposeModel, onPosted: (PostDetail) -> Unit, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    var leaving by remember { mutableStateOf(false) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(ComposeModel.MAX_FILES)) { uris ->
        model.add(uris)
    }
    fun openPicker() = pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
    fun back() {
        if (model.items.isEmpty() && model.caption.isBlank()) {
            model.close()
            onBack()
        } else {
            leaving = true
        }
    }

    PushedScaffold(title = "New post", onBack = ::back) {
        Column(
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            if (model.teams.size > 1) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Post to", style = BtType.label, color = Palette.ink)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        model.teams.forEach { (id, name) ->
                            FilterChip(
                                selected = model.teamId == id,
                                // Drafts belong to one team: the team is fixed once a file is picked
                                enabled = model.items.isEmpty(),
                                onClick = { model.teamId = id },
                                label = { Text(name) },
                                colors = FilterChipDefaults.filterChipColors(selectedContainerColor = Palette.primarySoft, selectedLabelColor = Palette.primaryInk),
                            )
                        }
                    }
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                model.items.forEach { item -> PickedTile(item, onRemove = { model.remove(item) }, onRetry = { model.retry(item) }) }
                if (model.room > 0) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                        modifier = Modifier
                            .size(104.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Palette.primarySoft)
                            .clickable(onClick = ::openPicker)
                            .testTag("addMedia"),
                    ) {
                        Icon(Icons.Outlined.AddPhotoAlternate, contentDescription = null, tint = Palette.primary)
                        Text(if (model.items.isEmpty()) "Add photos" else "Add more", style = BtType.caption, color = Palette.primary)
                    }
                }
            }
            OutlinedTextField(
                value = model.caption,
                onValueChange = { if (it.length <= 500) model.caption = it },
                label = { Text("Caption") },
                placeholder = { Text("What happened?") },
                minLines = 2,
                modifier = Modifier.fillMaxWidth().testTag("caption"),
            )
            model.error?.let { ErrorBanner(it) }
        }
        val converting = model.items.any { it.state == ComposeModel.Picked.State.Converting }
        val uploading = model.items.any { it.state == ComposeModel.Picked.State.Preparing || it.state == ComposeModel.Picked.State.Uploading }
        PrimaryButton(
            when {
                model.posting -> "Posting…"
                converting -> "Getting the video ready…"
                uploading -> "Uploading…"
                else -> "Post"
            },
            busy = model.posting,
            enabled = model.ready,
            onClick = {
                if (app.needsTerms) return@PrimaryButton
                scope.launch { model.post()?.let(onPosted) }
            },
            modifier = Modifier.fillMaxWidth().navigationBarsPadding().imePadding().padding(16.dp).testTag("publish"),
        )
    }

    if (leaving) {
        AlertDialog(
            onDismissRequest = { leaving = false },
            title = { Text("Discard this post?") },
            text = { Text("The photos and videos you added won't be posted.") },
            confirmButton = {
                TextButton(onClick = {
                    leaving = false
                    model.close()
                    onBack()
                }, modifier = Modifier.testTag("discard")) { Text("Discard", color = Palette.danger) }
            },
            dismissButton = { TextButton(onClick = { leaving = false }) { Text("Keep editing") } },
        )
    }
}

@Composable
private fun PickedTile(item: ComposeModel.Picked, onRemove: () -> Unit, onRetry: () -> Unit) {
    Box(
        Modifier
            .size(104.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(Palette.surface2)
            .then(if (item.state == ComposeModel.Picked.State.Failed) Modifier.clickable(onClick = onRetry) else Modifier)
            .semantics {
                contentDescription = when (item.state) {
                    ComposeModel.Picked.State.Uploaded -> if (item.isVideo) "Video, uploaded" else "Photo, uploaded"
                    ComposeModel.Picked.State.Failed -> "Didn't upload. Tap to try again"
                    ComposeModel.Picked.State.Converting -> "Getting the video ready, ${(item.converted * 100).toInt()}%"
                    else -> "Uploading"
                }
            }
            .testTag("picked"),
    ) {
        AsyncImage(model = item.preview ?: item.uri, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        when (item.state) {
            ComposeModel.Picked.State.Preparing, ComposeModel.Picked.State.Uploading ->
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = Color.White, modifier = Modifier.size(28.dp))
                }
            ComposeModel.Picked.State.Converting ->
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)), contentAlignment = Alignment.Center) {
                    // Fills as the video converts; most clips take a few seconds
                    CircularProgressIndicator(
                        progress = { item.converted },
                        color = Color.White,
                        trackColor = Color.White.copy(alpha = 0.3f),
                        modifier = Modifier.size(28.dp).testTag("converting"),
                    )
                }
            ComposeModel.Picked.State.Failed ->
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.55f)), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Icon(Icons.Outlined.ErrorOutline, contentDescription = null, tint = Color.White)
                        Text("Try again", style = BtType.caption, color = Color.White)
                    }
                }
            ComposeModel.Picked.State.Uploaded -> if (item.isVideo) {
                Icon(Icons.Filled.PlayArrow, contentDescription = null, tint = Color.White, modifier = Modifier.align(Alignment.Center).size(32.dp))
            }
        }
        // A 44dp target around a small circle
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .align(Alignment.TopEnd)
                .size(44.dp)
                .clickable(onClick = onRemove)
                .semantics { contentDescription = "Remove" }
                .testTag("removePicked"),
        ) {
            Box(Modifier.size(28.dp).background(Color.Black.copy(alpha = 0.6f), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Close, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
            }
        }
    }
}
