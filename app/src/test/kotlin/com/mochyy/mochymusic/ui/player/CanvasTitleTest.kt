package com.mochyy.mochymusic.ui.player

import org.junit.Assert.assertEquals
import org.junit.Test

class CanvasTitleTest {
    private fun of(title: String) = originalSongTitle(normalizeCanvasSongTitle(title))

    @Test fun `an edit goes back to the song it was made from`() {
        assertEquals("RODEO", of("RODEO (Bass Boosted + Slowed)"))
        assertEquals("Sunset in Texas", of("Sunset in Texas(Slowed and Reverb)"))
        assertEquals("After Dark", of("After Dark - Super Slowed"))
        assertEquals("After Dark", of("After Dark slowed + reverb"))
        assertEquals("Heat Waves", of("Heat Waves [Sped Up]"))
        assertEquals("Money Trees", of("Money Trees sped up"))
    }

    @Test fun `any other title stays`() {
        assertEquals("Blinding Lights", of("Blinding Lights"))
        assertEquals("Slowed", of("Slowed"))
        assertEquals("Reverberation", of("Reverberation"))
        assertEquals("Anti-Hero", of("Anti-Hero"))
    }
}
