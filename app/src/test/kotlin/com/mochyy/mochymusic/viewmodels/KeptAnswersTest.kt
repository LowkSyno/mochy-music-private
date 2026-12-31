package com.mochyy.mochymusic.viewmodels

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class KeptAnswersTest {
    private var time = 0L
    private val kept = KeptAnswers<String>(most = 2, goodForMs = 100, now = { time })

    @Test
    fun `answers run out and the oldest makes room`() {
        kept.put("a", "1")
        assertEquals("1", kept["a"])
        time = 100
        assertNull(kept["a"])
        kept.put("a", "1"); kept.put("b", "2"); kept.put("c", "3")
        assertNull(kept["a"])
        assertEquals("3", kept["c"])
    }

    @Test
    fun `a failed answer only takes itself out`() {
        val old = String(charArrayOf('x'))
        kept.put("a", old)
        kept.put("a", "new")
        kept.drop("a", old)
        assertEquals("new", kept["a"])
        kept.drop("a", "new")
        assertNull(kept["a"])
    }
}
