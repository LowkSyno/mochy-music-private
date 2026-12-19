// ImmersiveGlass.kt

package com.mochyy.mochymusic.ui.player.styles

import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RenderEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.ui.component.GlassState
import com.mochyy.mochymusic.ui.component.agslRenderEffect
import com.mochyy.mochymusic.ui.component.createAgslShader
import com.mochyy.mochymusic.ui.component.drawGlassNode
import com.mochyy.mochymusic.ui.component.glassNodeHasContent
import com.mochyy.mochymusic.ui.component.setAgslUniform

// the immersive player's liquid glass, in three layers from the back:
//   1. what's really behind the button (the cover, the music video), blurred live: android 12 and up
//   2. that blur bent like a lens near the edges, with a faint rainbow split at the rim: android 13 and up, a small gpu shader
//   3. a light fill, a shine in the top corner and a bright rim, which on their own are the glass for older phones,
//      for "disable blur" in settings, and for a module look that asks for no blur

/** how soft the picture through the glass is */
private const val GlassBlurPx = 28f
/** how far in from the edge the lens bends the picture */
private val BendDepth = 22.dp
/** how far the picture shifts at the very edge */
private val BendShift = 12.dp

/**
 * a glass surface behind [content]: put it where a background would go.
 * [glass] is the recorded picture behind the player (null for the lightweight glass); [corner] the shape's corner radius, for the lens
 */
@Composable
internal fun LiquidGlass(
    glass: GlassState?,
    shape: Shape,
    corner: Dp,
    strength: Float,
    modifier: Modifier = Modifier,
    /** how soft the picture through the glass is; the bars use less so colours read through like apple's */
    blurPx: Float = GlassBlurPx,
    content: @Composable BoxScope.() -> Unit,
) {
    val real = glass != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
    // like apple's glass, the light on the rim moves as the phone tips; smooth mode keeps it still and the sensor off
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    val light: () -> Offset = if (smooth) {
        { RestingLight }
    } else {
        val tilt = com.mochyy.mochymusic.ui.component.rememberDeviceTilt()
        // in half degree steps: a phone in the hand jitters all the time, and redrawing the bars for every hundredth of a degree kept the screen busy for nothing
        val quantized by remember(tilt) {
            androidx.compose.runtime.derivedStateOf {
                val ry = kotlin.math.round(tilt.rotationY * 2f) / 2f
                val rx = kotlin.math.round(tilt.rotationX * 2f) / 2f
                val x = RestingLight.x + ry / 14f * 0.9f
                val y = RestingLight.y + rx / 14f * 0.7f
                val len = kotlin.math.sqrt(x * x + y * y).coerceAtLeast(0.001f)
                Offset(x / len, y / len)
            }
        }
        remember(tilt) { { quantized } }
    }
    Box(modifier, propagateMinConstraints = false) {
        if (real && glass != null) RealGlassBackdrop(glass, shape, corner, blurPx)
        Box(
            Modifier
                .matchParentSize()
                .glassSheen(shape, strength, overBlur = real, light = light),
        )
        content()
    }
}

// where the light comes from with the phone held still: up and a little to the left, as a direction
private val RestingLight = Offset(-0.45f, -0.89f)

/** the blurred, bent picture of what's behind, cut to the glass's shape */
@Composable
private fun BoxScope.RealGlassBackdrop(glass: GlassState, shape: Shape, corner: Dp, blurPx: Float) {
    var position by remember { mutableStateOf(Offset.Zero) }
    val effects = remember { GlassEffects() }
    Box(
        Modifier
            .matchParentSize()
            .onGloballyPositioned { position = it.positionInWindow() }
            .graphicsLayer {
                this.shape = shape
                clip = true
                renderEffect = effects.forSize(size.width, size.height, corner.toPx(), BendDepth.toPx(), BendShift.toPx(), blurPx)
            }
            .drawBehind {
                val node = glass.renderNode ?: return@drawBehind
                if (!glassNodeHasContent(node)) return@drawBehind
                // the player's picture, moved so the part right under this glass lines up with it
                translate(left = glass.rootPosition.x - position.x, top = glass.rootPosition.y - position.y) {
                    drawIntoCanvas { it.nativeCanvas.drawGlassNode(node) }
                }
            },
    )
}

