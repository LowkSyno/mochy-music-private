// ReStickers.kt
// everything stuck on an album page's artwork: words, a symbol, or a picture. where one sits is a part of the artwork's
// width and height, so it's in the same place on every phone
package com.mochyy.mochymusic.ui.screens.album

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.BlurEffectCache
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import kotlinx.serialization.Serializable
import java.io.File
import java.util.UUID

@Serializable
enum class StickerKind { WORDS, SYMBOL, PICTURE }

/** how a picture sticker is cut: as it is, rounded, round, or printed on white paper like an instant photo */
@Serializable
enum class StickerCut(val label: String) { FREE("As it is"), SOFT("Rounded"), ROUND("Circle"), PRINT("Photo") }

/** how a sticker moves by itself */
@Serializable
enum class StickerMove(val label: String) { STILL("Still"), FLOAT("Float"), PULSE("Pulse"), SPIN("Spin"), WIGGLE("Wiggle") }

@Serializable
data class ReSticker(
    val id: String = UUID.randomUUID().toString(),
    val kind: StickerKind,
    /** the words, the symbol's name, or the picture's file */
    val value: String,
    val font: String? = null,
    val color: Int = -1,
    val x: Float = 0.5f,
    val y: Float = 0.4f,
    val scale: Float = 1f,
    val angle: Float = 0f,
    val glow: Boolean = false,
    val cut: StickerCut = StickerCut.FREE,
    val move: StickerMove = StickerMove.STILL,
    /** how solid it is, 0.1 to 1 */
    val clear: Float = 1f,
)

/** the symbols to stick on; a sticker keeps the name, so the drawing can get better later */
internal val ReSymbols: Map<String, Int> = linkedMapOf(
    "heart" to R.drawable.re_heart, "star" to R.drawable.re_star, "bolt" to R.drawable.re_bolt, "flame" to R.drawable.flame,
    "crown" to R.drawable.crown, "twinkle" to R.drawable.re_twinkle, "moon" to R.drawable.re_moon,
    "note" to R.drawable.music_note, "headphones" to R.drawable.re_headphones, "waves" to R.drawable.graphic_eq,
    "mic" to R.drawable.mic, "record" to R.drawable.album, "sun" to R.drawable.re_sun, "cloud" to R.drawable.cloud,
    "snow" to R.drawable.re_snow, "drop" to R.drawable.glass_drop, "leaf" to R.drawable.re_leaf, "flower" to R.drawable.re_flower,
    "paw" to R.drawable.re_paw, "eye" to R.drawable.re_eye, "smile" to R.drawable.re_smile,
    "forever" to R.drawable.re_forever, "quote" to R.drawable.re_quote, "burst" to R.drawable.re_burst, "gem" to R.drawable.re_gem,
    "globe" to R.drawable.globe, "thumb" to R.drawable.thumb_up_like, "dice" to R.drawable.dice,
)

/**
 * the stickers in a box the size of the artwork. [selected] gets a dashed line round it, and [measured] is told how big
 * each one is before it's scaled, so the editor knows what a finger landed on
 */
@Composable
internal fun ReStickers(
    stickers: List<ReSticker>,
    modifier: Modifier = Modifier,
    selected: String? = null,
    measured: ((String, IntSize) -> Unit)? = null,
) {
    // only runs when something on the page moves
    val clock = if (stickers.any { it.move != StickerMove.STILL }) com.mochyy.mochymusic.ui.component.detail.rememberDrawClock() else null
    Layout(
        modifier = modifier,
        content = {
            stickers.forEach { s ->
                key(s.id) {
                    Box(
                        Modifier
                            .then(if (measured == null) Modifier else Modifier.onSizeChanged { measured(s.id, it) })
                            .then(if (s.id != selected) Modifier else Modifier.pickedLine(s.scale))
                            .padding(8.dp),
                    ) { StickerFace(s) }
                }
            }
        },
    ) { measurables, constraints ->
        val w = constraints.maxWidth
        val h = constraints.maxHeight
        val placeables = measurables.map { it.measure(Constraints()) }
        layout(w, h) {
            placeables.forEachIndexed { i, p ->
                val s = stickers.getOrNull(i) ?: return@forEachIndexed
                p.placeWithLayer((s.x * w - p.width / 2f).toInt(), (s.y * h - p.height / 2f).toInt()) {
                    // each one a little out of step with the last
                    val t = if (clock == null || s.move == StickerMove.STILL) 0f else clock.value + i * 0.7f
                    val zoom = if (s.move == StickerMove.PULSE) s.scale * (1f + 0.09f * kotlin.math.sin(t * 3.4f)) else s.scale
                    scaleX = zoom
                    scaleY = zoom
                    rotationZ = s.angle + when (s.move) {
                        StickerMove.SPIN -> t * 40f % 360f
                        StickerMove.WIGGLE -> 7f * kotlin.math.sin(t * 5f)
                        else -> 0f
                    }
                    translationY = if (s.move == StickerMove.FLOAT) 7.dp.toPx() * kotlin.math.sin(t * 1.7f) else 0f
                    alpha = s.clear.coerceIn(0.1f, 1f)
                }
            }
        }
    }
}

