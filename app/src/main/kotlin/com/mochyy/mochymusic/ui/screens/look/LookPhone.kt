// LookPhone.kt

package com.mochyy.mochymusic.ui.screens.look

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.ui.utils.AppMotion
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** a phone this much wider than it's tall */
internal const val LookPhoneAspect = 100f / 206f

internal val LookGlow = listOf(Color(0xFF8A5CFF), Color(0xFFFF5C9E), Color(0xFF2FD3C6))

/** a slow clock in seconds for the little phones; it stands still with animations off or in smooth mode */
@Composable
internal fun rememberLookClock(running: Boolean = true): () -> Float {
    val seconds = remember { mutableFloatStateOf(0.6f) }
    val smooth by rememberPreference(SmoothModeKey, false)
    val go = running && AppMotion.enabled && !smooth
    LaunchedEffect(go) {
        if (!go) return@LaunchedEffect
        var last = -1L
        while (true) withFrameNanos { now ->
            if (last >= 0) seconds.floatValue += ((now - last) / 1e9f).coerceAtMost(0.05f)
            last = now
        }
    }
    return remember { { seconds.floatValue } }
}

/** a little phone showing the app in one of its two looks, everything drawn in hundredths of its width */
@Composable
internal fun LookPhone(simple: Boolean, clock: () -> Float, modifier: Modifier = Modifier) =
    LookPhone(modifier) { u -> if (simple) simpleHome(u) else replayHome(u, clock()) }

/** the same little phone with Pearmochy's Home on it */
@Composable
internal fun PearPhone(modifier: Modifier = Modifier) = LookPhone(modifier) { u -> pearHome(u) }

@Composable
private fun LookPhone(modifier: Modifier, home: DrawScope.(Float) -> Unit) {
    val outline = remember { Path() }
    Canvas(modifier.aspectRatio(LookPhoneAspect)) {
        val u = size.width / 100f
        outline.reset()
        outline.addRoundRect(RoundRect(0f, 0f, size.width, size.height, CornerRadius(14f * u)))
        clipPath(outline) { home(u) }
        drawPath(outline, Color.White.copy(alpha = 0.2f), style = Stroke(1.6f * u))
    }
}

private fun DrawScope.box(u: Float, x: Float, y: Float, w: Float, h: Float, r: Float, color: Color) =
    drawRoundRect(color, Offset(x * u, y * u), Size(w * u, h * u), CornerRadius(r * u))

private fun DrawScope.box(u: Float, x: Float, y: Float, w: Float, h: Float, r: Float, brush: Brush) =
    drawRoundRect(brush, Offset(x * u, y * u), Size(w * u, h * u), CornerRadius(r * u))

/** a made up cover: two colours and a shape */
private fun DrawScope.cover(u: Float, x: Float, y: Float, side: Float, r: Float, kind: Int) {
    val (a, b) = Covers[kind % Covers.size]
    box(u, x, y, side, side, r, Brush.linearGradient(listOf(a, b), Offset(x * u, y * u), Offset((x + side) * u, (y + side) * u)))
    drawCircle(Color.White.copy(alpha = 0.3f), side * 0.2f * u, Offset((x + side * (if (kind % 2 == 0) 0.62f else 0.4f)) * u, (y + side * 0.45f) * u))
}

private val Covers = listOf(
    Color(0xFFFF8A4C) to Color(0xFFD6336C),
    Color(0xFF4C8DFF) to Color(0xFF2B2E83),
    Color(0xFF34C98E) to Color(0xFF0F5C5B),
    Color(0xFFFFD166) to Color(0xFFE76F51),
    Color(0xFFB983FF) to Color(0xFF5A2A9D),
    Color(0xFFFF6B9D) to Color(0xFF7A1F5C),
)

private val Bone = Color.White.copy(alpha = 0.9f)
private val BoneDim = Color.White.copy(alpha = 0.4f)
private val Glass = Color(0xF23A3A3E)

private fun DrawScope.glow(u: Float, x: Float, y: Float, r: Float, color: Color, alpha: Float) {
    val at = Offset(x * u, y * u)
    drawCircle(Brush.radialGradient(listOf(color.copy(alpha = alpha), color.copy(alpha = 0f)), at, r * u), r * u, at)
}

private fun DrawScope.glass(u: Float, x: Float, y: Float, w: Float, h: Float, r: Float, alpha: Float = 0.14f) {
    box(u, x, y, w, h, r, Color.White.copy(alpha = alpha))
    drawRoundRect(
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.4f), Color.White.copy(alpha = 0.06f)), y * u, (y + h) * u),
        Offset(x * u, y * u), Size(w * u, h * u), CornerRadius(r * u), style = Stroke(0.7f * u),
    )
}

