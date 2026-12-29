package com.mochyy.mochymusic.playback.queues

import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.queues.TasteRules.Family
import com.mochyy.mochymusic.playback.queues.TasteRules.Fit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class NextSongTest {

    private val dancehall = setOf(Family.Caribbean)

    @Test
    fun `a song nobody can place waits behind the ones that belong`() {
        assertEquals(Fit.Right, TasteRules.fit(dancehall, Family.HipHop, known = false))
        assertEquals(Fit.Unsure, TasteRules.fit(dancehall, null, known = false))
        assertEquals(Fit.Right, TasteRules.fit(dancehall, null, known = true))
        assertEquals(Fit.Off, TasteRules.fit(dancehall, Family.Country, known = false))
    }

    @Test
    fun `doubtful songs only fill up, far off ones only when there is nothing else`() {
        val fits = mapOf("a" to Fit.Right, "b" to Fit.Unsure, "c" to Fit.Right, "d" to Fit.Off, "e" to Fit.Unsure)
        assertEquals(listOf("a", "c"), TasteRules.pick(fits.keys.toList(), 2) { fits.getValue(it) })
        assertEquals(listOf("a", "c", "b"), TasteRules.pick(fits.keys.toList(), 3) { fits.getValue(it) })
        assertEquals(listOf("a", "c", "b", "e"), TasteRules.pick(fits.keys.toList(), 9) { fits.getValue(it) })
        assertEquals(listOf("d"), TasteRules.pick(listOf("d"), 9) { fits.getValue(it) })
    }

    @Test
    fun `every upload of a song counts as the same song`() {
        val song = TasteRules.songKey("Big Tune", listOf("Artist One"))
        assertEquals(song, TasteRules.songKey("Big Tune (Official Video)", listOf("ArtistOneVEVO")))
        assertEquals(song, TasteRules.songKey("BIG TUNE [Lyrics]", listOf("Artist One - Topic")))
        assertFalse(song == TasteRules.songKey("Big Tune", listOf("Somebody Else")))
        assertTrue(TasteRules.songKey("(???)", listOf("A")).length > 2)
    }

    @Test
    fun `sped up and karaoke copies stay out unless that is what was started`() {
        assertTrue(TasteRules.oddCopy("Big Tune (Sped Up)", listOf("Big Tune")))
        assertFalse(TasteRules.oddCopy("Other Tune (Sped Up)", listOf("Big Tune (Sped Up)")))
        assertFalse(TasteRules.oddCopy("Slow Down", listOf("Big Tune")))
    }

    @Test
    fun `skips and rejections last as long as the list, what was heard by the clock`() {
        fun song(id: String, by: String) = MediaMetadata(id = id, title = id, artists = listOf(MediaMetadata.Artist(null, by)), duration = 180)
        VibeMemory.newList()
        VibeMemory.left(song("skipped", "One"), 5_000, now = 1_000)
        VibeMemory.left(song("played", "Two"), 170_000, now = 1_000)
        VibeMemory.left(song("failed", "Three"), 0, now = 1_000)
        VibeMemory.reject(song("church", "Choir"), Family.Faith, dancehall)
        VibeMemory.reject(song("near", "Four"), Family.Caribbean, dancehall)
        val now = VibeMemory.snapshot(now = 2_000)
        assertTrue("skipped|one" in now.skippedSongs && "played|two" !in now.skippedSongs)
        assertTrue("played|two" in now.heard && "failed|three" !in now.heard)
        assertEquals(setOf(Family.Faith), now.rejectedFamilies)
        assertEquals(setOf("choir", "four"), now.rejectedArtists)
        assertTrue(VibeMemory.snapshot(now = 1_000 + TasteRules.HeardLately).heard.isEmpty())
        VibeMemory.newList()
        assertTrue(VibeMemory.snapshot(now = 2_000).rejectedArtists.isEmpty())
    }

    @Test
    fun `shuffle keeps one artist apart and saves what was just heard for last`() {
        repeat(50) { seed ->
            val songs = (List(6) { "a$it" } + List(4) { "b$it" } + List(3) { "c$it" }).shuffled(Random(seed))
            val order = AutoplayPicks.spread(songs, "b", { it.take(1) }) { it == "a0" || it == "b1" }
            assertEquals(songs.toSet(), order.toSet())
            assertEquals(songs.size, order.size)
            assertEquals(setOf("a0", "b1"), order.takeLast(2).toSet())
            val fresh = order.dropLast(2).map { it.take(1) }
            assertTrue("$order", fresh.zipWithNext().none { (one, two) -> one == two })
        }
    }
}
