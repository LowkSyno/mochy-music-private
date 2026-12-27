// ReDraw.kt
// drawing on a page's artwork with a finger: a pen, a marker, a neon tube and spray paint. a line is kept as points that
// are parts of the artwork's width and height, so it sits in the same place on every phone
package com.mochyy.mochymusic.ui.screens.album

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PointMode
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.R
import kotlinx.serialization.Serializable
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.random.Random

@Serializable
enum class ReBrush(val label: String, @param:DrawableRes val icon: Int) {
    PEN("Pen", R.drawable.re_pen), MARKER("Marker", R.drawable.edit), NEON("Neon", R.drawable.re_light), SPRAY("Spray", R.drawable.re_dust),
}

/** one line; [points] go x, y, x, y..., [size] is its width in dp */
@Serializable
data class ReStroke(val points: List<Float>, val color: Int = -1, val size: Float = 6f, val brush: ReBrush = ReBrush.PEN)

/** enough for a real drawing, and light enough to draw on every frame of a scroll */
internal const val MostStrokes = 160
internal const val MostPoints = 700

@Composable
internal fun ReDrawing(lines: List<ReStroke>, modifier: Modifier = Modifier) {
    Canvas(modifier) { lines.forEach { line(it) } }
}

/** the line under the finger, on its own so the finished ones aren't drawn again for each point */
@Composable
internal fun ReDrawingLine(line: () -> ReStroke?, modifier: Modifier = Modifier) {
    Canvas(modifier) { line()?.let { line(it) } }
}

private fun DrawScope.line(s: ReStroke) {
    if (s.points.size < 2) return
    val at = List(s.points.size / 2) { Offset(s.points[it * 2] * size.width, s.points[it * 2 + 1] * size.height) }
    val color = Color(s.color)
    val wide = s.size.dp.toPx()
    if (s.brush == ReBrush.SPRAY) {
        spray(at, color, wide)
        return
    }
    if (at.size == 1) {
        if (s.brush == ReBrush.NEON) drawCircle(color.copy(alpha = 0.25f), wide * 1.6f, at[0])
        drawCircle(if (s.brush == ReBrush.NEON) Color.White else color.copy(alpha = if (s.brush == ReBrush.MARKER) 0.55f else 1f), wide / 2, at[0])
        return
    }
    // through the middles between the points, so a shaky finger still draws a smooth line
    val path = Path().apply {
        moveTo(at[0].x, at[0].y)
        for (i in 1 until at.lastIndex) quadraticTo(at[i].x, at[i].y, (at[i].x + at[i + 1].x) / 2, (at[i].y + at[i + 1].y) / 2)
        lineTo(at.last().x, at.last().y)
    }
    fun pull(width: Float, ink: Color, cap: StrokeCap = StrokeCap.Round) = drawPath(path, ink, style = Stroke(width, cap = cap, join = StrokeJoin.Round))
    when (s.brush) {
        ReBrush.PEN -> pull(wide, color)
        ReBrush.MARKER -> pull(wide * 2.2f, color.copy(alpha = 0.55f), StrokeCap.Square)
        ReBrush.NEON -> {
            pull(wide * 4.6f, color.copy(alpha = 0.09f))
            pull(wide * 3f, color.copy(alpha = 0.16f))
            pull(wide * 1.8f, color.copy(alpha = 0.55f))
            pull(wide * 0.75f, Color.White)
        }
        ReBrush.SPRAY -> Unit
    }
}

private fun DrawScope.spray(at: List<Offset>, color: Color, wide: Float) {
    val dots = ArrayList<Offset>()
    // the same dots every time it's drawn
    val luck = Random(at.size * 31 + at[0].x.toInt())
    at.forEach { p ->
        repeat(12) {
            val a = luck.nextFloat() * 6.2832f
            // more of them near the middle
            val r = wide * 2.4f * luck.nextFloat() * luck.nextFloat()
            dots += Offset(p.x + r * cos(a), p.y + r * sin(a))
        }
    }
    drawPoints(dots, PointMode.Points, color.copy(alpha = 0.7f), strokeWidth = (wide * 0.2f).coerceAtLeast(1.4f), cap = StrokeCap.Round)
}

/** the line nearest a spot (a part of the artwork), for the rubber: it takes whole lines */
internal fun nearestLine(lines: List<ReStroke>, x: Float, y: Float, band: Size): Int? {
    var best = -1
    var least = 0.045f * band.width
    lines.forEachIndexed { i, s ->
        for (k in 0 until s.points.size / 2) {
            val d = hypot((s.points[k * 2] - x) * band.width, (s.points[k * 2 + 1] - y) * band.height)
            if (d <= least) {
                least = d
                best = i
            }
        }
    }
    return best.takeIf { it >= 0 }
}
