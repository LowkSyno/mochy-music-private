package com.mochyy.mochymusic.ui.screens.settings

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsSearchTest {
    private fun find(query: String) = rankSettings(SettingsIndex, query) {
        SearchableSetting(listOf(it.title), it.keywords, "", it.page)
    }.map { it.title }

    @Test
    fun `finds a setting from words in any order`() {
        assertEquals("Skip Silence", find("silence skip").first())
        assertEquals("Floating lyrics overlay bubble", find("bubble lyrics").first())
        assertTrue("Lyrics font" in find("how do I change the font of my lyrics").take(2))
    }

    @Test
    fun `finds a setting by the problem`() {
        assertTrue("Proxy" in find("songs won't load").take(3))
        assertTrue("Smooth mode" in find("app is laggy").take(3))
        assertTrue("Import & sync" in find("move my playlists").take(3))
        assertTrue("Override lyrics sorting" in find("wrong lyrics").take(3))
        assertTrue("Let Mochy run in the background" in find("music stops by itself").take(5))
    }

    @Test
    fun `the exact name wins`() {
        assertEquals("Proxy", find("proxy").first())
        assertEquals("Storage", find("storage").first())
        assertEquals("Equalizer", find("equalizer").first())
    }

    @Test
    fun `nonsense finds nothing and blank finds nothing`() {
        assertTrue(find("qwxzv").isEmpty())
        assertTrue(find("  ").isEmpty())
    }

    @Test
    fun `half known searches still offer the closest`() {
        assertTrue(find("proxy zzzz").contains("Proxy"))
    }

    @Test
    fun `a page's own search takes several words`() {
        assertTrue(settingMatches("covers wifi", "Canvas on Wi-Fi only", "Moving covers only on wifi"))
        assertTrue(settingMatches("", "anything"))
        assertTrue(!settingMatches("bluetooth", "Skip silence", "Cuts out quiet gaps"))
    }

    @Test
    fun `every result knows its page and no two share a key`() {
        SettingsIndex.forEach { assertTrue(it.title, settingsPageOf(it).title != 0) }
        val keys = SettingsIndex.map { "res_${it.route}_${it.highlightKey}_${it.title}" }
        assertEquals(keys.size, keys.toSet().size)
    }

    @Test
    fun `every page and group explains itself`() {
        SettingsPageGroups.flatMap { it.pages }.forEach { assertTrue(it.name, it.note != null) }
    }
}
