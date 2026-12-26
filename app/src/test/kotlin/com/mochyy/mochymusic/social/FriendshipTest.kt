package com.mochyy.mochymusic.social

import com.mochyy.mochymusic.utils.ChristmasBanner
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FriendshipTest {
    private fun song(id: String, title: String, artist: String, art: String? = "art-$id") = TasteSong(id, title, artist, art)

    @Test fun `the same song counts under another id, once, most played first`() {
        val mine = listOf(song("1", "Haze", "Oona"), song("2", "Blue Hour", "Boro"), song("3", "Only Mine", "Hale"))
        val theirs = listOf(song("9", "blue hour ", "Boro, Guest"), song("1", "Haze", "Oona"), song("8", "Haze", "Oona"), song("7", "Only Mine", "Someone Else"))
        assertEquals(listOf("9", "1"), sharedSongs(mine, theirs).map { it.id })
        assertTrue(sharedSongs(emptyList(), theirs).isEmpty())
    }

    @Test fun `songs without an artist only match by id`() {
        assertTrue(sharedSongs(listOf(song("1", "Intro", "")), listOf(song("2", "Intro", ""))).isEmpty())
        assertEquals(1, sharedSongs(listOf(song("1", "Intro", "")), listOf(song("1", "Intro", ""))).size)
    }

    @Test fun `shared artists bring a cover and both people's songs`() {
        val mine = listOf(song("1", "Haze", "Oona"), song("2", "Mist", "Oona & Boro"))
        val theirs = listOf(song("3", "Fog", "Oona", art = null), song("1", "Haze", "Oona"))
        val found = sharedArtistsWithSongs(mine, theirs)
        assertEquals(listOf("Oona"), found.map { it.name })
        assertEquals(listOf("3", "1", "2"), found[0].songs.map { it.id })
        assertEquals("art-1", found[0].art)
    }

    @Test fun `milestones only light up when they really happened`() {
        assertEquals(0, friendSteps("Nova", 0, 0, 0, 0, null).count { it.done })
        assertEquals("Just getting started", friendLevel(friendSteps("Nova", 0, 0, 0, 0, null)))
        val some = friendSteps("Nova", 3, 0, 1, 31, 49)
        assertEquals(listOf("Same artist", "First gift", "One month"), some.filter { it.done }.map { it.title })
        assertEquals("Getting close", friendLevel(some))
        assertEquals("Inseparable", friendLevel(friendSteps("Nova", 1, 1, 1, 100, 50)))
    }

    @Test fun `times read like people say them`() {
        assertEquals(listOf("Today", "1 day", "59 days", "2 months", "2 years"), listOf(0L, 1L, 59L, 60L, 730L).map { friendsFor(it) })
        assertEquals(listOf("5m", "1h", "13h 32m"), listOf(5, 60, 812).map { shortTime(it) })
    }

    @Test fun `a banner travels as a name and nothing else gets through`() {
        assertEquals("own:1734.gif", Banners.wireFor("/data/files/profile_banner_1734.gif"))
        assertEquals("xmas:SnowyNight", Banners.wireFor("/data/files/profile_banner_xmas_SnowyNight_1734.webp"))
        assertNull(Banners.wireFor(""))
        listOf("own:../../x.gif", "own:1.exe", "own:.gif", "xmas:Nope", "https://x/y.gif", "own:1.gif\n").forEach { assertNull(it, Banners.clean(it)) }
        assertEquals(ChristmasBanner.CandyCane, Banners.builtIn("xmas:CandyCane"))
    }

    @Test fun `the banner goes out with the showcase and never wipes it`() {
        val wire = Showcase(nameStyle = "AURORA", bio = "hi").encode()
        val sent = Showcase.decode(Showcase.toSend(wire, "own:5.png"))!!
        assertEquals(listOf("AURORA", "hi", "own:5.png"), listOf(sent.nameStyle, sent.bio, sent.banner))
        assertEquals(wire, Showcase.toSend(wire, null))
        assertEquals(wire, Showcase.toSend(wire, ""))
        assertEquals("xmas:CandyCane", Showcase.decode(Showcase.toSend("", "xmas:CandyCane"))!!.banner)
        assertEquals("{}", Showcase.toSend("", ""))
    }
}
