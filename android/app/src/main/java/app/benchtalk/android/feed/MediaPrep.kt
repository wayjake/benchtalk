package app.benchtalk.android.feed

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.graphics.scale
import java.io.File
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Gets a picked photo or video ready to upload, the way the web does: the
 * file itself, a 1280px JPEG (quality 82) and a 400px JPEG (quality 75). For
 * a video both copies are of its first frame, its poster. Photos go up as
 * JPEG (HEIC is converted). A video's own file is left to ComposeModel:
 * H.264 goes up as it is, anything else is converted first (VideoConvert).
 */
object MediaPrep {
    const val DISPLAY_EDGE = 1280
    const val THUMB_EDGE = 400
    const val CONVERTED_EDGE = 4096

    /** A file to send: from the picker (a Uri) or one made here (in the cache). */
    data class Part(val name: String, val type: String, val size: Long, val uri: Uri? = null, val file: File? = null)

    data class Prepared(
        val original: Part,
        /** null when the copies couldn't be made: the post still goes, without them */
        val display: Part?,
        val thumb: Part?,
        val width: Int?,
        val height: Int?,
        val isVideo: Boolean,
    )

    /** The longest edge scaled down to [edge], never up. */
    fun fit(width: Int, height: Int, edge: Int): Pair<Int, Int> {
        val longest = max(width, height)
        if (longest <= edge || longest <= 0) return width to height
        val scale = edge.toDouble() / longest
        return max(1, (width * scale).roundToInt()) to max(1, (height * scale).roundToInt())
    }

    /** Photo types the web shows as they are; anything else (HEIC, HEIF, DNG) becomes a JPEG. */
    fun keepsItsType(mime: String): Boolean = mime in setOf("image/jpeg", "image/png", "image/webp", "image/gif")

    fun prepare(context: Context, uri: Uri, folder: File): Prepared {
        val resolver = context.contentResolver
        val mime = resolver.getType(uri) ?: "application/octet-stream"
        val (name, size) = nameAndSize(context, uri)
        val stem = UUID.randomUUID().toString().take(8)
        if (mime.startsWith("video/")) {
            val frame = runCatching { firstFrame(context, uri) }.getOrNull()
            val display = frame?.let { jpeg(it, DISPLAY_EDGE, 82, File(folder, "$stem-1280.jpg")) }
            val thumb = frame?.let { jpeg(it, THUMB_EDGE, 75, File(folder, "$stem-400.jpg")) }
            frame?.recycle()
            return Prepared(
                original = Part(name ?: "video-$stem.mp4", mime, size, uri = uri),
                display = display?.first,
                thumb = thumb?.first,
                width = display?.second?.first,
                height = display?.second?.second,
                isVideo = true,
            )
        }
        // Never decoded at full size: a 48 MP photo is 190 MB as a bitmap. A
        // photo the web shows as it is goes up untouched and is decoded only
        // at the copy's size; HEIC becomes a JPEG of at most 4096px.
        val keep = keepsItsType(mime)
        val bitmap = decode(context, uri, if (keep) DISPLAY_EDGE else CONVERTED_EDGE)
        val original = if (keep) {
            Part(name ?: "photo-$stem.jpg", mime, size, uri = uri)
        } else {
            jpeg(bitmap, CONVERTED_EDGE, 90, File(folder, "$stem.jpg")).first
        }
        val display = jpeg(bitmap, DISPLAY_EDGE, 82, File(folder, "$stem-1280.jpg"))
        val thumb = jpeg(bitmap, THUMB_EDGE, 75, File(folder, "$stem-400.jpg"))
        bitmap.recycle()
        return Prepared(original, display.first, thumb.first, display.second.first, display.second.second, isVideo = false)
    }

    private fun nameAndSize(context: Context, uri: Uri): Pair<String?, Long> {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val name = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME).takeIf { it >= 0 }?.let(cursor::getString)
                val size = cursor.getColumnIndex(OpenableColumns.SIZE).takeIf { it >= 0 }?.let(cursor::getLong) ?: -1L
                return name to size
            }
        }
        return null to -1L
    }

    /** Decodes upright (EXIF rotation applied), in software so it can be scaled and compressed. */
    private fun decode(context: Context, uri: Uri, edge: Int): Bitmap =
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val (w, h) = fit(info.size.width, info.size.height, edge)
            decoder.setTargetSize(w, h)
        }

    private fun firstFrame(context: Context, uri: Uri): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, uri)
            retriever.getScaledFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, DISPLAY_EDGE, DISPLAY_EDGE)
        } finally {
            retriever.release()
        }
    }

    /** A JPEG of [bitmap] at most [edge] on its longest side, and its size. */
    private fun jpeg(bitmap: Bitmap, edge: Int, quality: Int, out: File): Pair<Part, Pair<Int, Int>> {
        val (w, h) = fit(bitmap.width, bitmap.height, edge)
        val scaled = if (w == bitmap.width && h == bitmap.height) bitmap else bitmap.scale(w, h)
        out.outputStream().use { scaled.compress(Bitmap.CompressFormat.JPEG, quality, it) }
        if (scaled !== bitmap) scaled.recycle()
        return Part(out.name, "image/jpeg", out.length(), file = out) to (w to h)
    }
}
