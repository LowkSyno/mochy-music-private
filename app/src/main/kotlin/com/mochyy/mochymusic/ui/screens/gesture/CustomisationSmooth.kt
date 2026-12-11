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
import androidx.compose.runtime.setValue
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

// a little screen with the light coming up from its bar, cycling slowly through a few song colours
@Composable
internal fun AmbientLightPreview(on: Boolean) {
    val colors = remember { listOf(Color(0xFFFF5DA2), Color(0xFF2EE6D6), Color(0xFFFFB13B), Color(0xFF7C5CFF)) }
    val onScreen = rememberOnScreen()
    val held = rememberPicturesHeld(onScreen)
    var index by remember { androidx.compose.runtime.mutableIntStateOf(0) }
    LaunchedEffect(held) {
        while (true) {
            snapshotFlow { held.value }.first { !it }
            delay(1_800)
            index = (index + 1) % colors.size
        }
    }
    val glow by androidx.compose.animation.animateColorAsState(if (on) colors[index] else Color.Transparent, tween(900), label = "ambientPreview")
    Box(Modifier.fillMaxSize().trackOnScreen(onScreen).damageBoundary()) {
        Canvas(Modifier.fillMaxSize().padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 30.dp)) {
            // three bones for rows of the page
            for (i in 0 until 3) {
                drawRoundRect(
                    color = Color.White.copy(alpha = 0.1f),
                    topLeft = Offset(0f, i * 14.dp.toPx()),
                    size = Size(size.width * (0.9f - i * 0.18f), 7.dp.toPx()),
                    cornerRadius = CornerRadius(3.5f.dp.toPx()),
                )
            }
            drawRect(
                brush = androidx.compose.ui.graphics.Brush.radialGradient(
                    0f to glow.copy(alpha = glow.alpha * 0.7f),
                    1f to Color.Transparent,
                    center = Offset(size.width / 2f, size.height + 6.dp.toPx()),
                    radius = size.width * 0.9f,
                ),
            )
            // the player bar
            drawRoundRect(
                color = Color.White.copy(alpha = 0.22f),
                topLeft = Offset(size.width * 0.08f, size.height - 14.dp.toPx()),
                size = Size(size.width * 0.84f, 12.dp.toPx()),
                cornerRadius = CornerRadius(6.dp.toPx()),
            )
        }
    }
}
