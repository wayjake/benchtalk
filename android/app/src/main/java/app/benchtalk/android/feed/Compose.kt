package app.benchtalk.android.feed

import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.PostDetail
import app.benchtalk.android.api.PostFile
import app.benchtalk.android.api.UploadAsk
import app.benchtalk.android.api.UploadSlot
import app.benchtalk.android.api.askForUploads
import app.benchtalk.android.api.discardUploads
import app.benchtalk.android.api.publish
import app.benchtalk.android.app.AppModel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody
import okio.BufferedSink
import okio.source

/**
 * A post being written (feed.post), kept while its screen is open (and
 * across a rotation, as a pushed screen's model). Each picked file uploads
 * the moment it's picked and waits on the server as a draft; Post turns the
 * drafts into one post. Leaving without posting discards them.
 */
class ComposeModel(private val app: AppModel, private val context: Context, val teams: List<Pair<String, String>>) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val folder = File(context.cacheDir, "compose-${UUID.randomUUID()}").apply { mkdirs() }

    /** The team the post goes to; fixed once a file is picked, as drafts belong to one team. */
    var teamId by mutableStateOf(teams.firstOrNull()?.first)
    var caption by mutableStateOf("")
    val items = mutableStateListOf<Picked>()
    var posting by mutableStateOf(false)
    var error by mutableStateOf<String?>(null)

    val ready: Boolean get() = items.isNotEmpty() && items.all { it.state == Picked.State.Uploaded } && !posting && teamId != null
    val room: Int get() = MAX_FILES - items.size

    class Picked(val uri: Uri) {
        enum class State { Preparing, Converting, Uploading, Uploaded, Failed }

        val id = UUID.randomUUID().toString()
        var state by mutableStateOf(State.Preparing)
        var isVideo by mutableStateOf(false)

        /** How far an HEVC video's conversion to H.264 is, 0 to 1 (VideoConvert) */
        var converted by mutableFloatStateOf(0f)

        /** The 400px copy once it's made, to show in the strip */
        var preview by mutableStateOf<File?>(null)
        var file: PostFile? = null
        var keys: List<String> = emptyList()
        var failure: String? by mutableStateOf(null)
        internal var job: Job? = null
    }

    fun add(uris: List<Uri>) {
        uris.take(room).forEach { uri ->
            val item = Picked(uri)
            items += item
            start(item)
        }
    }

    fun retry(item: Picked) {
        item.failure = null
        item.state = Picked.State.Preparing
        start(item)
    }

    private fun start(item: Picked) {
        val team = teamId ?: return
        item.job = scope.launch {
            try {
                var prepared = withContext(Dispatchers.IO) { MediaPrep.prepare(context, item.uri, folder) }
                item.isVideo = prepared.isVideo
                item.preview = prepared.thumb?.file
                if (prepared.isVideo) prepared = playableEverywhere(item, prepared)
                prepared = withContext(Dispatchers.IO) { prepared.withKnownSizes(context, folder) }
                item.state = Picked.State.Uploading
                val parts = listOfNotNull(prepared.original, prepared.display, prepared.thumb)
                val slots = app.call { app.api.askForUploads(team, parts.map { UploadAsk(it.name, it.size, it.type) }) }.uploads
                if (slots.size != parts.size) throw IOException("The server didn't give a place for every file")
                item.keys = slots.map { it.key }
                parts.zip(slots).forEach { (part, slot) -> Uploader.send(context, slot, part) }
                item.file = PostFile(
                    key = slots[0].key,
                    displayKey = slots.getOrNull(1)?.key,
                    thumbKey = slots.getOrNull(2)?.key,
                    width = prepared.width,
                    height = prepared.height,
                )
                item.state = Picked.State.Uploaded
            } catch (e: CancellationException) {
                throw e
            } catch (failure: ApiFailure) {
                item.failure = failure.message
                item.state = Picked.State.Failed
            } catch (e: Exception) {
                item.failure = "That file didn't upload. Check your connection and try again."
                item.state = Picked.State.Failed
            }
        }
    }

    /**
     * The video as H.264 when it's HEVC or anything else many browsers can't
     * play. If the phone can't convert it, it goes up as it is, as before.
     */
    private suspend fun playableEverywhere(item: Picked, prepared: MediaPrep.Prepared): MediaPrep.Prepared {
        val track = withContext(Dispatchers.IO) { VideoConvert.videoTrack(context, item.uri) }
        if (track == null || !VideoConvert.needsConverting(track)) return prepared
        item.converted = 0f
        item.state = Picked.State.Converting
        val out = File(folder, "${UUID.randomUUID().toString().take(8)}.mp4")
        return try {
            VideoConvert.toH264(context, item.uri, track, out) { item.converted = it }
            val name = prepared.original.name.substringBeforeLast('.', "video") + ".mp4"
            prepared.copy(original = MediaPrep.Part(name, "video/mp4", out.length(), file = out))
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w("ComposeModel", "Couldn't convert a ${track.mime} video; sending it as it is", e)
            out.delete()
            prepared
        }
    }

    fun remove(item: Picked) {
        item.job?.cancel()
        items.remove(item)
        discard(item.keys)
    }

    /** The new post, or null with [error] set. A 409 means a draft expired: take it out and add it again. */
    suspend fun post(): PostDetail? {
        val team = teamId ?: return null
        if (!ready) return null
        posting = true
        error = null
        return try {
            val detail = app.call { app.api.publish(team, caption, items.mapNotNull { it.file }) }
            items.clear()
            close(discardDrafts = false)
            detail
        } catch (failure: ApiFailure) {
            error = failure.message
            null
        } finally {
            posting = false
        }
    }

    /** Leaving: stops uploads, gives up the drafts and deletes the copies. */
    fun close(discardDrafts: Boolean = true) {
        if (discardDrafts) discard(items.flatMap { it.keys })
        scope.cancel()
        folder.deleteRecursively()
    }

    private fun discard(keys: List<String>) {
        if (keys.isEmpty()) return
        // Outlives this screen: the server sweeps drafts after a day anyway
        app.background.launch { runCatching { app.call { app.api.discardUploads(keys) } } }
    }

    companion object {
        const val MAX_FILES = 10
    }
}

