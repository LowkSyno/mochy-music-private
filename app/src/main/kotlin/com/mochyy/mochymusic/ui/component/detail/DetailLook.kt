// DetailLook.kt
// the parts of a ReEditor look that the page's own pieces wear: how the Play button is cut and filled, how the songs are
// listed, which side the title sits on; plus the page's second colour and the slow light moving behind the songs
package com.mochyy.mochymusic.ui.component.detail

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.LocalAppContentObscured
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.cos
import kotlin.math.sin

/** which side the title, the artist and the tags keep to */
enum class TitleSide(val label: String) {
    LEFT("Left"), MIDDLE("Middle"), RIGHT("Right"), ;

    val text: TextAlign get() = when (this) { LEFT -> TextAlign.Start; MIDDLE -> TextAlign.Center; RIGHT -> TextAlign.End }
    val column: Alignment.Horizontal get() = when (this) { LEFT -> Alignment.Start; MIDDLE -> Alignment.CenterHorizontally; RIGHT -> Alignment.End }
    val box: Alignment get() = when (this) { LEFT -> Alignment.CenterStart; MIDDLE -> Alignment.Center; RIGHT -> Alignment.CenterEnd }
    /** 0 left, 1 right */
    val at: Float get() = when (this) { LEFT -> 0f; MIDDLE -> 0.5f; RIGHT -> 1f }
}

enum class ButtonShape(val label: String, val corner: Dp) { PILL("Round", 17.dp), SOFT("Soft", 10.dp), SQUARE("Sharp", 3.dp) }

enum class ButtonFill(val label: String) { SOLID("Solid"), GLASS("Glass"), LINE("Outline") }

/** how an album's songs are listed: with covers, with numbers, only their names, or each on a card */
enum class RowStyle(val label: String) { COVERS("Covers"), NUMBERS("Numbers"), WORDS("Words"), CARDS("Cards") }

/** what the small tags under the title sit on */
enum class ChipStyle(val label: String) { GLASS("Glass"), SOLID("Solid"), LINE("Outline"), PLAIN("Words") }

/** how a song's little cover is cut */
enum class ThumbShape(val label: String) { SOFT("Soft"), SQUARE("Square"), ROUND("Round") }

@Immutable
data class DetailLook(
    val shape: ButtonShape = ButtonShape.PILL,
    val fill: ButtonFill = ButtonFill.SOLID,
    val rows: RowStyle = RowStyle.COVERS,
    val side: TitleSide = TitleSide.LEFT,
    val hideStars: Boolean = false,
    val hideChips: Boolean = false,
    /** the buttons' colour was picked by hand, so their words turn black on a bright one */
    val pickedTint: Boolean = false,
    /** the title moved from its usual place, by a part of the artwork's width and height */
    val titleX: Float = 0f,
    val titleY: Float = 0f,
    /** the page's text, its buttons and the songs' covers, 1 being their usual size */
    val textSize: Float = 1f,
    val buttonSize: Float = 1f,
    val thumbSize: Float = 1f,
    val hideCreator: Boolean = false,
    val chips: ChipStyle = ChipStyle.GLASS,
    val thumb: ThumbShape = ThumbShape.SOFT,
    /** more room between the songs, 0 to 1 */
    val rowSpace: Float = 0f,
    val rowLines: Boolean = false,
    val hideHearts: Boolean = false,
    val hideRowArtist: Boolean = false,
    /** a big round play at the far right with shuffle beside it, the small buttons at the left */
    val bigPlay: Boolean = false,
)

/** null on every page without a look of its own */
val LocalDetailLook = compositionLocalOf<DetailLook?> { null }

/** what a dressed-up page has behind its songs and stuck on its artwork */
class DetailDressing(
    /** the page fades into this further down */
    val second: Color? = null,
    /** the colours of the slow light behind the songs, empty for none */
    val aura: List<Color> = emptyList(),
    /** everything stuck on the artwork, laid over the cover band */
    val stickers: (@Composable (Modifier) -> Unit)? = null,
)

/** seconds going by while [on], for drawings that move by themselves. smooth mode, or the player over the app, stops it */
@Composable
internal fun rememberDrawClock(on: () -> Boolean = { true }): State<Float> {
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    val obscured = LocalAppContentObscured.current
    // a drawing that never moves still needs a moment where its pieces are spread out nicely
    val clock = remember { mutableFloatStateOf(40f) }
    LaunchedEffect(smooth) {
        if (smooth) return@LaunchedEffect
        var last = 0L
        while (true) {
            androidx.compose.animation.core.withInfiniteAnimationFrameMillis { now ->
                val step = (now - last).coerceIn(0L, 64L)
                last = now
                if (on() && !obscured.value) clock.floatValue += step / 1000f
            }
        }
    }
    return clock
}

/** the page's second colour and its slow light, drawn over the artwork's end and under the songs, so there's no edge */
@Composable
internal fun DetailPageLight(dressing: DetailDressing, progress: () -> Float) {
    val second = dressing.second
    if (second != null) {
        Box(
            Modifier.fillMaxSize().drawWithContent {
                val from = 0.56f - 0.4f * progress()
                drawRect(Brush.verticalGradient(from to second.copy(alpha = 0f), 1f to second))
            },
        )
    }
    if (dressing.aura.isNotEmpty()) {
        val clock = rememberDrawClock()
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    val t = clock.value
                    dressing.aura.forEachIndexed { i, color ->
                        val x = size.width * (0.5f + 0.42f * sin(t / 5f + i * 2.1f))
                        val y = size.height * (0.66f + 0.26f * cos(t / 7f + i * 1.7f))
                        val reach = size.width * 0.78f
                        drawCircle(
                            Brush.radialGradient(listOf(color.copy(alpha = 0.34f), color.copy(alpha = 0f)), Offset(x, y), reach),
                            radius = reach,
                            center = Offset(x, y),
                        )
                    }
                    // clear over the artwork, there once the songs start
                    val from = 0.46f * (1f - progress())
                    drawRect(
                        Brush.verticalGradient(from to Color.Transparent, (from + 0.22f) to Color.Black),
                        blendMode = BlendMode.DstIn,
                    )
                },
        )
    }
}