private fun DrawScope.replayHome(u: Float, t: Float) {
    drawRect(Color(0xFF08070C))
    val a = t * 2f * PI.toFloat() / 9f
    glow(u, 26f + 14f * cos(a), 26f + 9f * sin(a), 74f, LookGlow[0], 0.75f)
    glow(u, 82f + 12f * sin(a), 48f + 14f * cos(a), 66f, LookGlow[1], 0.6f)
    glow(u, 46f + 22f * cos(a + 2f), 148f + 12f * sin(a), 70f, LookGlow[2], 0.42f)

    box(u, 9f, 19f, 24f, 2.6f, 1.3f, BoneDim)
    box(u, 9f, 25f, 56f, 7.5f, 3f, Bone)
    drawCircle(Bone.copy(alpha = 0.35f), 5f * u, Offset(86f * u, 25f * u))

    // jump back in, with the light sweeping over it
    val shift = (t * 0.22f) % 1.6f - 0.3f
    box(u, 8f, 41f, 84f, 48f, 10f, Brush.linearGradient(listOf(Color(0xFFFF7A59), Color(0xFFD63BA0), Color(0xFF6A3DF0)), Offset(8f * u, 41f * u), Offset(92f * u, 89f * u)))
    box(
        u, 8f, 41f, 84f, 48f, 10f,
        Brush.linearGradient(
            listOf(Color.Transparent, Color.White.copy(alpha = 0.22f), Color.Transparent),
            Offset((8f + 84f * shift) * u, 41f * u), Offset((30f + 84f * shift) * u, 89f * u),
        ),
    )
    cover(u, 14f, 48f, 34f, 6f, 3)
    box(u, 53f, 53f, 30f, 5f, 2.5f, Bone)
    box(u, 53f, 61f, 20f, 3f, 1.5f, Color.White.copy(alpha = 0.6f))
    glow(u, 59f, 76f, 12f, Color.White, 0.5f)
    drawCircle(Color.White, 6.4f * u, Offset(59f * u, 76f * u))
    drawPath(
        Path().apply {
            moveTo(57.2f * u, 72.9f * u)
            lineTo(62.2f * u, 76f * u)
            lineTo(57.2f * u, 79.1f * u)
            close()
        },
        Color(0xFF1A1022),
    )
    // the music itself
    repeat(5) { i ->
        val h = 3f + 6f * (0.5f + 0.5f * sin(t * 5f + i * 1.3f))
        box(u, 72f + i * 3.2f, 76f - h / 2f, 1.7f, h, 0.85f, Color.White.copy(alpha = 0.85f))
    }

    listOf(24f, 30f, 20f).foldIndexed(8f) { i, x, w ->
        glass(u, x, 95f, w, 9f, 4.5f, if (i == 0) 0.3f else 0.12f)
        box(u, x + 5f, 98.6f, w - 10f, 2f, 1f, if (i == 0) Bone else BoneDim)
        x + w + 4f
    }

    box(u, 9f, 112f, 38f, 4.6f, 2.3f, Bone)
    repeat(3) { cover(u, 8f + it * 41f, 121f, 37f, 8f, it + 4) }

    glass(u, 8f, 163f, 84f, 15f, 5f, 0.18f)
    cover(u, 10f, 165f, 11f, 3f, 3)
    box(u, 25f, 167.5f, 30f, 2.8f, 1.4f, Bone)
    box(u, 25f, 172.3f, 18f, 2.2f, 1.1f, BoneDim)
    drawCircle(Bone, 2.6f * u, Offset(84f * u, 170.5f * u))
    glass(u, 8f, 181f, 84f, 15f, 7.5f, 0.18f)
    box(u, 10f, 183f, 16f, 11f, 5.5f, Color.White.copy(alpha = 0.24f))
    repeat(5) { drawCircle(if (it == 0) Bone else BoneDim, 2.5f * u, Offset((18f + it * 16f) * u, 188.5f * u)) }
}

