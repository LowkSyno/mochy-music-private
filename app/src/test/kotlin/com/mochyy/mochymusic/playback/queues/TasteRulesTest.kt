package com.mochyy.mochymusic.playback.queues

import com.mochyy.mochymusic.playback.queues.TasteRules.Family
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TasteRulesTest {

    private data class Track(val id: String, val artist: String, val genre: String? = null)

    private fun lined(start: String?, vararg stations: List<Track>, close: Set<String> = emptySet()): List<String> {
        val worlds = setOfNotNull(TasteRules.family(start))
        return AutoplayPicks.blend(
            stations.toList(), emptySet(), 25, { it.id }, { listOf(it.artist) }, close,
        ) { track ->
            val theirs = TasteRules.marked(track.id, listOf(track.artist), null) ?: TasteRules.family(track.genre)
            if (TasteRules.clash(worlds, theirs)) null else TasteRules.pull(worlds, theirs)
        }.map { it.id }
    }

    @Test
    fun `church music never follows dancehall`() {
        val station = listOf(
            Track("church", "Choir", "Gospel"), Track("sunday", "Island Gospel Voices"),
            Track("next", "Artist", "Dancehall"), Track("soca", "Band", "Soca"),
        )
        assertEquals(listOf("next", "soca"), lined("Dancehall", station))
        assertEquals("nothing known about the first song", listOf("next", "soca"), lined(null, station))
    }

    @Test
    fun `gospel still follows gospel`() {
        val station = listOf(Track("hymn", "Choir", "Christian & Gospel"), Track("rap", "Rapper", "Hip-Hop/Rap"))
        assertEquals(listOf("hymn"), lined("Gospel", station))
    }

    @Test
    fun `artists close to the first one lead, far off music goes last`() {
        val station = listOf(Track("country", "A", "Country"), Track("unknown", "B"), Track("friend", "C"))
        assertEquals(listOf("friend", "unknown", "country"), lined("Dancehall", station, close = setOf("c")))
    }

    @Test
    fun `genre names land in the right family`() {
        assertEquals(Family.Faith, TasteRules.family("Christian Rap"))
        assertEquals(Family.Latin, TasteRules.family("Reggaeton y Hip-Hop"))
        assertEquals(Family.Caribbean, TasteRules.family("Modern Dancehall"))
        assertEquals(Family.Electronic, TasteRules.family("Dance"))
        assertEquals(Family.Asian, TasteRules.family("K-Pop"))
        assertEquals(Family.HipHop, TasteRules.family("Hip-Hop/Rap"))
        assertNull(TasteRules.family("Worldwide"))
        assertNull(TasteRules.family(" "))
    }

    @Test
    fun `a station that is mostly gospel says what the first song is`() {
        val station = List(6) { Family.Faith } + listOf(Family.Pop, null)
        assertEquals(Family.Faith, TasteRules.worldOf(station))
        assertNull(TasteRules.worldOf(List(6) { Family.Pop } + Family.Faith))
        assertFalse(TasteRules.clash(setOf(Family.Faith), Family.Faith))
        assertTrue(TasteRules.clash(setOf(Family.Faith), Family.Pop))
    }

    @Test
    fun `what surely fits goes first and the rest keeps its order`() {
        assertEquals(listOf(2, 4, 1, 3), TasteRules.sureFirst(listOf(1, 2, 3, 4)) { it % 2 == 0 })
    }
}
