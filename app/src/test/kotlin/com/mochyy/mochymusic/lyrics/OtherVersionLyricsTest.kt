package com.mochyy.mochymusic.lyrics

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OtherVersionLyricsTest {
    private val lyrics = "[00:10.00]First line\n[01:00.00]Second line\n[03:20.00]Last line"

    @Test fun longerVersionsAreSpotted() {
        assertTrue(LyricsUtils.runsPast(lyrics, 180))
        assertFalse(LyricsUtils.runsPast(lyrics, 200))
        assertFalse(LyricsUtils.runsPast(lyrics, 240))
    }

    @Test fun nothingToCompareIsFine() {
        assertFalse(LyricsUtils.runsPast(lyrics, -1))
        assertFalse(LyricsUtils.runsPast("Just words\nwithout times", 100))
    }
}