private fun DrawScope.simpleHome(u: Float) {
    drawRect(Brush.verticalGradient(listOf(Color(0xFF2A1D31), Color(0xFF1C1321), Color(0xFF150E19))))
    // its name and your picture, then your things in two columns
    box(u, 7f, 17.5f, 27f, 7.6f, 3f, Bone)
    drawCircle(BoneDim, 4.8f * u, Offset(88f * u, 21.4f * u))
    repeat(4) { row ->
        repeat(2) { column ->
            val x = 7f + column * 43.8f
            val y = 31f + row * 14.6f
            box(u, x, y, 42.2f, 13f, 2.6f, Color.White.copy(alpha = 0.09f))
            cover(u, x, y, 13f, 2.6f, row * 2 + column)
            box(u, x + 16f, y + 5.2f, 20f - (row + column) % 3 * 4f, 2.6f, 1.3f, Bone)
        }
    }
    // for you, new, stations
    box(u, 7f, 92.5f, 52f, 9f, 4.5f, Color.White.copy(alpha = 0.09f))
    box(u, 7.8f, 93.3f, 17f, 7.4f, 3.7f, Bone)
    box(u, 28.5f, 96f, 9f, 2f, 1f, BoneDim)
    box(u, 42f, 96f, 13f, 2f, 1f, BoneDim)
    box(u, 7f, 107.5f, 44f, 4.8f, 1.8f, Bone)
    // tall cards that are all picture
    listOf(1, 4).forEachIndexed { i, kind ->
        val x = 7f + i * 51f
        val (a, b) = Covers[kind]
        box(u, x, 116f, 48f, 60f, 5f, Brush.linearGradient(listOf(a, b), Offset(x * u, 116f * u), Offset((x + 48f) * u, 176f * u)))
        drawCircle(Color.White.copy(alpha = 0.22f), 10f * u, Offset((x + 28f) * u, 134f * u))
        box(u, x + 5f, 150f, 28f, 4f, 1.6f, Bone)
        box(u, x + 5f, 156.5f, 20f, 2.2f, 1.1f, BoneDim)
    }
    drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color(0xE6150E19)), 146f * u, 192f * u), Offset(0f, 146f * u), Size(size.width, size.height))
    // the tabs' small capsule over the right end of the mini player
    box(u, 55f, 164.5f, 40f, 13.5f, 6.75f, Glass)
    box(u, 56f, 165.5f, 12.6f, 11.5f, 5.75f, Color.Black.copy(alpha = 0.4f))
    repeat(3) { drawCircle(if (it == 0) Bone else BoneDim, 2.3f * u, Offset((62.3f + it * 12.7f) * u, 171.25f * u)) }
    box(u, 5f, 180.5f, 90f, 14.5f, 7.25f, Glass)
    cover(u, 8.6f, 182.9f, 9.7f, 2.4f, 3)
    box(u, 21.5f, 184.9f, 28f, 2.6f, 1.3f, Bone)
    box(u, 21.5f, 189.2f, 17f, 2.1f, 1.05f, BoneDim)
    drawCircle(Bone, 2.5f * u, Offset(78f * u, 187.7f * u))
    drawCircle(BoneDim, 2.5f * u, Offset(87.5f * u, 187.7f * u))
}

private fun DrawScope.pearHome(u: Float) {
    drawRect(Color.Black)
    box(u, 8f, 18f, 32f, 8f, 3f, Bone)
    drawCircle(BoneDim, 5f * u, Offset(86f * u, 22f * u))
    // tall top picks, then covers in a row
    box(u, 8f, 35f, 34f, 3.6f, 1.6f, Bone)
    listOf(5, 1).forEachIndexed { i, kind ->
        val x = 8f + i * 64f
        val (a, b) = Covers[kind]
        box(u, x, 43f, 60f, 78f, 5f, Brush.verticalGradient(listOf(a, b), 43f * u, 121f * u))
        drawCircle(Color.White.copy(alpha = 0.22f), 14f * u, Offset((x + 36f) * u, 72f * u))
        box(u, x + 6f, 107f, 30f, 3.4f, 1.6f, Bone)
        box(u, x + 6f, 113f, 21f, 2.2f, 1.1f, BoneDim)
    }
    box(u, 8f, 130f, 40f, 3.6f, 1.6f, Bone)
    repeat(3) { cover(u, 8f + it * 38f, 138f, 34f, 2.4f, it + 2) }
    // the song in one glass pill and the tabs in another
    box(u, 6f, 160f, 88f, 13f, 6.5f, Glass)
    cover(u, 9.5f, 162f, 9f, 2f, 3)
    box(u, 22f, 165.2f, 30f, 2.6f, 1.3f, Bone)
    drawCircle(Bone, 2.4f * u, Offset(78f * u, 166.5f * u))
    drawCircle(BoneDim, 2.4f * u, Offset(87f * u, 166.5f * u))
    box(u, 6f, 177f, 88f, 18f, 9f, Glass)
    glass(u, 7.5f, 178.5f, 18f, 15f, 7.5f)
    repeat(5) {
        val x = 16.5f + it * 16.8f
        val ink = if (it == 0) PearBlue else BoneDim
        drawCircle(ink, 2.7f * u, Offset(x * u, 184f * u))
        box(u, x - 4f, 189f, 8f, 1.6f, 0.8f, ink)
    }
}

private val PearBlue = Color(0xFF2F8FFF)
