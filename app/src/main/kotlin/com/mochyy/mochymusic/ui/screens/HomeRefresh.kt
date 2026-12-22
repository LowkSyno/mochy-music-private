// HomeRefresh.kt
// pulling home down makes it all again. the mark for it is our own: a ring round the mark that closes as you pull, spins
// while home is made again, and ends on a tick
package com.mochyy.mochymusic.ui.screens

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.pulltorefresh.PullToRefreshState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.utils.stableSystemBars
import com.mochyy.mochymusic.viewmodels.HomePull

/** how far down home has to come before letting go refreshes it */
internal val HomePullDistance = 96.dp

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun HomeRefreshMark(state: PullToRefreshState, pull: HomePull, modifier: Modifier = Modifier) {
    val haptics = LocalMochyHaptics.current
    LaunchedEffect(pull) {
        when (pull) {
            HomePull.Done -> haptics.play(HapticCue.CONFIRM)
            HomePull.Failed -> {
                haptics.play(HapticCue.REJECT)
                TopToaster.show("Couldn't refresh, check your connection", iconRes = R.drawable.offline)
            }
            else -> Unit
        }
    }
    // a tick under the finger the moment it's far enough to let go
    val ready by remember(state) { derivedStateOf { state.distanceFraction >= 1f } }
    LaunchedEffect(ready) { if (ready && pull == HomePull.Idle) haptics.play(HapticCue.TICK) }

    val busy = pull == HomePull.Busy
    val done = pull == HomePull.Done
    // held on its own: the pull itself lets go as soon as the finger does
    val held by animateFloatAsState(if (busy || done) 1f else 0f, spring(dampingRatio = 0.75f, stiffness = 380f), label = "refreshHeld")
    val tick by animateFloatAsState(if (done) 1f else 0f, spring(dampingRatio = 0.55f, stiffness = 420f), label = "refreshTick")
    val turn = remember { Animatable(0f) }
    LaunchedEffect(busy) {
        if (!busy) return@LaunchedEffect
        turn.snapTo(0f)
        turn.animateTo(360f, infiniteRepeatable(tween(800, easing = LinearEasing)))
    }
    fun part() = if (pull == HomePull.Idle) state.distanceFraction.coerceIn(0f, 1f) else 0f
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .padding(top = WindowInsets.stableSystemBars.asPaddingValues().calculateTopPadding() + 12.dp)
            .graphicsLayer {
                val shown = maxOf(part(), held)
                alpha = (shown * 1.6f).coerceIn(0f, 1f)
                val s = 0.6f + 0.4f * shown + tick * 0.06f
                scaleX = s
                scaleY = s
                translationY = (1f - shown.coerceAtMost(1f)) * -24.dp.toPx()
            }
            .size(50.dp)
            .background(Color.Black.copy(alpha = 0.62f), CircleShape)
            .drawBehind {
                val stroke = Stroke(3.dp.toPx(), cap = StrokeCap.Round)
                val inset = 6.dp.toPx()
                val ring = Size(size.width - inset * 2, size.height - inset * 2)
                val at = Offset(inset, inset)
                drawArc(Color.White.copy(alpha = 0.2f), 0f, 360f, false, at, ring, style = stroke)
                val sweep = when {
                    done -> 360f
                    busy -> 100f
                    else -> part() * 360f
                }
                if (sweep > 0f) drawArc(Color.White, -90f + if (busy) turn.value else 0f, sweep, false, at, ring, style = stroke)
            },
    ) {
        Icon(
            painterResource(R.drawable.ic_mochy_mark),
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier
                .size(18.dp)
                .graphicsLayer {
                    alpha = 1f - tick.coerceIn(0f, 1f)
                    rotationZ = if (busy) 0f else part() * 180f - 180f
                },
        )
        Icon(
            painterResource(R.drawable.check),
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(22.dp).graphicsLayer {
                alpha = tick.coerceIn(0f, 1f)
                scaleX = tick
                scaleY = tick
            },
        )
    }
}
