package com.mochyy.mochymusic.playback.queues

import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.models.MediaMetadata
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class YouTubeQueueRadioTest {

    private fun songMeta(id: String) = MediaMetadata(
        id = id,
        title = "Test Song",
        artists = emptyList(),
        duration = 200,
    )

    @Test
    fun `radio watch endpoint uses RDAMVM station prefix`() {
        val ep = YouTubeQueue.radioWatchEndpoint("dQw4w9WgXcQ")
        assertEquals("dQw4w9WgXcQ", ep.videoId)
        assertEquals("RDAMVMdQw4w9WgXcQ", ep.playlistId)
        assertTrue(YouTubeQueue.isSongRadioEndpoint(ep))
    }

    @Test
    fun `forSong upgrades bare song endpoints to RDAMVM radio`() {
        val song = songMeta("abc12345678")
        val bareQueue = YouTubeQueue.forSong(WatchEndpoint(videoId = song.id), song)
        val nullQueue = YouTubeQueue.forSong(null, song)

        val field = YouTubeQueue::class.java.getDeclaredField("endpoint").apply { isAccessible = true }
        val bareEndpoint = field.get(bareQueue) as WatchEndpoint
        val nullEndpoint = field.get(nullQueue) as WatchEndpoint

        assertEquals("RDAMVMabc12345678", bareEndpoint.playlistId)
        assertEquals("RDAMVMabc12345678", nullEndpoint.playlistId)
        assertEquals(song, bareQueue.preloadItem)
    }

    @Test
    fun `forSong preserves album and playlist endpoints`() {
        val song = songMeta("abc12345678")
        val albumEndpoint = WatchEndpoint(videoId = song.id, playlistId = "OLAK5uy_example")
        val queue = YouTubeQueue.forSong(albumEndpoint, song)

        val field = YouTubeQueue::class.java.getDeclaredField("endpoint").apply { isAccessible = true }
        val resolved = field.get(queue) as WatchEndpoint

        assertEquals("OLAK5uy_example", resolved.playlistId)
        assertFalse(YouTubeQueue.isSongRadioEndpoint(resolved))
    }

    @Test
    fun `a bare song counts as its radio, so what follows is checked`() {
        val song = songMeta("abc12345678")
        val queue = YouTubeQueue(WatchEndpoint(videoId = song.id), song)
        assertTrue(queue.isSongRadio)
        assertTrue(queue.isStation)
        assertEquals(song.id, queue.radioSeedId)
        assertEquals(song.id, YouTubeQueue.radio(song.id).radioSeedId)
    }

    @Test
    fun `files, other catalogs and playlists are no radio`() {
        for (id in listOf("LOCAL_123", "svc:spotify:1", "provider:x:YWJj")) {
            assertFalse(YouTubeQueue(WatchEndpoint(videoId = id), songMeta(id)).isSongRadio)
        }
        val playlist = YouTubeQueue(WatchEndpoint(videoId = "abc12345678", playlistId = "PLsomething"))
        assertFalse(playlist.isSongRadio)
        assertFalse(playlist.isStation)
        // an artist's mix isn't one song's radio, but it has an order of its own too
        val mix = YouTubeQueue(WatchEndpoint(playlistId = "RDEMsomething"))
        assertFalse(mix.isSongRadio)
        assertTrue(mix.isStation)
        assertFalse(YouTubeQueue(WatchEndpoint(playlistId = "RDCLAK5uy_x")).isStation)
    }
}
