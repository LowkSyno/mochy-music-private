package com.mochyy.mochymusic.social

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FriendsHotTest {
    private fun song(id: String, title: String = id, artist: String = "A") = TasteSong(id, title, artist)

    @Test
    fun `shared songs come first and the most shared on top`() {
        val hot = hotWithFriends(
            mapOf(
                "ann" to listOf(song("x"), song("both"), song("all")),
                "bob" to listOf(song("both"), song("all"), song("y")),
                "cas" to listOf(song("all"), song("z")),
            ),
        )
        assertEquals(listOf("all", "both"), hot.take(2).map { it.song.id })
        // whoever plays it most is named first
        assertEquals("cas", hot[0].fans.first())
        assertEquals(setOf("ann", "bob", "cas"), hot[0].fans.toSet())
        assertEquals(listOf("x", "y", "z"), hot.drop(2).map { it.song.id }.sorted())
    }

    @Test
    fun `the same song under another id counts as one`() {
        val hot = hotWithFriends(
            mapOf(
                "ann" to listOf(song("v1", "Blue Hour (Official Video)", "Boro")),
                "bob" to listOf(song("v2", "Blue Hour", "Boro, Ada")),
            ),
        )
        assertEquals(1, hot.size)
        assertEquals(2, hot[0].fans.size)
    }

    @Test
    fun `one friend with a long list doesn't take the row`() {
        val hot = hotWithFriends(mapOf("ann" to List(50) { song("a$it") }, "bob" to List(5) { song("b$it") }), size = 10)
        assertEquals(10, hot.size)
        assertEquals(5, hot.count { it.fans == listOf("bob") })
        assertEquals("a0", hot[0].song.id)
    }

    @Test
    fun `nobody's songs is an empty row`() {
        assertTrue(hotWithFriends(emptyMap()).isEmpty())
        assertTrue(hotWithFriends(mapOf("ann" to emptyList())).isEmpty())
    }
}
