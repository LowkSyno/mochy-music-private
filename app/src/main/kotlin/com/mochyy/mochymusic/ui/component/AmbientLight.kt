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
import com.mochyy.mochymusic.constants.AmbientLightKey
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
    val song by connection.mediaMetadata.collectAsState()
    val art = song?.thumbnailUrl
    var picked by remember { mutableStateOf(Color.Transparent) }
    LaunchedEffect(art) {
        if (art == null) {
            picked = Color.Transparent
            return@LaunchedEffect
        }
        picked = withContext(Dispatchers.IO) {
            runCatching {
                val result = context.imageLoader.execute(
                    ImageRequest.Builder(context).data(art).size(64, 64).allowHardware(false).build(),
                )
                result.image?.toBitmap()?.extractThemeColor()?.let(::lightOf)
            }.getOrNull()
        } ?: Color.Transparent
    }
    val glow by animateColorAsState(picked, tween(1200), label = "ambientLight")
    Spacer(
        modifier
            .fillMaxSize()
            // a layer of its own, so the pages scrolling under it never make it record its drawing again
            .graphicsLayer()
            .drawWithCache {
                // the two gradients are built once per colour, not on every frame the app draws
                val c = glow
                if (c.alpha < 0.01f) return@drawWithCache onDrawBehind { }
                // up from the player bar: the strongest part, where the music "is"
                val rise = Brush.radialGradient(
                    0f to c.copy(alpha = c.alpha * 0.34f),
                    0.55f to c.copy(alpha = c.alpha * 0.1f),
                    1f to Color.Transparent,
                    center = Offset(size.width / 2f, size.height + 60.dp.toPx()),
                    radius = size.width * 1.05f,
                )
                // a fainter wash at the top corner, so the light reads as filling the room
                val wash = Brush.radialGradient(
                    0f to c.copy(alpha = c.alpha * 0.16f),
                    1f to Color.Transparent,
                    center = Offset(size.width * 0.1f, -40.dp.toPx()),
                    radius = size.width * 0.9f,
                )
                onDrawBehind {
                    drawRect(brush = rise, blendMode = BlendMode.Screen)
                    drawRect(brush = wash, blendMode = BlendMode.Screen)
                }
            },
    )
}

// a cover's colour made into light: full saturation kept, lifted to a glowing brightness so dark covers still give off some
private fun lightOf(color: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    hsl[1] = (hsl[1] * 1.15f).coerceIn(0.35f, 1f)
    hsl[2] = hsl[2].coerceIn(0.5f, 0.65f)
    return Color(ColorUtils.HSLToColor(hsl))
}
