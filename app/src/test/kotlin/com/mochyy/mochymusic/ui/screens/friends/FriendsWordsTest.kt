package com.mochyy.mochymusic.ui.screens.friends

import com.mochyy.mochymusic.social.BoardEntry
import org.junit.Assert.assertEquals
import org.junit.Test

class FriendsWordsTest {
    private fun entry(name: String, minutes: Int, rank: Int, me: Boolean = false) = BoardEntry(name, name, me, minutes, rank, null)

    @Test
    fun `the race line says who's next to you`() {
        assertEquals("2 h 52 min behind Kilo", raceLine(listOf(entry("Kilo Marsh", 812, 1), entry("Me", 640, 2, me = true))))
        assertEquals("30 min ahead of Kilo", raceLine(listOf(entry("Me", 90, 1, me = true), entry("Kilo Marsh", 60, 2))))
        assertEquals("Neck and neck with Kilo", raceLine(listOf(entry("Me", 60, 1, me = true), entry("Kilo Marsh", 60, 2))))
        assertEquals("You're the first one in this week", raceLine(listOf(entry("Me", 5, 1, me = true))))
        assertEquals("Play something to join in", raceLine(listOf(entry("Kilo Marsh", 60, 1))))
    }

    @Test
    fun `places, fans and times read right`() {
        assertEquals(listOf("1st", "2nd", "3rd", "4th", "11th", "21st"), listOf(1, 2, 3, 4, 11, 21).map(::placeOf))
        assertEquals("Ann loves this", fansLine(listOf("Ann")))
        assertEquals("Ann and Bob", fansLine(listOf("Ann", "Bob")))
        assertEquals("Ann, Bob and 2 more", fansLine(listOf("Ann", "Bob", "Cas", "Dee")))
        assertEquals("just now", timeAgo(1_000, now = 2_000))
        assertEquals("3h ago", timeAgo(0, now = 3 * 3_600_000L + 5))
    }
}