/** builds the blur and lens once per size, not every frame */
private class GlassEffects {
    private var key = Long.MIN_VALUE
    private var effect: RenderEffect? = null

    fun forSize(width: Float, height: Float, corner: Float, depth: Float, shift: Float, blur: Float): RenderEffect? {
        if (width <= 0f || height <= 0f || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        val newKey = ((width.toLong() shl 32) or height.toLong()) xor (blur.toLong() shl 56)
        if (newKey != key) {
            key = newKey
            effect = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                // a gpu that won't build the lens still gets the blur, never a crash
                runCatching { lensOverBlur(width, height, corner, depth, shift, blur) }.getOrElse { blurOnly(blur) }
            } else {
                blurOnly(blur)
            }
        }
        return effect
    }
}

@RequiresApi(Build.VERSION_CODES.S)
private fun blurOnly(blur: Float): RenderEffect =
    android.graphics.RenderEffect.createBlurEffect(blur, blur, android.graphics.Shader.TileMode.CLAMP)
        .asComposeRenderEffect()

@RequiresApi(Build.VERSION_CODES.TIRAMISU)
private fun lensOverBlur(width: Float, height: Float, corner: Float, depth: Float, shift: Float, blurPx: Float): RenderEffect {
    val shader = createAgslShader(LensShader)
    shader.setAgslUniform("size", width, height)
    shader.setAgslUniform("corner", corner.coerceAtMost(minOf(width, height) / 2f))
    shader.setAgslUniform("depth", depth)
    shader.setAgslUniform("shift", shift)
    val blur = android.graphics.RenderEffect.createBlurEffect(blurPx, blurPx, android.graphics.Shader.TileMode.CLAMP)
    // the blur runs first, then the lens bends the blurred picture
    return android.graphics.RenderEffect.createChainEffect(agslRenderEffect(shader, "content"), blur).asComposeRenderEffect()
}

/**
 * the lens: near the rim each point shows the picture from a little further in, like light bending through the curved edge
 * of a drop of glass, and red, green and blue bend by slightly different amounts for a faint rainbow at the very edge
 */
private const val LensShader = """
uniform shader content;
uniform float2 size;
uniform float corner;
uniform float depth;
uniform float shift;

// how far a point is outside a rounded box centred on 0 (negative inside)
float roundBox(float2 p, float2 hs, float r) {
    float2 q = abs(p) - hs + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// apple's glass makes what's behind a touch more colourful and a touch brighter, so it reads as glass and not a grey film
float3 vibrant(float3 c, float boost) {
    float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
    return clamp(mix(float3(luma), c, 1.0 + boost) * 1.03, 0.0, 1.0);
}

half4 main(float2 coord) {
    float2 hs = size * 0.5;
    float2 p = coord - hs;
    float d = roundBox(p, hs, corner);
    // 0 right at the rim, 1 once [depth] in
    float t = clamp(-d / depth, 0.0, 1.0);
    // the rim is a rounded bevel, like the curved edge of a glass drop: flat in the middle, bending harder and harder
    // toward the very edge, so the picture is squeezed into the rim instead of sliding over evenly
    float u = 1.0 - t;
    float bend = 1.0 - sqrt(max(1.0 - u * u, 0.0));
    if (bend <= 0.0001) {
        half4 inner = content.eval(coord);
        return half4(half3(vibrant(float3(inner.rgb), 0.22)), inner.a);
    }
    // the way out of the shape at this point
    float e = 1.0;
    float2 n = float2(
        roundBox(p + float2(e, 0.0), hs, corner) - roundBox(p - float2(e, 0.0), hs, corner),
        roundBox(p + float2(0.0, e), hs, corner) - roundBox(p - float2(0.0, e), hs, corner)
    );
    float len = length(n);
    n = len > 0.0001 ? n / len : float2(0.0);
    float2 offset = -n * bend * shift;
    // red, green and blue bend by slightly different amounts, only right at the rim, for a thin rainbow edge
    float split = 0.1 * bend;
    half4 g = content.eval(coord + offset);
    half4 r = content.eval(coord + offset * (1.0 + split));
    half4 b = content.eval(coord + offset * (1.0 - split));
    float3 c = vibrant(float3(r.r, g.g, b.b), 0.22 + 0.12 * bend);
    // the bevel gathers light, a soft glow along the inner edge
    c = clamp(c + float3(0.07 * bend * bend), 0.0, 1.0);
    return half4(half3(c), g.a);
}
"""

