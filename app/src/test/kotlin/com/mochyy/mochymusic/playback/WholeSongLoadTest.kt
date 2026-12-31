package com.mochyy.mochymusic.playback

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WholeSongLoadTest {
    private val room = 64 * 1024 * 1024

    @Test fun `the playing song keeps loading while there is room`() {
        assertTrue(loadsOn(playing = true, positionUs = 0L, usedBytes = 5_000_000, roomBytes = room) { true })
        assertFalse(loadsOn(playing = true, positionUs = 0L, usedBytes = room, roomBytes = room) { true })
    }

    @Test fun `the next song, a paused one and a switched off setting keep to the usual minute`() {
        assertFalse(loadsOn(playing = true, positionUs = -1L, usedBytes = 0, roomBytes = room) { true })
        assertFalse(loadsOn(playing = false, positionUs = 0L, usedBytes = 0, roomBytes = room) { true })
        assertFalse(loadsOn(playing = true, positionUs = 0L, usedBytes = 0, roomBytes = room) { false })
    }

    @Test fun `room follows the phone but stays sensible`() {
        assertEquals(12 * 1024 * 1024, wholeSongRoom(32L * 1024 * 1024))
        assertEquals(64 * 1024 * 1024, wholeSongRoom(1024L * 1024 * 1024))
        assertEquals((256L * 1024 * 1024 / 5).toInt(), wholeSongRoom(256L * 1024 * 1024))
    }
}
