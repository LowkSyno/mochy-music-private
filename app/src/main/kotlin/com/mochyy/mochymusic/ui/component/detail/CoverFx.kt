// CoverFx.kt
// the ReEditor's artwork effects on an album page's artwork band: where the picture sits, its light, colours and blur, a
// tint, a vignette and film grain over it, and a slow drift that zooms and pans it like a camera on a stand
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
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.CompositingStrategy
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
    /** the artwork's own light and colours, all 0 untouched (-1 to 1; the blur 0 to 1) */
    val light: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val warmth: Float = 0f,
    val blur: Float = 0f,
    /** two colours in place of the artwork's own: one for its dark parts, one for its bright ones */
    val duoDark: Color? = null,
    val duoLight: Color? = null,
    /** zoomed in, and moved by a part of its frame (-0.5 to 0.5) */
    val zoom: Float = 1f,
    val x: Float = 0f,
    val y: Float = 0f,
    val air: CoverAir = CoverAir.NONE,
    val airAmount: Float = 0.5f,
    /** cut to a shape, on a soft copy of itself */
    val shape: ArtShape = ArtShape.FULL,
    val shapeSize: Float = 1f,
    /** left and right swapped */
    val flip: Boolean = false,
) {
    val duo: Boolean get() = duoDark != null && duoLight != null
    private val recoloured: Boolean get() = duo || light != 0f || contrast != 0f || saturation != 0f || warmth != 0f
    val graded: Boolean get() = recoloured || blur > 0.01f
    val placed: Boolean get() = zoom > 1f || x != 0f || y != 0f || flip
    val none: Boolean
        get() = vignette <= 0.01f && grain <= 0.01f && (tint == null || tintAmount <= 0.01f) && !drift && !graded && !placed && air == CoverAir.NONE && shape == ArtShape.FULL

    /** light, contrast, colour, warmth and the two colours as one matrix, null when they're all untouched */
    fun matrix(): FloatArray? {
        if (!recoloured) return null
        val m = android.graphics.ColorMatrix()
        m.setSaturation(if (duo) 0f else 1f + saturation)
        val c = 1f + contrast * 0.6f + if (duo) 0.2f else 0f
        val o = 127.5f * (1f - c) + light * 0.35f * 255f
        m.postConcat(android.graphics.ColorMatrix(floatArrayOf(c, 0f, 0f, 0f, o, 0f, c, 0f, 0f, o, 0f, 0f, c, 0f, o, 0f, 0f, 0f, 1f, 0f)))
        val w = warmth
        val r = if (w >= 0f) 1f else 1f + 0.34f * w
        val g = if (w >= 0f) 1f - 0.1f * w else 1f + 0.08f * w
        val b = if (w >= 0f) 1f - 0.36f * w else 1f
        m.postConcat(android.graphics.ColorMatrix(floatArrayOf(r, 0f, 0f, 0f, 0f, 0f, g, 0f, 0f, 0f, 0f, 0f, b, 0f, 0f, 0f, 0f, 0f, 1f, 0f)))
        val dark = duoDark
        val bright = duoLight
        if (dark != null && bright != null) {
            fun row(lo: Float, hi: Float) = floatArrayOf((hi - lo) / 3f, (hi - lo) / 3f, (hi - lo) / 3f, 0f, lo * 255f)
            m.postConcat(
                android.graphics.ColorMatrix(
                    row(dark.red, bright.red) + row(dark.green, bright.green) + row(dark.blue, bright.blue) + floatArrayOf(0f, 0f, 0f, 1f, 0f),
                ),
            )
        }
        return m.array
    }
}

/** the artwork's own light, colours and blur; the blur needs android 12, older phones skip it */
fun Modifier.coverGrade(fx: CoverFx?): Modifier {
    if (fx == null || !fx.graded) return this
    val filter = fx.matrix()?.let { ColorFilter.colorMatrix(ColorMatrix(it)) }
    return this
        .then(
            if (filter == null) Modifier else Modifier.graphicsLayer {
                compositingStrategy = CompositingStrategy.Offscreen
                colorFilter = filter
            },
        )
        .then(
            if (fx.blur <= 0.01f) Modifier else Modifier.graphicsLayer {
                renderEffect = com.mochyy.mochymusic.ui.component.BlurEffectCache.get(fx.blur * 28f * density, android.graphics.Shader.TileMode.CLAMP)
                val zoom = 1f + fx.blur * 0.16f
                scaleX = zoom
                scaleY = zoom
            },
        )
}

/** moves and zooms the artwork in its frame. it zooms in by itself as far as a move needs, so an edge never shows */
fun Modifier.coverPlace(fx: CoverFx?): Modifier {
    if (fx == null || !fx.placed) return this
    val zoom = maxOf(fx.zoom, 1f + 2f * maxOf(kotlin.math.abs(fx.x), kotlin.math.abs(fx.y)))
    return graphicsLayer {
        scaleX = if (fx.flip) -zoom else zoom
        scaleY = zoom
        translationX = fx.x * size.width
        translationY = fx.y * size.height
    }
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
