package com.mochyy.mochymusic.playback.queues

import com.mochyy.mochymusic.playback.queues.AutoplayPicks.Started
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class AutoplayPicksTest {

    private data class Track(val id: String, val artist: String)

    private fun blend(vararg stations: List<Track>, artists: Set<String> = emptySet(), limit: Int = 25) =
        AutoplayPicks.blend(stations.toList(), artists, limit, { it.id }, { listOf(it.artist) }).map { it.id }

    private fun started(id: String, artist: String) = Started(id, listOf(artist))

    @Test
    fun `a radio of one song only ever asks about that song`() {
        val one = listOf(started("a", "Drake"))
        assertEquals(listOf("a"), AutoplayPicks.seeds(one, emptySet()))
        assertTrue(AutoplayPicks.seeds(one, setOf("a")).isEmpty())
    }

    @Test
    fun `the odd last song doesn't decide on its own`() {
        val list = (1..6).map { started("rap$it", "Rapper ${it % 3}") } + started("odd", "Choir")
        repeat(20) { round ->
            val seeds = AutoplayPicks.seeds(list, emptySet(), random = Random(round))
            assertEquals(3, seeds.size)
            assertFalse("odd" in seeds)
        }
    }

    @Test
    fun `seeds come from different artists, and move on to songs not asked about yet`() {
        val list = listOf(started("a1", "A"), started("a2", "A"), started("a3", "A"), started("b1", "B"), started("c1", "C"))
        val first = AutoplayPicks.seeds(list, emptySet(), random = Random(1))
        assertEquals(setOf("a", "b", "c"), first.map { it.take(1) }.toSet())
        val second = AutoplayPicks.seeds(list, first.toSet(), random = Random(1))
        assertEquals(2, second.size)
        assertTrue(second.none { it in first })
    }

    @Test
    fun `songs the stations agree on play first`() {
        val picks = blend(
            listOf(Track("x", "X"), Track("both", "Y")),
            listOf(Track("z", "Z"), Track("both", "Y")),
        )
        assertEquals("both", picks.first())
        assertEquals(setOf("both", "x", "z"), picks.toSet())
        assertEquals(3, picks.size)
    }

    @Test
    fun `artists that were started come before strangers`() {
        val picks = blend(listOf(Track("stranger", "Someone"), Track("known", "drake ")), artists = setOf("Drake"))
        assertEquals(listOf("known", "stranger"), picks)
    }

    @Test
    fun `one artist doesn't play back to back when there's a choice`() {
        val picks = blend(
            listOf(Track("d1", "D"), Track("d2", "D"), Track("e", "E"), Track("f", "F")),
            artists = setOf("D"),
        )
        assertEquals(listOf("d1", "e", "f", "d2"), picks)
        assertEquals(listOf("d1", "d2"), blend(listOf(Track("d1", "D"), Track("d2", "D"))))
    }

    @Test
    fun `stops at the limit and copes with nothing`() {
        assertEquals(5, blend((1..40).map { Track("$it", "$it") }, limit = 5).size)
        assertTrue(blend(emptyList(), emptyList()).isEmpty())
    }
}
