// the flagship touches the friends tab and guess the song share: colour pairs for each thing you can do, a soft glow
// that drifts behind a page, a spinning record, and a confetti burst. everything here slows to a stop on its own
// (or never moves in smooth mode), so the screen can rest and the battery doesn't pay for it

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

/** the colour pairs the friends tab and the game use, one per thing you can do */
internal object FriendsFx {
    val Room = listOf(Color(0xFF6A5CFF), Color(0xFF00B8FF))
    val Guess = listOf(Color(0xFFFF4D8D), Color(0xFFFF9A3C))
    val Blend = listOf(Color(0xFF00D39A), Color(0xFF0091FF))
    val Add = listOf(Color(0xFFB57BFF), Color(0xFFFF5CC8))
    /** the ring round someone who's listening right now */
    val Live = listOf(Color(0xFFFF4D8D), Color(0xFFFFB03C), Color(0xFF7B5CFF), Color(0xFF00B8FF), Color(0xFFFF4D8D))
    val Gold = Color(0xFFFFC94D)
    val Silver = Color(0xFFD7DCE3)
    val Bronze = Color(0xFFE29A63)
}

/** true while smooth mode is on: nothing on these pages moves on its own then */
@Composable
internal fun rememberSmooth(): Boolean {
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    return smooth
}

/**
 * An angle that spins a few turns and eases to a stop, starting again whenever [key] changes.
 * Read it in a draw lambda so only the drawing redoes, never the layout.
 */
@Composable
internal fun rememberSettlingSpin(key: Any?, turns: Float = 3f, millis: Int = 9_000): () -> Float {
    val smooth = rememberSmooth()
    val angle = remember { Animatable(0f) }
    LaunchedEffect(key, smooth) {
        if (smooth) return@LaunchedEffect
        angle.animateTo(angle.value + 360f * turns, tween(millis, easing = FastOutSlowInEasing))
    }
    return { angle.value }
}

/**
 * Soft blobs of [colors] behind a page that drift for a while and then hold still. [pulse] (0..1) brightens them,
 * for a beat or a countdown tick.
 */
@Composable
internal fun AuroraBackdrop(colors: List<Color>, modifier: Modifier = Modifier, key: Any? = colors, pulse: () -> Float = { 0f }) {
    val smooth = rememberSmooth()
    val drift = remember { Animatable(0f) }
    LaunchedEffect(key, smooth) {
        if (smooth) return@LaunchedEffect
        // a long slow drift that winds down, so a page left open goes quiet
        drift.animateTo(drift.value + 1f, tween(14_000, easing = FastOutSlowInEasing))
    }
    val shades = remember(colors) { colors.ifEmpty { FriendsFx.Room } }
    Box(
        modifier
            .fillMaxSize()
            .background(Color.Black)
            .drawWithCache {
                val radius = size.maxDimension * 0.62f
                onDrawBehind {
                    val t = drift.value * 2f * PI.toFloat()
                    val glow = 0.42f + 0.25f * pulse().coerceIn(0f, 1f)
                    val spots = listOf(
                        Offset(size.width * (0.18f + 0.08f * sin(t)), size.height * (0.16f + 0.05f * cos(t * 0.8f))),
                        Offset(size.width * (0.88f + 0.06f * cos(t * 1.2f)), size.height * (0.32f + 0.07f * sin(t))),
                        Offset(size.width * (0.42f + 0.1f * cos(t * 0.6f)), size.height * (0.86f + 0.04f * sin(t * 1.4f))),
                    )
                    spots.forEachIndexed { i, c ->
                        val color = shades[i % shades.size]
                        drawRect(
                            Brush.radialGradient(
                                0f to color.copy(alpha = glow),
                                1f to Color.Transparent,
                                center = c,
                                radius = radius,
                            ),
                        )
                    }
                    // a dark veil at the bottom, so whatever sits there reads
                    drawRect(Brush.verticalGradient(0f to Color.Transparent, 0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.55f)))
                }
            },
    )
}

