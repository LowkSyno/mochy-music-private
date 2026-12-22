// CoverAir.kt
// snow, rain, embers and friends over an album page's artwork. every piece's path comes from its number and the time, so
// there's nothing to keep track of and it always looks the same for the same moment
package com.mochyy.mochymusic.ui.component.detail

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.R
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.sin

/** what falls or floats over the artwork */
enum class CoverAir(val label: String, @param:DrawableRes val icon: Int) {
    NONE("Off", R.drawable.re_off),
    SNOW("Snow", R.drawable.re_snow),
    RAIN("Rain", R.drawable.re_rain),
    EMBERS("Embers", R.drawable.flame),
    STARS("Stars", R.drawable.re_twinkle),
    DUST("Dust", R.drawable.re_dust),
    BUBBLES("Bubbles", R.drawable.re_bubbles),
    PETALS("Petals", R.drawable.re_flower),
}

/** [amount] is 0 to 1; it rests while [playing] says no (the artwork has scrolled away) */
@Composable
internal fun CoverAirLayer(air: CoverAir, amount: Float, playing: () -> Boolean = { true }) {
    if (air == CoverAir.NONE) return
    val clock by rememberDrawClock(playing)
    val star = remember { Path() }
    Canvas(Modifier.fillMaxSize()) {
        val t = clock
        val count = (14 + 90 * amount.coerceIn(0f, 1f)).toInt()
        for (i in 0 until count) piece(air, i, t, star)
    }
}

/** a number between 0 and 1 that's always the same for the same piece */
private fun luck(index: Int, salt: Float): Float {
    val v = sin(index * 127.1 + salt * 311.7) * 43758.5453
    return (v - floor(v)).toFloat()
}

private val EmberDark = Color(1f, 0.38f, 0.12f)
private val EmberBright = Color(1f, 0.8f, 0.12f)
private val DustColor = Color(1f, 0.95f, 0.82f)
private val PetalDark = Color(1f, 0.68f, 0.79f)
private val PetalBright = Color(1f, 0.84f, 0.79f)

private fun DrawScope.piece(air: CoverAir, index: Int, t: Float, star: Path) {
    val a = luck(index, 1f)
    val b = luck(index, 2f)
    val c = luck(index, 3f)
    val w = size.width
    val h = size.height
    val u = 1.dp.toPx()
    // 0 at the start of its trip, 1 at the end, over and over
    fun trip(seconds: Float) = (t / seconds + b) % 1f
    when (air) {
        CoverAir.NONE -> Unit
        CoverAir.SNOW -> {
            val p = trip(7 + 8 * c)
            val x = a * w + sin(t * (0.4f + c) + a * 9) * 18 * u
            drawCircle(Color.White, (1.2f + 2.6f * c) * u, Offset(x, p * (h + 20 * u) - 10 * u), alpha = 0.35f + 0.55f * c)
        }
        CoverAir.RAIN -> {
            val p = trip(0.7f + 0.6f * c)
            val x = a * (w + 60 * u) - p * 40 * u
            val y = p * (h + 60 * u) - 40 * u
            drawLine(Color.White, Offset(x, y), Offset(x - 3 * u, y + (14 + 16 * c) * u), strokeWidth = 1.1f * u, alpha = 0.14f + 0.24f * c)
        }
        CoverAir.EMBERS -> {
            val p = trip(4 + 5 * c)
            val at = Offset(a * w + sin(t * (0.8f + c) + a * 7) * 22 * u, h - p * h * (0.6f + 0.4f * c))
            val color = androidx.compose.ui.graphics.lerp(EmberDark, EmberBright, c)
            val shine = sin(p * PI.toFloat())
            drawCircle(color, (4.5f + 3 * c) * u, at, alpha = 0.16f * shine)
            drawCircle(color, (1 + 1.4f * c) * u, at, alpha = 0.95f * shine)
        }
        CoverAir.STARS -> {
            val shine = sin(t * (0.5f + 1.3f * c) + a * 20).coerceAtLeast(0f).pow(3)
            val r = (1.5f + 4 * c) * u
            val x = a * w
            val y = b * h * 0.85f
            star.rewind()
            star.moveTo(x, y - r)
            star.quadraticTo(x, y, x + r, y)
            star.quadraticTo(x, y, x, y + r)
            star.quadraticTo(x, y, x - r, y)
            star.quadraticTo(x, y, x, y - r)
            drawPath(star, Color.White, alpha = 0.12f + 0.88f * shine)
        }
        CoverAir.DUST -> {
            val at = Offset(a * w + sin(t / (5 + 6 * c) + a * 8) * 40 * u, b * h + cos(t / (6 + 5 * a) + c * 8) * 34 * u)
            drawCircle(DustColor, (0.8f + 1.6f * c) * u, at, alpha = 0.6f * (0.5f + 0.5f * sin(t * (0.3f + c) + b * 9)))
        }
        CoverAir.BUBBLES -> {
            if (index % 3 != 0) return
            val p = trip(8 + 7 * c)
            val r = (4 + 13 * c) * u
            val at = Offset(a * w + sin(t * 0.7f + a * 9) * 16 * u, h + 20 * u - p * (h + 50 * u))
            drawCircle(Color.White, r, at, alpha = 0.4f, style = Stroke(u))
            drawCircle(Color.White, r * 0.16f, Offset(at.x - r * 0.35f, at.y - r * 0.4f), alpha = 0.7f)
        }
        CoverAir.PETALS -> {
            if (index % 2 != 0) return
            val p = trip(8 + 7 * c)
            val x = a * (w + 80 * u) - p * 70 * u + sin(t * (0.6f + c) + a * 8) * 24 * u
            val y = p * (h + 40 * u) - 20 * u
            // it turns over as it falls, so it goes thin and wide again
            val wide = (4 + 5 * abs(cos(t * (0.7f + b) + c * 5))) * u
            withTransform({
                translate(x, y)
                rotate(((t * (0.5f + c) + a * 6) * 180f / PI.toFloat()) % 360f, Offset.Zero)
            }) {
                drawOval(androidx.compose.ui.graphics.lerp(PetalDark, PetalBright, c), Offset(-wide / 2, -5.5f * u), Size(wide, 11 * u), alpha = 0.85f)
            }
        }
    }
}