/**
 * the light on the glass, the way apple draws it: a see-through fill that's brighter toward the light, a soft shine where the
 * light lands, a faint shade on the far side for depth, and a rim that's brightest facing the light with a weaker catch on the
 * opposite edge. [light] is the direction the light comes from (a unit vector, y down), read while drawing so a tilt only redraws.
 * over a real blur the fill is lighter, since the blur already reads as glass
 */
private fun Modifier.glassSheen(shape: Shape, strength: Float, overBlur: Boolean, light: () -> Offset): Modifier {
    val fill = if (overBlur) 0.55f else 1f
    return this
        .clip(shape)
        .drawBehind {
            val l = light()
            val c = Offset(size.width / 2f, size.height / 2f)
            val reach = size.maxDimension / 2f
            val toward = c + Offset(l.x * reach, l.y * size.height / 2f)
            val away = c - Offset(l.x * reach, l.y * size.height / 2f)
            drawRect(
                Brush.linearGradient(
                    0f to Color.White.copy(alpha = (0.20f * strength + 0.06f) * fill),
                    1f to Color.White.copy(alpha = (0.05f * strength + 0.03f) * fill),
                    start = toward,
                    end = away,
                )
            )
            // where the light lands
            drawRect(
                Brush.radialGradient(
                    colors = listOf(Color.White.copy(alpha = 0.22f * strength), Color.Transparent),
                    center = Offset(size.width * (0.5f + l.x * 0.32f), size.height * (0.5f + l.y * 0.45f)),
                    radius = size.maxDimension * 0.6f,
                )
            )
            // a little shade on the far side, what makes it read as a thick piece of glass rather than a sticker
            drawRect(
                Brush.linearGradient(
                    0f to Color.Transparent,
                    0.7f to Color.Transparent,
                    1f to Color.Black.copy(alpha = 0.10f * strength),
                    start = toward,
                    end = away,
                )
            )
            // the rim: twice the width since the clip keeps only the inside half
            val outline = shape.createOutline(size, layoutDirection, this)
            drawOutline(
                outline = outline,
                brush = Brush.linearGradient(
                    0f to Color.White.copy(alpha = 0.62f),
                    0.45f to Color.White.copy(alpha = 0.12f),
                    0.6f to Color.White.copy(alpha = 0.10f),
                    1f to Color.White.copy(alpha = 0.34f),
                    start = toward,
                    end = away,
                ),
                style = androidx.compose.ui.graphics.drawscope.Stroke(width = 2.dp.toPx()),
            )
            // a second, fainter line just inside the rim, lit from the other side: the back face of the glass,
            // what makes the edge look thick like a real slab instead of a drawn outline
            val inset = 2.5.dp.toPx()
            if (size.width > inset * 4f && size.height > inset * 4f) {
                val inner = shape.createOutline(
                    androidx.compose.ui.geometry.Size(size.width - inset * 2f, size.height - inset * 2f),
                    layoutDirection,
                    this,
                )
                translate(left = inset, top = inset) {
                    drawOutline(
                        outline = inner,
                        brush = Brush.linearGradient(
                            0f to Color.White.copy(alpha = 0.04f),
                            0.6f to Color.Transparent,
                            1f to Color.White.copy(alpha = 0.16f * strength + 0.04f),
                            start = toward,
                            end = away,
                        ),
                        style = androidx.compose.ui.graphics.drawscope.Stroke(width = 1.dp.toPx()),
                    )
                }
            }
        }
}
