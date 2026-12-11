// BlendTest.kt

package com.mochyy.mochymusic.social

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BlendTest {
    private fun songs(prefix: String, count: Int, artist: String = "Artist $prefix") =
        (0 until count).map { TasteSong("$prefix$it", "Song $prefix$it", artist, null) }

    private val shared = songs("s", 12, "Both Love")
    private val alex = BlendMember("alex", "Alex", shared + songs("a", 40))
    private val sam = BlendMember("sam", "Sam", songs("b", 40) + shared)
    private val kai = BlendMember("kai", "Kai", songs("c", 50))

    @Test
    fun mixHasNoRepeatsAndStaysInSize() {
        repeat(30) { day ->
            val mix = mixBlend(listOf(alex, sam, kai), day = day.toLong())
            assertEquals(40, mix.size)
            assertEquals(mix.size, mix.map { it.song.id }.toSet().size)
        }
    }

    @Test
    fun sameDaySameMixWhoeverOpensIt() {
        val one = mixBlend(listOf(alex, sam), day = 20_000).map { it.song.id }
        val two = mixBlend(listOf(sam, alex), day = 20_000).map { it.song.id }
        assertEquals(one, two)
    }

    @Test
    fun newDayNewMix() {
        val today = mixBlend(listOf(alex, sam), day = 20_000).map { it.song.id }
        val tomorrow = mixBlend(listOf(alex, sam), day = 20_001).map { it.song.id }
        assertNotEquals(today, tomorrow)
    }

    @Test
    fun sharedSongsAreMarkedAndEveryoneGetsASay() {
        val mix = mixBlend(listOf(alex, sam, kai), day = 7)
        val both = mix.filter { it.from.size >= 2 }
        assertTrue(both.isNotEmpty() && both.size <= 16)
        assertTrue(both.all { it.from == listOf("alex", "sam") })
        listOf("alex", "sam", "kai").forEach { id -> assertTrue(mix.count { it.from == listOf(id) } >= 6) }
    }

    @Test
    fun tinyTastesStillWork() {
        val mix = mixBlend(listOf(BlendMember("x", "X", songs("x", 3)), BlendMember("y", "Y", emptyList())))
        assertEquals(3, mix.size)
        assertTrue(mixBlend(emptyList()).isEmpty())
    }

    @Test
    fun matchAndSharedArtists() {
        assertTrue(tasteMatch(alex.songs, sam.songs) > tasteMatch(alex.songs, kai.songs))
        assertEquals(0, tasteMatch(emptyList(), sam.songs))
        assertEquals(listOf("Both Love"), sharedArtists(listOf(alex, sam, kai)))
        assertEquals("a,b,c", blendKey(listOf("c", "a", "b", "a")))
    }
}