/** a record: dark grooves, a coloured label, and a shine that sweeps round as it turns by [angle] degrees */
@Composable
internal fun Vinyl(colors: List<Color>, angle: () -> Float, modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val r = size.minDimension / 2f
        val c = Offset(size.width / 2f, size.height / 2f)
        drawCircle(Color(0xFF0C0C0E), r, c)
        // the grooves
        var g = r * 0.96f
        while (g > r * 0.42f) {
            drawCircle(Color.White.copy(alpha = 0.045f), g, c, style = Stroke(1f))
            g -= r * 0.045f
        }
        rotate(angle(), c) {
            // the shine, two opposite wedges of light like a real record under a lamp
            drawCircle(
                Brush.sweepGradient(
                    0f to Color.Transparent,
                    0.08f to Color.White.copy(alpha = 0.12f),
                    0.16f to Color.Transparent,
                    0.5f to Color.Transparent,
                    0.58f to Color.White.copy(alpha = 0.12f),
                    0.66f to Color.Transparent,
                    1f to Color.Transparent,
                    center = c,
                ),
                r * 0.97f,
                c,
            )
            drawCircle(Brush.linearGradient(colors.ifEmpty { FriendsFx.Guess }, start = Offset(c.x - r, c.y - r), end = Offset(c.x + r, c.y + r)), r * 0.36f, c)
            // a mark on the label so the turning shows
            drawCircle(Color.White.copy(alpha = 0.55f), r * 0.045f, Offset(c.x, c.y - r * 0.22f))
        }
        drawCircle(Color.Black, r * 0.05f, c)
    }
}

private class Piece(val x: Float, val vx: Float, val vy: Float, val spin: Float, val color: Color, val w: Float, val h: Float, val delay: Float)

/** a one-off shower of confetti over the whole box, fired again whenever [key] changes; nothing at all in smooth mode */
@Composable
internal fun ConfettiBurst(key: Any?, modifier: Modifier = Modifier, colors: List<Color> = FriendsFx.Live + FriendsFx.Gold) {
    val smooth = rememberSmooth()
    if (smooth) return
    val t = remember(key) { Animatable(0f) }
    val pieces = remember(key) {
        val rnd = Random(key.hashCode())
        List(90) {
            Piece(
                x = rnd.nextFloat(),
                vx = (rnd.nextFloat() - 0.5f) * 0.5f,
                vy = 0.55f + rnd.nextFloat() * 0.7f,
                spin = (rnd.nextFloat() - 0.5f) * 1440f,
                color = colors[rnd.nextInt(colors.size)],
                w = 6f + rnd.nextFloat() * 6f,
                h = 10f + rnd.nextFloat() * 8f,
                delay = rnd.nextFloat() * 0.25f,
            )
        }
    }
    LaunchedEffect(key) { t.animateTo(1f, tween(3_200, easing = LinearEasing)) }
    val done by remember(key) { androidx.compose.runtime.derivedStateOf { t.value >= 1f } }
    if (done) return
    Canvas(modifier.fillMaxSize()) {
        val now = t.value
        pieces.forEach { p ->
            val life = ((now - p.delay) / (1f - p.delay)).coerceIn(0f, 1f)
            if (life <= 0f || life >= 1f) return@forEach
            val x = size.width * (p.x + p.vx * life)
            // up a little first, then down past the bottom
            val y = size.height * (-0.08f + p.vy * life * life * 1.25f - 0.12f * sin(life * PI.toFloat()))
            val fade = if (life > 0.8f) (1f - life) / 0.2f else 1f
            rotate(p.spin * life, Offset(x, y)) {
                drawRect(p.color.copy(alpha = fade), topLeft = Offset(x - p.w / 2f, y - p.h / 2f), size = Size(p.w, p.h * (0.4f + 0.6f * kotlin.math.abs(cos(life * 9f + p.x * 6f)))))
            }
        }
    }
}
