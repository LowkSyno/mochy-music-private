package com.mochyy.mochymusic.discord

import com.mochyy.mochymusic.car.CarLyricLines
import com.mochyy.mochymusic.lyrics.LyricsEntry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveLyricsTest {
    private fun track(positionMs: Long, lyrics: Boolean = true) = NowPlaying(
        mediaId = "a", title = "Song", artist = "Artist", album = null, artworkUrl = null, artistArtworkUrl = null,
        durationMs = 60_000, positionMs = positionMs, readAtMs = 1_000_000, speed = 1f, isPlaying = true, quality = null, isYouTube = false,
        lyrics = if (!lyrics) null else CarLyricLines(
            "a", listOf(LyricsEntry(10_000, "first {name}"), LyricsEntry(14_000, "second"), LyricsEntry(18_000, "third")), 0, synced = true,
        ),
    )

    @Test
    fun wordsFollowTheSong() {
        val t = track(11_000)
        assertEquals("first {name}", t.lyricAt(1_000_000))
        assertEquals("second", t.lyricAt(1_004_000))
        assertEquals(null, track(1_000).lyricAt(1_000_000))
    }

    @Test
    fun wakesForTheNextLine() {
        assertEquals(3_000L, track(11_000).nextLyricInMs(1_000_000, 10_000))
        assertEquals(2_000L, track(11_000).nextLyricInMs(1_000_000, 2_000))
        assertEquals(10_000L, track(11_000, lyrics = false).nextLyricInMs(1_000_000, 10_000))
    }

    // plays a song with a line every [everyMs] through the pacing and returns when each update went out
    private fun simulate(everyMs: Long, totalMs: Long = 120_000): List<Long> {
        val sent = mutableListOf<Long>()
        var now = 0L
        while (now < totalMs) {
            val window = sent.filter { now - it <= 20_000 }
            val gap = LiveLyrics.gapMs(window.size) - (sent.lastOrNull()?.let { now - it } ?: Long.MAX_VALUE)
            val burst = if (window.size >= 5) window.first() + 20_000 - now else 0L
            now += maxOf(gap, burst, 0L)
            now += LiveLyrics.holdMs(everyMs - now % everyMs)
            sent += now
            now += everyMs - now % everyMs
        }
        return sent
    }

    @Test
    fun neverCrossesDiscordsLimitAndNeverFreezesForLong() {
        for (every in listOf(900L, 1_500L, 2_500L, 4_000L, 6_000L)) {
            val sent = simulate(every)
            assertTrue("$every", sent.windowed(6).all { it.last() - it.first() >= 20_000 })
            assertTrue("$every", sent.zipWithNext().all { (a, b) -> b - a <= 12_000 })
        }
    }

    @Test
    fun aLineAboutToEndIsSkipped() {
        assertEquals(500L, LiveLyrics.holdMs(500))
        assertEquals(0L, LiveLyrics.holdMs(3_000))
    }

    @Test
    fun onlySongsWithTimedLyricsCount() {
        assertTrue(track(0).hasLiveLyrics)
        assertFalse(track(0, lyrics = false).hasLiveLyrics)
        assertTrue(PresenceSettings(lyricsSpot = LyricsSpot.OWN_LINE).usesLyrics)
        assertFalse(PresenceSettings().usesLyrics)
    }
}
