// MixRipple.kt
// soft rings going out from the middle while two songs blend. the open player and the mini player read the same clock, so
// their rings go out together. after the mixing animation in BitChord (GPL v3) by TeamBitChord

package com.mochyy.mochymusic.ui.player

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.LocalPlayerConnection

private const val RingMs = 3_000L
private const val Rings = 3
private const val FadeMs = 700

/** how far out ring [index] is at [clockMs], 0 in the middle to 1 at the edge */
internal fun ringReach(clockMs: Long, index: Int): Float =
    (Math.floorMod(clockMs + index * RingMs / Rings, RingMs)).toFloat() / RingMs

/** comes up quickly near the middle and is gone by the time it gets to the edge */
internal fun ringLight(reach: Float): Float {
    val rise = (reach / 0.18f).coerceIn(0f, 1f)
    val fall = 1f - reach
    return rise * rise * (3f - 2f * rise) * fall * fall
}

/**
 * [centerY] is how far down the middle sits, as a share of the height. [shown] is read while drawing, and nothing runs while
 * it's zero.
 */
@Composable
internal fun MixRipple(
    shown: () -> Float,
    modifier: Modifier = Modifier,
    centerY: Float = 0.5f,
    band: Dp = 46.dp,
    strength: Float = 0.3f,
) {
    val connection = LocalPlayerConnection.current ?: return
    val mixing by connection.isCrossmixing.collectAsState()
    val transport by connection.uiState.transportState.collectAsState()
    MixRings(mixing && transport.isPlaying, shown, modifier, centerY, band, strength)
}

@Composable
internal fun MixRings(
    on: Boolean,
    shown: () -> Float,
    modifier: Modifier = Modifier,
    centerY: Float = 0.5f,
    band: Dp = 46.dp,
    strength: Float = 0.3f,
) {
    val fade = animateFloatAsState(if (on) 1f else 0f, tween(FadeMs), label = "mixRipple")
    val present by remember { derivedStateOf { fade.value > 0.001f } }
    if (!on && !present) return
    val currentShown by rememberUpdatedState(shown)
    val seen by remember { derivedStateOf { currentShown() > 0.01f } }
    if (!seen) return
    var clock by remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        while (true) withFrameMillis { clock = it }
    }
    Canvas(modifier.clipToBounds().graphicsLayer { alpha = fade.value * currentShown().coerceIn(0f, 1f) }) {
        val middle = Offset(size.width / 2f, size.height * centerY)
        // to the sides and a little past them, never round the whole page
        val far = size.width * 0.62f
        val half = band.toPx() / 2f
        for (i in 0 until Rings) {
            val reach = ringReach(clock, i)
            val light = ringLight(reach) * strength
            if (light < 0.004f) continue
            val radius = far * reach
            val outer = radius + half
            val inner = ((radius - half) / outer).coerceIn(0f, 1f)
            val peak = (radius / outer).coerceIn(inner, 1f)
            drawCircle(
                Brush.radialGradient(
                    inner to Color.Transparent,
                    peak to Color.White.copy(alpha = light),
                    1f to Color.Transparent,
                    center = middle,
                    radius = outer,
                ),
                radius = outer,
                center = middle,
            )
        }
    }
}
