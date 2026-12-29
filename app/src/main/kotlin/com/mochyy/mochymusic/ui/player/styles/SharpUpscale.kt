// SharpUpscale.kt

package com.mochyy.mochymusic.ui.player.styles

import android.graphics.Bitmap
import coil3.size.Dimension
import coil3.size.Size
import coil3.transform.Transformation
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/**
 * Draws a cover that's smaller than its place on the screen up to that size, keeping edges clean where the phone's own
 * stretching smears them. It can't add detail that isn't in the picture. One that's big enough already is left as it is.
 */
internal object SharpUpscale : Transformation() {
    override val cacheKey = "SharpUpscale-1"

    // more than this and there's too little picture to work from
    private const val MostTimes = 3f
    private const val MostPixels = 3_200_000

    override suspend fun transform(input: Bitmap, size: Size): Bitmap {
        val wide = (size.width as? Dimension.Pixels)?.px ?: return input
        val high = (size.height as? Dimension.Pixels)?.px ?: return input
        val source = if (input.config == Bitmap.Config.ARGB_8888) input else input.copy(Bitmap.Config.ARGB_8888, false) ?: return input
        val scale = maxOf(wide / source.width.toFloat(), high / source.height.toFloat()).coerceAtMost(MostTimes)
        if (scale < 1.08f) return input
        // only what will be seen, its middle
        val cutW = (wide / scale).roundToInt().coerceIn(1, source.width)
        val cutH = (high / scale).roundToInt().coerceIn(1, source.height)
        val w = (cutW * scale).roundToInt()
        val h = (cutH * scale).roundToInt()
        if (w * h > MostPixels) return input
        val pixels = IntArray(cutW * cutH)
        source.getPixels(pixels, 0, cutW, (source.width - cutW) / 2, (source.height - cutH) / 2, cutW, cutH)
        val context = currentCoroutineContext()
        val big = sharpen(enlarge(pixels, cutW, cutH, w, h) { context.ensureActive() }, w, h) { context.ensureActive() }
        return Bitmap.createBitmap(big, w, h, Bitmap.Config.ARGB_8888)
    }

    /** a smooth curve through the four nearest pixels (Catmull-Rom), across and then down */
    internal fun enlarge(from: IntArray, fromW: Int, fromH: Int, w: Int, h: Int, onRow: () -> Unit = {}): IntArray {
        val acrossAt = IntArray(w * 4)
        val across = weights(fromW, w, acrossAt)
        val between = IntArray(w * fromH)
        for (y in 0 until fromH) {
            onRow()
            val row = y * fromW
            for (x in 0 until w) {
                val i = x * 4
                between[y * w + x] = mix(
                    from[row + acrossAt[i]], from[row + acrossAt[i + 1]], from[row + acrossAt[i + 2]], from[row + acrossAt[i + 3]],
                    across[i], across[i + 1], across[i + 2], across[i + 3],
                )
            }
        }
        val downAt = IntArray(h * 4)
        val down = weights(fromH, h, downAt)
        val out = IntArray(w * h)
        for (y in 0 until h) {
            onRow()
            val i = y * 4
            val a = downAt[i] * w
            val b = downAt[i + 1] * w
            val c = downAt[i + 2] * w
            val d = downAt[i + 3] * w
            for (x in 0 until w) out[y * w + x] = mix(between[a + x], between[b + x], between[c + x], between[d + x], down[i], down[i + 1], down[i + 2], down[i + 3])
        }
        return out
    }

    private fun weights(from: Int, to: Int, at: IntArray): FloatArray {
        val out = FloatArray(to * 4)
        for (i in 0 until to) {
            val spot = (i + 0.5f) * from / to - 0.5f
            val base = floor(spot).toInt()
            for (k in 0 until 4) {
                at[i * 4 + k] = (base - 1 + k).coerceIn(0, from - 1)
                val far = abs(spot - (base - 1 + k))
                out[i * 4 + k] = when {
                    far < 1f -> 1.5f * far * far * far - 2.5f * far * far + 1f
                    far < 2f -> -0.5f * far * far * far + 2.5f * far * far - 4f * far + 2f
                    else -> 0f
                }
            }
        }
        return out
    }

    private fun mix(a: Int, b: Int, c: Int, d: Int, wa: Float, wb: Float, wc: Float, wd: Float): Int {
        val red = (a shr 16 and 0xFF) * wa + (b shr 16 and 0xFF) * wb + (c shr 16 and 0xFF) * wc + (d shr 16 and 0xFF) * wd
        val green = (a shr 8 and 0xFF) * wa + (b shr 8 and 0xFF) * wb + (c shr 8 and 0xFF) * wc + (d shr 8 and 0xFF) * wd
        val blue = (a and 0xFF) * wa + (b and 0xFF) * wb + (c and 0xFF) * wc + (d and 0xFF) * wd
        return pack(red.roundToInt(), green.roundToInt(), blue.roundToInt())
    }

    private fun pack(red: Int, green: Int, blue: Int): Int =
        (0xFF shl 24) or (red.coerceIn(0, 255) shl 16) or (green.coerceIn(0, 255) shl 8) or blue.coerceIn(0, 255)

    /**
     * Firms up edges by their brightness alone, and never past the lightest and darkest pixel around them, so there are
     * no glowing outlines. Flat parts stay flat, or the grain of a squeezed picture would come up.
     */
    internal fun sharpen(from: IntArray, w: Int, h: Int, onRow: () -> Unit = {}): IntArray {
        if (w < 3 || h < 3) return from
        val light = IntArray(w * h)
        for (i in from.indices) {
            val p = from[i]
            light[i] = ((p shr 16 and 0xFF) * 77 + (p shr 8 and 0xFF) * 150 + (p and 0xFF) * 29) shr 8
        }
        val out = from.copyOf()
        for (y in 1 until h - 1) {
            onRow()
            for (x in 1 until w - 1) {
                val i = y * w + x
                val here = light[i]
                val up = light[i - w]
                val under = light[i + w]
                val left = light[i - 1]
                val right = light[i + 1]
                val low = minOf(here, minOf(minOf(up, under), minOf(left, right)))
                val high = maxOf(here, maxOf(maxOf(up, under), maxOf(left, right)))
                if (high - low < Flat) continue
                val push = (here - (up + under + left + right) / 4f) * Strength
                val change = (here + push).coerceIn(low.toFloat(), high.toFloat()) - here
                val by = if (change >= 0f) floor(change + 0.5f).toInt() else ceil(change - 0.5f).toInt()
                if (by == 0) continue
                val p = from[i]
                out[i] = pack((p shr 16 and 0xFF) + by, (p shr 8 and 0xFF) + by, (p and 0xFF) + by)
            }
        }
        return out
    }

    private const val Flat = 6
    private const val Strength = 1.4f
}
