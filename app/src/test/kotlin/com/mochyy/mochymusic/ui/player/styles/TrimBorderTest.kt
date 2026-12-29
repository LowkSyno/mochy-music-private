package com.mochyy.mochymusic.ui.player.styles

import org.junit.Assert.assertEquals
import org.junit.Test

class TrimBorderTest {
    private fun cut(vararg lines: Pair<Int, Int>) = TrimBorder.edge(lines.size) { TrimBorder.Line(lines[it].first, lines[it].second) }

    @Test fun `a smeared strip goes up to where it stops changing`() =
        assertEquals(6, cut(1 to 0, 1 to 0, 30 to 2, 110 to 3, 40 to 2, 0 to 0, 0 to 0, 90 to 200))

    @Test fun `a plain background stays`() = assertEquals(0, cut(255 to 0, 255 to 0, 254 to 1, 255 to 0))

    @Test fun `a picture up to the edge stays`() = assertEquals(0, cut(90 to 180, 40 to 120, 100 to 90))
}
