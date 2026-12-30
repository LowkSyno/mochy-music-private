package com.mochyy.mochymusic.ui.screens.search

import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.CatalogArtistRef
import com.mochyy.mochymusic.module.catalog.SongItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SearchRankingTest {
    private fun song(title: String, vararg by: String) =
        SongItem("$title/${by.first()}", title, by.map { CatalogArtistRef(it, "UC$it") }, thumbnail = "")

    private fun top(query: String, songs: List<SongItem>, known: Set<String> = emptySet()) = rankedSongs(songs, query, known).first().id

    private val skillet = listOf(
        song("Psycho In My Head", "Skillet"), song("Feel Invincible (blastforever Remix)", "Skillet"),
        song("Monster", "Skillet"), song("Psycho In My Head (Live)", "Skillet"),
    )

    private val monsters = listOf(
        song("FEEL LIKE A MONSTER (HARDTEKK)", "floorage", "qwzbtw0"), song("Monster (Hardtekk - Super Slowed)", "svrreal"),
        song("Monster", "Julien Bam"), song("Monster", "Unheilig"), song("Monster", "Skillet"),
    )

    @Test
    fun songAndArtistFindTheSong() {
        for (typed in listOf("Monster  skillet ", "monster skillet", "skillet monster", "Monster skil", "monstr skillet")) {
            assertEquals(typed, "Monster/Skillet", top(typed, skillet))
        }
    }

    @Test
    fun namingTheArtistBeatsATitleWithBothWords() {
        assertEquals("Monster/Skillet", top("monster skillet", listOf(song("Monster Skillet", "Nobody")) + skillet))
        assertEquals("Monster/Skillet", top("monster skillet", listOf(song("Monster (Skillet Cover)", "Nobody")) + skillet))
    }

    @Test
    fun originalsComeBeforeRemixesAndArtistsYouPlayComeFirst() {
        val ranked = rankedSongs(monsters, "Monster ")
        assertEquals(listOf("Monster/Julien Bam", "Monster/Unheilig", "Monster/Skillet"), ranked.take(3).map { it.id })
        assertEquals("Monster/Skillet", top("Monster ", monsters, setOf("skillet")))
    }

    @Test
    fun anArtistsNameAloneShowsTheirSongs() {
        // theirs, in the order the search gave them
        assertEquals("Psycho In My Head/Skillet", top("skillet", listOf(song("Skillet", "Nobody")) + skillet))
    }

    @Test
    fun aTakeThatWasAskedForStaysOnTop() {
        assertEquals("Monster (Hardtekk - Super Slowed)/svrreal", top("monster hardtekk slowed", monsters))
        assertEquals("Psycho In My Head (Live)/Skillet", top("psycho in my head live", skillet))
    }

    @Test
    fun aiCopiesGoUnderTheRealSong() {
        val songs = listOf(song("Monster (AI Cover)", "Skillet"), song("Monster", "Skillet"))
        assertEquals("Monster/Skillet", top("monster", songs))
        assertEquals("Monster (AI Cover)/Skillet", top("monster ai cover", songs))
    }

    @Test
    fun featuredNamesDontHideTheTitleAndLyricSearchesKeepTheirOrder() {
        assertEquals("Hello (feat. B)/A", top("hello", listOf(song("Hello World", "C"), song("Hello (feat. B)", "A"))))
        assertEquals("Umbrella/Rihanna", top("under my xyz", listOf(song("Umbrella", "Rihanna"), song("Stay", "Rihanna"))))
    }

    @Test
    fun artistRowFollowsWhatWasTyped() {
        val skilletArtist = ArtistItem("UCSkillet", "Skillet", "pic")
        val other = ArtistItem("UCother", "Monsta X", "pic")
        assertEquals(skilletArtist, artistFor("Monster  skillet ", listOf(other, skilletArtist), song("Monster", "Skillet")))
        assertEquals("Skillet", artistFor("monster", listOf(other), song("Monster", "Skillet"))?.title)
        assertNull(artistFor("monster", emptyList(), null))
    }
}
