package app.benchtalk.android

import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import app.benchtalk.android.feed.VideoConvert
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Converts real HEVC clips on the device (made with ffmpeg, in
 * androidTest/assets) and checks what comes out plays everywhere: H.264, the
 * same picture the right way up, 1080p at most.
 */
@RunWith(AndroidJUnit4::class)
class VideoConvertTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val assets = InstrumentationRegistry.getInstrumentation().context.assets

    private fun clip(name: String): Uri {
        val file = File(context.cacheDir, name)
        assets.open(name).use { input -> file.outputStream().use { input.copyTo(it) } }
        return Uri.fromFile(file)
    }

    /** Width and height as the video is shown, rotation applied. */
    private fun shownSize(file: File): Pair<Int, Int> {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(file.absolutePath)
            val w = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)!!.toInt()
            val h = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)!!.toInt()
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            return if (rotation % 180 == 0) w to h else h to w
        } finally {
            retriever.release()
        }
    }

    private fun convert(name: String): File {
        val uri = clip(name)
        val track = VideoConvert.videoTrack(context, uri)
        assertNotNull(track)
        assertTrue(VideoConvert.needsConverting(track))
        val out = File(context.cacheDir, "converted-$name")
        var last = 0f
        runBlocking { VideoConvert.toH264(context, uri, track!!, out) { last = it } }
        assertTrue("progress stays between 0 and 1", last in 0f..1f)
        assertEquals("video/avc", VideoConvert.videoTrack(context, Uri.fromFile(out))?.mime)
        return out
    }

    @Test
    fun h264IsLeftAlone() {
        val track = VideoConvert.videoTrack(context, clip("h264-360p.mp4"))
        assertEquals("video/avc", track?.mime)
        assertFalse(VideoConvert.needsConverting(track))
    }

    @Test
    fun hevcBecomesH264AtTheSameSize() {
        val out = convert("hevc-720p.mp4")
        assertEquals(1280 to 720, shownSize(out))
    }

    @Test
    fun a4kPortraitVideoComesDownTo1080pTheRightWayUp() {
        val out = convert("hevc-2160p-portrait.mp4")
        assertEquals(1080 to 1920, shownSize(out))
    }
}
