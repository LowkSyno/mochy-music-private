package com.mochyy.mochymusic.ui.screens.search

import com.mochyy.mochymusic.constants.AudioQuality
import com.mochyy.mochymusic.playback.StreamCacheQuality
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OtherTakeTest {
    @Test fun otherTakesNobodyAskedFor() {
        listOf("Hello (Live)", "Hello (Sped Up)", "Hello - Live at Wembley", "Hello [Karaoke Version]", "Hello Nightcore", "Hello (Acoustic Cover)")
            .forEach { assertTrue(it, isOtherTakeOf(it, null, "hello adele")) }
        assertTrue(isOtherTakeOf("Hello", "Greatest Hits (Live)", "hello"))
    }

    @Test fun realNamesStay() {
        listOf("Live Forever", "Cover Me", "Hello", "Demons", "Undercover", "Live Your Life (feat. Rihanna)")
            .forEach { assertFalse(it, isOtherTakeOf(it, null, "song")) }
    }

    @Test fun askedForMeansWanted() {
        assertFalse(isOtherTakeOf("Hello (Live)", null, "hello live"))
        assertFalse(isOtherTakeOf("Hello (Sped Up)", null, "hello sped up"))
    }

    @Test fun mobileDataHasItsOwnQuality() {
        assertEquals(AudioQuality.LOW, StreamCacheQuality.forNetwork(AudioQuality.HIGH, AudioQuality.LOW, true))
        assertEquals(AudioQuality.HIGH, StreamCacheQuality.forNetwork(AudioQuality.HIGH, AudioQuality.LOW, false))
        assertEquals(AudioQuality.HIGH, StreamCacheQuality.forNetwork(AudioQuality.HIGH, AudioQuality.AUTO, true))
    }
}
