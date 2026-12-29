// MeltShapes.kt

package com.mochyy.mochymusic.ui.player.styles

import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import coil3.size.Size as CoilSize
import coil3.transform.Transformation
import com.mochyy.mochymusic.ui.player.flagship.TransportShapes
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

/** a shape with straight sides whose corners are rounded off by [round] */
internal fun softCorners(points: List<Offset>, round: Float): Path {
    val path = Path()
    points.forEachIndexed { i, corner ->
        val before = points[(i + points.size - 1) % points.size]
        val after = points[(i + 1) % points.size]
        fun toward(other: Offset): Offset {
            val far = hypot(other.x - corner.x, other.y - corner.y)
            return corner + (other - corner) * (round.coerceAtMost(far / 2f) / far)
        }
        val from = toward(before)
        val to = toward(after)
        if (i == 0) path.moveTo(from.x, from.y) else path.lineTo(from.x, from.y)
        path.quadraticTo(corner.x, corner.y, to.x, to.y)
    }
    path.close()
    return path
}

/** Melt's own buttons: crisper triangles that touch, and two flat bars with small corners */
@Composable
internal fun rememberMeltShapes(): TransportShapes = remember {
    TransportShapes(
        play = softCorners(listOf(Offset(0f, 0f), Offset(78f, 45f), Offset(0f, 90f)), 9f),
        playSize = Size(78f, 90f),
        skip = softCorners(listOf(Offset(-3f, -3f), Offset(59f, 31f), Offset(-3f, 65f)), 11f),
        skipSize = Size(56f, 62f),
        skipStep = 54f,
        pairWidth = 110f,
        playShift = 6f,
        pauseWidth = 0.335f,
        pauseHeight = 0.97f,
        pauseGap = 0.135f,
        pauseRound = 0.22f,
    )
}

/**
 * Cuts a border off a cover: the black bars and the smeared strip some uploads carry along an edge, which a player drawn
 * to the very top of the screen would show as a line across it. A cover that simply has a plain background is left alone.
 */
internal object TrimBorder : Transformation() {
    override val cacheKey = "TrimBorder-1"

    override suspend fun transform(input: Bitmap, size: CoilSize): Bitmap {
        val w = input.width
        val h = input.height
        if (w < 32 || h < 32) return input
        val row = IntArray(w)
        val top = edge((h * MOST).toInt()) { y -> input.getPixels(row, 0, w, 0, y, w, 1); spread(row) }
        val bottom = edge((h * MOST).toInt()) { y -> input.getPixels(row, 0, w, 0, h - 1 - y, w, 1); spread(row) }
        val column = IntArray(h)
        val left = edge((w * MOST).toInt()) { x -> input.getPixels(column, 0, 1, x, 0, 1, h); spread(column) }
        val right = edge((w * MOST).toInt()) { x -> input.getPixels(column, 0, 1, w - 1 - x, 0, 1, h); spread(column) }
        if (top + bottom + left + right == 0) return input
        return Bitmap.createBitmap(input, left, top, w - left - right, h - top - bottom)
    }

    private const val MOST = 0.12f

    /** a line's light, and how far its pixels are from all being the same */
    internal class Line(val light: Int, val spread: Int)

    private fun spread(pixels: IntArray): Line {
        var low = 255
        var high = 0
        var sum = 0L
        val step = (pixels.size / 64).coerceAtLeast(1)
        var count = 0
        for (i in pixels.indices step step) {
            val p = pixels[i]
            val light = ((p shr 16 and 0xFF) * 3 + (p shr 8 and 0xFF) * 6 + (p and 0xFF)) / 10
            low = minOf(low, light)
            high = maxOf(high, light)
            sum += light
            count++
        }
        return Line((sum.toFloat() / count).roundToInt(), high - low)
    }

    /**
     * How many lines to cut from an edge. They have to be plain from side to side and also change on the way in, like a
     * smear does: then everything up to where it stops changing goes.
     */
    internal fun edge(most: Int, line: (Int) -> Line): Int {
        val first = line(0)
        if (first.spread > PLAIN) return 0
        var before = first
        var cut = 0
        for (i in 1 until most) {
            val now = line(i)
            if (now.spread > PLAIN) break
            if (abs(now.light - before.light) >= 4) cut = i + 1
            before = now
        }
        return cut
    }

    private const val PLAIN = 14
}
