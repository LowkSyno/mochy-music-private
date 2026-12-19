// ReGlyph.kt
// Re:Play's drawn icons in place of emoji: a material symbol in a colour or a gradient, with an optional little life of
// its own (a flame that flickers, a crown that bobs), and an icon-plus-text pair for the places a line used to end in an emoji

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** how a glyph moves on its own, kept small so a screen full of them stays calm */
enum class GlyphMotion { None, Flicker, Bob, Pulse }

@Composable
fun ReGlyph(
    icon: ImageVector,
    modifier: Modifier = Modifier,
    size: Dp = 20.dp,
    tint: Color = Color.White,
    colors: List<Color>? = null,
    motion: GlyphMotion = GlyphMotion.None,
) {
    val live = if (motion != GlyphMotion.None) {
        val t = rememberInfiniteTransition(label = "glyph")
        t.animateFloat(0f, 1f, infiniteRepeatable(tween(if (motion == GlyphMotion.Flicker) 520 else 1400, easing = LinearEasing), RepeatMode.Reverse), label = "glyphT")
    } else null
    val v by (live ?: androidx.compose.runtime.remember { androidx.compose.runtime.mutableFloatStateOf(0f) })
    Icon(
        imageVector = icon,
        contentDescription = null,
        tint = if (colors != null) Color.White else tint,
        modifier = modifier
            .size(size)
            .graphicsLayer {
                when (motion) {
                    GlyphMotion.Flicker -> {
                        // a flame stretching up and leaning a touch, from its base
                        transformOrigin = TransformOrigin(0.5f, 1f)
                        scaleY = 0.92f + 0.14f * v
                        scaleX = 1.04f - 0.06f * v
                        rotationZ = -4f + 8f * v
                    }
                    GlyphMotion.Bob -> translationY = -2.dp.toPx() * v
                    GlyphMotion.Pulse -> {
                        scaleX = 0.94f + 0.1f * v
                        scaleY = 0.94f + 0.1f * v
                    }
                    GlyphMotion.None -> Unit
                }
                if (colors != null) compositingStrategy = CompositingStrategy.Offscreen
            }
            .then(
                if (colors != null) {
                    Modifier.drawWithCache {
                        val brush = Brush.linearGradient(colors, start = androidx.compose.ui.geometry.Offset(0f, this.size.height), end = androidx.compose.ui.geometry.Offset(this.size.width, 0f))
                        onDrawWithContent {
                            drawContent()
                            drawRect(brush, blendMode = BlendMode.SrcIn)
                        }
                    }
                } else {
                    Modifier
                },
            ),
    )
}

/** a short line led by a glyph, the way "🔥 3 in a row" used to read */
@Composable
fun GlyphText(
    icon: ImageVector,
    text: String,
    style: TextStyle,
    modifier: Modifier = Modifier,
    tint: Color = style.color.takeOrElseWhite(),
    colors: List<Color>? = null,
    motion: GlyphMotion = GlyphMotion.None,
    iconSize: Dp = (style.fontSize.value * 1.15f).dp,
    trailing: Boolean = false,
) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = modifier) {
        if (!trailing) {
            ReGlyph(icon, size = iconSize, tint = tint, colors = colors, motion = motion)
            Spacer(Modifier.width(5.dp))
        }
        Text(text, style = style, maxLines = 1)
        if (trailing) {
            Spacer(Modifier.width(6.dp))
            ReGlyph(icon, size = iconSize, tint = tint, colors = colors, motion = motion)
        }
    }
}

private fun Color.takeOrElseWhite(): Color = if (this == Color.Unspecified) Color.White else this

/** the warm flame colours a streak wears */
val FlameColors = listOf(Color(0xFFFF3D00), Color(0xFFFF9100), Color(0xFFFFD54F))
/** the gold a crown or a trophy wears */
val GoldColors = listOf(Color(0xFFFFB300), Color(0xFFFFE082))
