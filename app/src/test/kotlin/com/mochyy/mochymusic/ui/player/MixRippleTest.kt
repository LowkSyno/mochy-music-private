package com.mochyy.mochymusic.ui.player

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MixRippleTest {
    @Test fun `rings only travel outwards and are spread evenly`() {
        val at = (0..2).map { ringReach(0L, it) }
        assertEquals(1f / 3f, at[1] - at[0], 0.001f)
        assertEquals(1f / 3f, at[2] - at[1], 0.001f)
        assertTrue(ringReach(500L, 0) > ringReach(100L, 0))
        assertTrue(ringReach(Long.MAX_VALUE / 2, 2) in 0f..1f)
    }

    @Test fun `a ring starts and ends unseen`() {
        assertEquals(0f, ringLight(0f), 0f)
        assertEquals(0f, ringLight(1f), 0f)
        assertTrue(ringLight(0.2f) > ringLight(0.7f))
    }
}
