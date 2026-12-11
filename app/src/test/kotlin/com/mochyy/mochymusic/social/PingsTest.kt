// PingsTest.kt

package com.mochyy.mochymusic.social

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PingsTest {
    @Test
    fun onlyRealSongIdsCanBeSentOrReceived() {
        assertTrue(Pings.canSend("dQw4w9WgXcQ"))
        assertTrue(Pings.canSend("abc_DEF-123"))
        assertFalse(Pings.canSend(null))
        assertFalse(Pings.canSend(""))
        assertFalse(Pings.canSend("local:/storage/song.mp3"))
        assertFalse(Pings.canSend("../../etc"))
        assertFalse(Pings.canSend("https://evil.example/x"))
        assertFalse(Pings.canSend("a".repeat(65)))
    }
}
