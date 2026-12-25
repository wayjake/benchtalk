package app.benchtalk.android.feed

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.Clock
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSourceBitmapLoader
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.transformer.DefaultAssetLoaderFactory
import androidx.media3.transformer.DefaultDecoderFactory
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import java.io.File
import kotlin.math.min
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Makes a picked video one that every browser and phone can play: H.264 in
 * an MP4. Videos that already are H.264 (most Android phones record it) go up
 * untouched. HEVC, which many phones record in their high-efficiency setting
 * and many browsers and older phones can't play, is converted on the phone
 * first, with its hardware encoder (decided 2026-12-21; iOS gets the same from
 * its picker's compatible encoding). HDR is tone-mapped to SDR, as H.264 HDR
 * plays almost nowhere, and anything bigger than 1080p comes down to 1080p.
 * If the phone's hardware decoder fails on the file, it tries once more with
 * Android's own software decoder (slower, but it reads anything valid).
 */
// Transformer is all marked unstable; its API has been the same since 1.5
@OptIn(UnstableApi::class)
object VideoConvert {
    const val H264 = "video/avc"
    const val SHORT_SIDE = 1080
    private const val TAG = "VideoConvert"

    data class Track(val mime: String, val width: Int?, val height: Int?)

    /** Only a known video track that isn't H.264 is converted: an unreadable one goes up as it is. */
    fun needsConverting(track: Track?): Boolean = track != null && track.mime != H264

    /** The short side to scale down to, or null to keep the size. Rotation doesn't change the short side. */
    fun shortSideFor(track: Track): Int? {
        val w = track.width ?: return null
        val h = track.height ?: return null
        return if (min(w, h) > SHORT_SIDE) SHORT_SIDE else null
    }

    fun videoTrack(context: Context, uri: Uri): Track? {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(context, uri, null)
            (0 until extractor.trackCount).firstNotNullOfOrNull { i ->
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME)
                if (mime == null || !mime.startsWith("video/")) {
                    null
                } else {
                    Track(mime, format.intOrNull(MediaFormat.KEY_WIDTH), format.intOrNull(MediaFormat.KEY_HEIGHT))
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Couldn't read the video's tracks", e)
            null
        } finally {
            extractor.release()
        }
    }

    private val DECODER_ERRORS = setOf(
        ExportException.ERROR_CODE_DECODER_INIT_FAILED,
        ExportException.ERROR_CODE_DECODING_FAILED,
        ExportException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED,
    )

    /**
     * Writes [uri] to [out] as H.264 and AAC in an MP4, reporting progress
     * from 0 to 1. Throws if the phone can't; cancelling stops the export.
     */
    suspend fun toH264(context: Context, uri: Uri, track: Track, out: File, progress: (Float) -> Unit) {
        try {
            export(context, uri, track, out, softwareDecoders = false, progress)
        } catch (e: ExportException) {
            if (e.errorCode !in DECODER_ERRORS) throw e
            Log.w(TAG, "The hardware decoder failed on a ${track.mime} video; trying the software one", e)
            progress(0f)
            export(context, uri, track, out, softwareDecoders = true, progress)
        }
    }

    private suspend fun export(
        context: Context,
        uri: Uri,
        track: Track,
        out: File,
        softwareDecoders: Boolean,
        progress: (Float) -> Unit,
    ) = withContext(Dispatchers.Main) {
        // Transformer is driven from the thread it was made on, here the main one
        val done = CompletableDeferred<Unit>()
        val transformer = Transformer.Builder(context)
            .apply { if (softwareDecoders) setAssetLoaderFactory(softwareDecoding(context)) }
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    done.complete(Unit)
                }

                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    done.completeExceptionally(exportException)
                }
            })
            .build()
        val effects = shortSideFor(track)?.let { Effects(emptyList(), listOf(Presentation.createForShortSide(it))) } ?: Effects.EMPTY
        val item = EditedMediaItem.Builder(MediaItem.fromUri(uri)).setEffects(effects).build()
        val composition = Composition.Builder(EditedMediaItemSequence.Builder(item).build())
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
            .build()
        out.delete()
        transformer.start(composition, out.absolutePath)
        try {
            val holder = ProgressHolder()
            while (withTimeoutOrNull(250) { done.await() } == null) {
                if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) progress(holder.progress / 100f)
            }
        } catch (e: CancellationException) {
            transformer.cancel()
            out.delete()
            throw e
        }
    }

    private fun softwareDecoding(context: Context): DefaultAssetLoaderFactory {
        val selector = MediaCodecSelector { mime, secure, tunneling ->
            MediaCodecSelector.DEFAULT.getDecoderInfos(mime, secure, tunneling).filter { it.softwareOnly }
        }
        val decoders = DefaultDecoderFactory.Builder(context).setMediaCodecSelector(selector).build()
        return DefaultAssetLoaderFactory(context, decoders, Clock.DEFAULT, DefaultMediaSourceFactory(context), DataSourceBitmapLoader(context))
    }

    private fun MediaFormat.intOrNull(key: String): Int? = if (containsKey(key)) getInteger(key) else null
}
