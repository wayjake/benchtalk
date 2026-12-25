package app.benchtalk.android

import app.benchtalk.android.feed.VideoConvert
import app.benchtalk.android.feed.VideoConvert.Track
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VideoConvertTest {
    @Test
    fun onlyVideosThatArentH264AreConverted() {
        assertFalse(VideoConvert.needsConverting(Track("video/avc", 1920, 1080)))
        assertTrue(VideoConvert.needsConverting(Track("video/hevc", 1920, 1080)))
        assertTrue(VideoConvert.needsConverting(Track("video/dolby-vision", 3840, 2160)))
        assertTrue(VideoConvert.needsConverting(Track("video/x-vnd.on2.vp9", 1280, 720)))
        // A video whose tracks couldn't be read goes up as it is
        assertFalse(VideoConvert.needsConverting(null))
    }

    @Test
    fun onlyBiggerThan1080pIsScaledDown() {
        assertEquals(1080, VideoConvert.shortSideFor(Track("video/hevc", 3840, 2160)))
        // Portrait, as phones store it, still has a short side of 2160
        assertEquals(1080, VideoConvert.shortSideFor(Track("video/hevc", 2160, 3840)))
        assertNull(VideoConvert.shortSideFor(Track("video/hevc", 1920, 1080)))
        assertNull(VideoConvert.shortSideFor(Track("video/hevc", 1280, 720)))
        assertNull(VideoConvert.shortSideFor(Track("video/hevc", null, null)))
    }
}
