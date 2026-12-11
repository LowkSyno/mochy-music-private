// CustomisationSmooth.kt

package com.mochyy.mochymusic.ui.screens.gesture

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen
import com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlin.random.Random

private const val FrameBars = 11

// frame times scrolling by like a profiler: even and low in smooth mode, jumpy with spikes over the line without it
@Composable
internal fun SmoothPreview(smooth: Boolean) {
    val onScreen = rememberOnScreen()
    val held = rememberPicturesHeld(onScreen)
    val bars = remember { mutableStateListOf<Float>().apply { repeat(FrameBars) { add(0.3f) } } }
    val calm by animateFloatAsState(if (smooth) 1f else 0f, tween(450), label = "smoothCalm")
    LaunchedEffect(held, smooth) {
        while (true) {
            snapshotFlow { held.value }.first { !it }
            val next = if (smooth) 0.26f + Random.nextFloat() * 0.08f
            else if (Random.nextFloat() < 0.28f) 0.78f + Random.nextFloat() * 0.2f
            else 0.3f + Random.nextFloat() * 0.3f
            bars.removeAt(0)
            bars.add(next)
            delay(170)
        }
    }
    Box(Modifier.fillMaxSize().trackOnScreen(onScreen).damageBoundary()) {
        Canvas(Modifier.fillMaxSize().padding(start = 12.dp, end = 12.dp, top = 14.dp, bottom = 34.dp)) {
            val gap = 4.dp.toPx()
            val w = (size.width - gap * (FrameBars - 1)) / FrameBars
            // the frame budget, anything over it is a dropped frame
            val budgetY = size.height * (1f - 0.62f)
            drawLine(
                color = Color.White.copy(alpha = 0.22f),
                start = Offset(0f, budgetY),
                end = Offset(size.width, budgetY),
                strokeWidth = 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())),
            )
            bars.forEachIndexed { i, h ->
                val height = size.height * h
                val over = h > 0.62f
                val color = when {
                    over -> Color(0xFFEE5A52).copy(alpha = 0.9f - 0.3f * calm)
                    else -> Color.White.copy(alpha = 0.55f + 0.35f * calm)
                }
                drawRoundRect(
                    color = color,
                    topLeft = Offset(i * (w + gap), size.height - height),
                    size = Size(w, height),
                    cornerRadius = CornerRadius(w / 2f),
                )
            }
        }
    }
}
