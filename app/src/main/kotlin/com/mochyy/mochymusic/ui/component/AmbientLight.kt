// AmbientLight.kt

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.graphics.ColorUtils
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.constants.AmbientLightBreatheKey
import com.mochyy.mochymusic.constants.AmbientLightDimPausedKey
import com.mochyy.mochymusic.constants.AmbientLightKey
import com.mochyy.mochymusic.constants.AmbientLightStrengthKey
import androidx.compose.animation.core.animateFloat
import com.mochyy.mochymusic.ui.theme.extractThemeColor
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Ambient light: the playing song's colour glowing up from behind the player bar and faintly from the top,
 * over every page, the way a room takes on the light of a screen. It's one still gradient that only
 * changes (with a slow fade) when the song does, so it costs nothing per frame.
 */
@Composable
fun AmbientLight(modifier: Modifier = Modifier) {
    val (on) = rememberPreference(AmbientLightKey, defaultValue = true)
    if (!on) return
    val connection = LocalPlayerConnection.current ?: return
    val context = LocalContext.current
    val (strength) = rememberPreference(AmbientLightStrengthKey, defaultValue = 1f)
    val (breathe) = rememberPreference(AmbientLightBreatheKey, defaultValue = true)
    val (dimPaused) = rememberPreference(AmbientLightDimPausedKey, defaultValue = true)
    val song by connection.mediaMetadata.collectAsState()
    val playing by connection.isPlaying.collectAsState()
    val art = song?.thumbnailUrl
    // an album dressed up in the reeditor lights the room in its own colours
    val looks by com.mochyy.mochymusic.ui.screens.album.AlbumLooks.all.collectAsState()
    val look = song?.album?.id?.let { looks[it] }
    var picked by remember { mutableStateOf(AmbientPair.None) }
    LaunchedEffect(art) {
        if (art == null) {
            picked = AmbientPair.None
            return@LaunchedEffect
        }
        picked = withContext(Dispatchers.IO) {
            runCatching {
                val result = context.imageLoader.execute(
                    ImageRequest.Builder(context).data(art).size(64, 64).allowHardware(false).build(),
                )
                result.image?.toBitmap()?.let { bitmap ->
                    val main = bitmap.extractThemeColor()
                    // a second colour for the top wash: the cover's other strong swatch, when it has one far enough away
                    val palette = androidx.palette.graphics.Palette.from(bitmap).maximumColorCount(12).generate()
                    val second = listOfNotNull(palette.vibrantSwatch, palette.lightVibrantSwatch, palette.darkVibrantSwatch, palette.mutedSwatch)
                        .map { Color(it.rgb) }
                        .firstOrNull { hueGap(it, main) > 28f }
                    AmbientPair(lightOf(main), lightOf(second ?: main))
                }
            }.getOrNull()
        } ?: AmbientPair.None
    }
    val lookRise = look?.tertiary?.let { lightOf(Color(it)) }
    val lookWash = (look?.primary ?: look?.lyrics)?.let { lightOf(Color(it)) }
    val rise by animateColorAsState(lookRise ?: picked.rise, tween(1200), label = "ambientRise")
    val washColor by animateColorAsState(lookWash ?: picked.wash, tween(1400), label = "ambientWash")
    // paused, the light settles down to a glow; playing, it comes back up
    val level by androidx.compose.animation.core.animateFloatAsState(
        if (dimPaused && !playing) 0.45f else 1f, tween(900), label = "ambientLevel",
    )
    val breathing = breathe && playing
    // only ticks while it breathes, so a paused or still light asks for no frames at all
    val breath = if (breathing) {
        androidx.compose.animation.core.rememberInfiniteTransition(label = "ambientBreathe").animateFloat(
            initialValue = 0.82f,
            targetValue = 1f,
            animationSpec = androidx.compose.animation.core.infiniteRepeatable(
                tween(3800, easing = androidx.compose.animation.core.FastOutSlowInEasing),
                androidx.compose.animation.core.RepeatMode.Reverse,
            ),
            label = "ambientBreatheT",
        )
    } else {
        null
    }
    val gain = strength.coerceIn(0.4f, 1.8f)
    Spacer(
        modifier
            .fillMaxSize()
            // a layer of its own, so the pages scrolling under it never make it record its drawing again; the breathing
            // and the pause dim only change this layer's alpha, which doesn't redraw the gradients either
            .graphicsLayer {
                alpha = (level * (breath?.value ?: 1f)).coerceIn(0f, 1f)
            }
            .drawWithCache {
                // the two gradients are built once per colour, not on every frame the app draws
                val c = rise
                val w = washColor
                if (c.alpha < 0.01f && w.alpha < 0.01f) return@drawWithCache onDrawBehind { }
                // up from the player bar: the strongest part, where the music "is"
                val riseBrush = Brush.radialGradient(
                    0f to c.copy(alpha = (c.alpha * 0.34f * gain).coerceAtMost(0.7f)),
                    0.55f to c.copy(alpha = (c.alpha * 0.1f * gain).coerceAtMost(0.3f)),
                    1f to Color.Transparent,
                    center = Offset(size.width / 2f, size.height + 60.dp.toPx()),
                    radius = size.width * 1.05f,
                )
                // a fainter wash at the top corner in the cover's second colour, so the light reads as filling the room
                val wash = Brush.radialGradient(
                    0f to w.copy(alpha = (w.alpha * 0.16f * gain).coerceAtMost(0.4f)),
                    1f to Color.Transparent,
                    center = Offset(size.width * 0.1f, -40.dp.toPx()),
                    radius = size.width * 0.9f,
                )
                onDrawBehind {
                    drawRect(brush = riseBrush, blendMode = BlendMode.Screen)
                    drawRect(brush = wash, blendMode = BlendMode.Screen)
                }
            },
    )
}

private data class AmbientPair(val rise: Color, val wash: Color) {
    companion object {
        val None = AmbientPair(Color.Transparent, Color.Transparent)
    }
}

private fun hueGap(a: Color, b: Color): Float {
    val ha = FloatArray(3).also { ColorUtils.colorToHSL(a.toArgb(), it) }[0]
    val hb = FloatArray(3).also { ColorUtils.colorToHSL(b.toArgb(), it) }[0]
    val d = kotlin.math.abs(ha - hb) % 360f
    return if (d > 180f) 360f - d else d
}

// a cover's colour made into light: full saturation kept, lifted to a glowing brightness so dark covers still give off some
private fun lightOf(color: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    hsl[1] = (hsl[1] * 1.15f).coerceIn(0.35f, 1f)
    hsl[2] = hsl[2].coerceIn(0.5f, 0.65f)
    return Color(ColorUtils.HSLToColor(hsl))
}
