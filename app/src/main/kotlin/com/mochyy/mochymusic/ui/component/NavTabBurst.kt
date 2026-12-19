// the nav bar's tap animation: when a tab lights up its icon pops and fills with that tab's own colour, and a dotted
// glow spreads out around it like a halftone print, then everything settles back to white. it only runs for the
// moment after a tap, so the bar sits completely still the rest of the time. in smooth mode only the colour fill plays

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.ui.screens.Screens
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.sin
import kotlin.math.sqrt

/** each tab's own colour for its tap */
internal fun burstColorOf(screen: Screens): Color = when (screen) {
    Screens.Home -> Color(0xFF9B8CFF)
    Screens.Search -> Color(0xFF3AC8FF)
    Screens.Library -> Color(0xFFFF5C8A)
    Screens.Friends -> Color(0xFFFFC94D)
    Screens.Settings -> Color(0xFF2EE59D)
    else -> Color.White
}

/** how far through its tap animation a tab is: 0 resting, running up to 1 just after it lights up */
@Stable
internal class NavBurst(val progress: Animatable<Float, *>, val smooth: Boolean) {
    val value: Float get() = progress.value
    val running: Boolean get() = progress.value in 0.0001f..0.9999f
}

/** plays once each time [selected] turns on, never for the tab that's already on when the bar first shows */
@Composable
internal fun rememberNavBurst(selected: Boolean): NavBurst {
    val (smooth) = rememberPreference(SmoothModeKey, false)
    val progress = remember { Animatable(1f) }
    val wasSelected = remember { booleanArrayOf(selected) }
    LaunchedEffect(selected) {
        val turnedOn = selected && !wasSelected[0]
        wasSelected[0] = selected
        if (turnedOn) {
            progress.snapTo(0f)
            progress.animateTo(1f, tween(if (smooth) 450 else 950, easing = LinearEasing))
        } else if (!selected) {
            // sliding across the bar lights tabs on the way past: they stop at once, only the one you land on plays
            progress.snapTo(1f)
        }
    }
    return remember(progress, smooth) { NavBurst(progress, smooth) }
}

/** the icon's colour through the tap: straight to the tab's colour, held, then easing back to white */
internal fun burstTint(burst: NavBurst, color: Color): Color {
    if (!burst.running) return Color.White
    val t = burst.value
    val amount = when {
        t < 0.1f -> t / 0.1f
        t < 0.55f -> 1f
        else -> 1f - FastOutSlowInEasing.transform((t - 0.55f) / 0.45f)
    }
    return lerp(Color.White, color, amount)
}

/** the pop: up past full size and back, with a small wobble */
internal fun burstScale(burst: NavBurst): Float {
    if (!burst.running) return 1f
    val t = burst.value
    return 1f + 0.28f * sin((t * 3.6f).coerceAtMost(Math.PI.toFloat())) * (1f - t)
}

/** the dotted glow behind the icon: a halftone grid whose dots swell as a ring passes over them, then fade */
internal fun Modifier.navBurstGlow(burst: NavBurst, color: Color): Modifier = drawBehind {
    if (!burst.running || burst.smooth) return@drawBehind
    val t = burst.value
    val step = 3.4.dp.toPx()
    val maxDot = 1.25.dp.toPx()
    val reach = 34.dp.toPx()
    // the ring's front moves out fast, then slows
    val front = reach * FastOutSlowInEasing.transform((t / 0.7f).coerceAtMost(1f))
    val fade = if (t < 0.6f) 1f else 1f - (t - 0.6f) / 0.4f
    val c = Offset(size.width / 2f, size.height / 2f)
    val cells = (reach / step).toInt() + 1
    for (iy in -cells..cells) {
        for (ix in -cells..cells) {
            val dx = ix * step
            val dy = iy * step
            val d = sqrt(dx * dx + dy * dy)
            if (d > front || d > reach) continue
            // dots near the icon stay full, the ones out at the ring's edge are small, like a halftone
            val falloff = 1f - d / reach
            val edge = ((front - d) / (step * 3f)).coerceIn(0f, 1f)
            val r = maxDot * falloff * (0.45f + 0.55f * edge)
            if (r < 0.25f) continue
            drawCircle(color.copy(alpha = (0.85f * falloff * fade).coerceIn(0f, 1f)), r, Offset(c.x + dx, c.y + dy))
        }
    }
    // a soft core so the fill reads as glowing
    drawCircle(color.copy(alpha = 0.14f * fade * (1f - t)), 13.dp.toPx(), c)
}