/** A size the upload can be signed for: a file of unknown size is copied to the cache first. */
private fun MediaPrep.Prepared.withKnownSizes(context: Context, folder: File): MediaPrep.Prepared {
    if (original.size >= 0) return this
    val copy = File(folder, "${UUID.randomUUID()}-${original.name}")
    context.contentResolver.openInputStream(original.uri!!)?.use { input -> copy.outputStream().use { input.copyTo(it) } }
        ?: throw IOException("Can't read the file")
    return copy(original = original.copy(size = copy.length(), uri = null, file = copy))
}

/**
 * Sends a file straight to the file host (UploadThing), never through
 * BenchTalk and never with the BenchTalk token. Streams it, so a 1 GB video
 * isn't read into memory.
 */
object Uploader {
    private val http = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(10, TimeUnit.MINUTES)
        .readTimeout(2, TimeUnit.MINUTES)
        .build()

    suspend fun send(context: Context, slot: UploadSlot, part: MediaPrep.Part) = withContext(Dispatchers.IO) {
        val type = part.type.toMediaType()
        val body = object : RequestBody() {
            override fun contentType() = type
            override fun contentLength() = part.size
            override fun writeTo(sink: BufferedSink) {
                val stream = part.file?.inputStream() ?: context.contentResolver.openInputStream(part.uri!!) ?: throw IOException("Can't read the file")
                stream.source().use { sink.writeAll(it) }
            }
        }
        val form = MultipartBody.Builder().setType(MultipartBody.FORM).addFormDataPart(slot.field, part.name, body).build()
        val request = Request.Builder()
            .url(slot.url)
            .method(slot.method, form)
            .apply { slot.headers.forEach { (name, value) -> header(name, value) } }
            .build()
        http.newCall(request).execute().use { response ->
            // The file host's own error isn't ours to show: the caller says it didn't upload
            if (!response.isSuccessful) throw IOException("Upload answered ${response.code}")
        }
    }
}
