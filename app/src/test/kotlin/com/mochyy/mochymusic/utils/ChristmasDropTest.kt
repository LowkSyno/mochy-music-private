package com.mochyy.mochymusic.utils

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class ChristmasDropTest {
    @Test
    fun `the drop runs from december 1 to january 7`() {
        assertFalse(ChristmasDrop.liveOn(LocalDate.of(2026, 11, 30)))
        assertTrue(ChristmasDrop.liveOn(LocalDate.of(2026, 12, 1)))
        assertTrue(ChristmasDrop.liveOn(LocalDate.of(2026, 12, 31)))
        assertTrue(ChristmasDrop.liveOn(LocalDate.of(2027, 1, 7)))
        assertFalse(ChristmasDrop.liveOn(LocalDate.of(2027, 1, 8)))
    }

    @Test
    fun `every icon has a name and alias of its own`() {
        assertEquals(AppIcon.entries.size, AppIcon.entries.map { it.name }.toSet().size)
        assertEquals(AppIcon.entries.size, AppIcon.entries.map { it.alias }.toSet().size)
        assertEquals(5, AppIcon.presets.count { it.family == AppIconFamily.Christmas })
    }
}
