package com.mochyy.mochymusic.ui.player.styles

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SharpUpscaleTest {
    private fun grey(light: Int) = (0xFF shl 24) or (light shl 16) or (light shl 8) or light
    private fun light(pixel: Int) = pixel and 0xFF

    // dark on the left half, light on the right
    private val edge = IntArray(16 * 16) { if (it % 16 < 8) grey(40) else grey(200) }

    @Test fun `one colour stays that colour`() {
        val big = SharpUpscale.sharpen(SharpUpscale.enlarge(IntArray(64) { grey(120) }, 8, 8, 24, 24), 24, 24)
        assertTrue(big.all { it == grey(120) })
    }

    @Test fun `a picture at its own size is the same picture`() = assertTrue(SharpUpscale.enlarge(edge, 16, 16, 16, 16).contentEquals(edge))

    @Test fun `sharpening makes an edge steeper without outlines`() {
        val big = SharpUpscale.enlarge(edge, 16, 16, 48, 48)
        val sharp = SharpUpscale.sharpen(big, 48, 48)
        fun soft(pixels: IntArray) = (0 until 48).count { light(pixels[24 * 48 + it]) in 60..180 }
        assertTrue(soft(sharp) <= soft(big))
        assertTrue(sharp.maxOf(::light) <= big.maxOf(::light))
        assertTrue(sharp.minOf(::light) >= big.minOf(::light))
        assertEquals(48 * 48, sharp.size)
    }
}