// the line stays as thin however big the sticker is
private fun Modifier.pickedLine(scale: Float): Modifier = drawWithContent {
    drawContent()
    val k = scale.coerceAtLeast(0.3f)
    val dash = PathEffect.dashPathEffect(floatArrayOf(7.dp.toPx() / k, 5.dp.toPx() / k))
    val round = CornerRadius(12.dp.toPx())
    drawRoundRect(Color.Black.copy(alpha = 0.45f), cornerRadius = round, style = Stroke(3.5.dp.toPx() / k))
    drawRoundRect(Color.White, cornerRadius = round, style = Stroke(1.8.dp.toPx() / k, pathEffect = dash))
}

@Composable
private fun StickerFace(s: ReSticker) {
    val color = Color(s.color)
    when (s.kind) {
        StickerKind.WORDS -> Text(
            text = s.value,
            modifier = Modifier.semantics { contentDescription = s.value },
            textAlign = TextAlign.Center,
            style = TextStyle(
                color = color,
                fontFamily = ReFonts.family(s.font) ?: InterFontFamily,
                fontWeight = if (s.font == null) FontWeight.Black else ReFonts.weight(s.font),
                fontSize = 30.sp,
                lineHeight = 34.sp,
                letterSpacing = if (s.font == null) (-0.04).em else 0.em,
                shadow = if (s.glow) Shadow(color.copy(alpha = 0.9f), blurRadius = with(LocalDensity.current) { 16.dp.toPx() }) else null,
            ),
        )
        StickerKind.SYMBOL -> {
            val art = painterResource(ReSymbols[s.value] ?: R.drawable.re_heart)
            Box(contentAlignment = Alignment.Center) {
                if (s.glow) Icon(art, null, tint = color, modifier = Modifier.size(54.dp).halo())
                Icon(art, contentDescription = "Sticker", tint = color, modifier = Modifier.size(54.dp))
            }
        }
        StickerKind.PICTURE -> Box(contentAlignment = Alignment.Center) {
            if (s.glow) StickerPicture(s, Modifier.halo())
            StickerPicture(s, Modifier)
        }
    }
}

@Composable
private fun StickerPicture(s: ReSticker, modifier: Modifier) {
    val file = File(s.value)
    val crop: @Composable (Modifier) -> Unit = {
        AsyncImage(model = file, contentDescription = "Sticker", contentScale = ContentScale.Crop, modifier = it)
    }
    when (s.cut) {
        StickerCut.FREE -> AsyncImage(model = file, contentDescription = "Sticker", contentScale = ContentScale.Fit, modifier = modifier.size(150.dp))
        StickerCut.SOFT -> crop(modifier.size(140.dp).clip(RoundedCornerShape(24.dp)))
        StickerCut.ROUND -> crop(modifier.size(140.dp).clip(CircleShape))
        StickerCut.PRINT -> Box(
            modifier
                .shadow(10.dp, RoundedCornerShape(4.dp))
                .background(Color(0xFFF8F6F1), RoundedCornerShape(4.dp))
                .padding(start = 9.dp, end = 9.dp, top = 9.dp, bottom = 30.dp),
        ) { crop(Modifier.size(130.dp)) }
    }
}

/** a soft copy of a sticker behind itself; before android 12 there's no blur, so no glow */
private fun Modifier.halo(): Modifier = graphicsLayer {
    renderEffect = BlurEffectCache.get(14.dp.toPx(), android.graphics.Shader.TileMode.DECAL)
    alpha = if (renderEffect == null) 0f else 0.95f
    scaleX = 1.08f
    scaleY = 1.08f
}
