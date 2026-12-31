package com.mochyy.mochymusic.social

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AchievementsTest {
    @Test fun `the owner has every achievement and name style`() {
        val got = Achievements.earned(ProfileStats(owner = true))
        assertEquals(Achievements.all.map { it.id }, got)
        assertTrue(NameStyle.entries.all { it.unlocked(got) })
    }

    @Test fun `everyone else still earns theirs`() {
        assertEquals(emptyList<String>(), Achievements.earned(ProfileStats()))
        assertEquals(listOf("first_hour", "squad"), Achievements.earned(ProfileStats(minutes = 60, friends = 1)))
    }
}
