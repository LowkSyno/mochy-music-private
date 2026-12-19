// CoverFx.kt
// the ReEditor's artwork effects, drawn over an album page's artwork band: a tint, a vignette, film grain,
// and a slow drift that zooms and pans the picture like a camera on a stand
package com.mochyy.mochymusic.ui.component.detail

import android.os.Build
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer

data class CoverFx(
    /** how dark the corners go, 0 none */
    val vignette: Float = 0f,
    /** how strong the film grain is, 0 none */
    val grain: Float = 0f,
    /** a colour laid over the picture's colours, null none */
    val tint: Color? = null,
    val tintAmount: Float = 0f,
    /** a slow zoom and pan, round and round */
    val drift: Boolean = false,
) {
    val none: Boolean get() = vignette <= 0.01f && grain <= 0.01f && (tint == null || tintAmount <= 0.01f) && !drift
}

/** the tint, vignette and grain, drawn right over whatever the modifier holds */
fun Modifier.coverFxOverlay(fx: CoverFx?): Modifier {
    if (fx == null || fx.none) return this
    return drawWithContent {
        drawContent()
        val tint = fx.tint
        if (tint != null && fx.tintAmount > 0.01f) {
            // on android 10 and up the tint takes over the picture's colours and keeps its light and dark, older phones get a wash
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                drawRect(tint.copy(alpha = fx.tintAmount.coerceIn(0f, 1f)), blendMode = BlendMode.Color)
            } else {
                drawRect(tint.copy(alpha = fx.tintAmount.coerceIn(0f, 1f) * 0.5f))
            }
        }
        if (fx.vignette > 0.01f) {
            drawRect(
                Brush.radialGradient(
                    0f to Color.Transparent,
                    0.55f to Color.Transparent,
                    1f to Color.Black.copy(alpha = (0.9f * fx.vignette).coerceIn(0f, 0.9f)),
                    center = center,
                    radius = size.maxDimension * 0.72f,
                ),
            )
        }
        if (fx.grain > 0.01f) {
            drawRect(com.mochyy.mochymusic.ui.component.FrostGrainBrush, alpha = (0.32f * fx.grain).coerceIn(0f, 0.32f))
        }
    }
}

/** the slow drift; it only runs while [on], and smooth mode keeps the picture still */
@Composable
fun Modifier.coverDrift(on: Boolean): Modifier {
    if (!on) return this
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    if (smooth) return this
    val t = rememberInfiniteTransition(label = "coverDrift").animateFloat(
        0f, 1f, infiniteRepeatable(tween(18_000, easing = LinearEasing), RepeatMode.Reverse), label = "coverDriftT",
    )
    return graphicsLayer {
        val p = t.value
        val zoom = 1.06f + 0.08f * p
        scaleX = zoom
        scaleY = zoom
        translationX = (p - 0.5f) * size.width * 0.04f
        translationY = (0.5f - p) * size.height * 0.025f
    }
}
