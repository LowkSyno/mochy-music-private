// LockGlassClock.kt
// the lock screen's large clock: the date over a big time cut out of glass. the glyphs-as-a-clip idea comes from
// BitChord's lock screen player (GPL v3) by TeamBitChord: github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.ui.player.lockscreen

import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.ui.component.GlassPillBackground
import com.mochyy.mochymusic.ui.component.GlassState
import com.mochyy.mochymusic.ui.theme.InterFontFamily

/** how much of the page the large clock takes under the status bar, date included */
internal val LargeClockRoom = 138.dp

private val DigitsHeight = 78.dp

private class ClockGlyphs(val path: Path, val width: Float, val height: Float)

/** [glass] is what the figures are cut out of; without one (blur off, or a video behind) they're a frosted white */
@Composable
internal fun LockScreenLargeClock(time: LockScreenTime, glass: GlassState?, modifier: Modifier = Modifier) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier.clearAndSetSemantics { contentDescription = "${time.time} ${time.period} ${time.shortDate}" },
    ) {
        Text(
            text = time.shortDate,
            maxLines = 1,
            style = TextStyle(
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.SemiBold,
                fontSize = 18.sp,
                color = Color.White.copy(alpha = 0.88f),
                shadow = Shadow(Color.Black.copy(alpha = 0.35f), Offset(0f, 1.5f), 8f),
            ),
        )
        Spacer(Modifier.height(10.dp))
        GlassDigits(time.time, glass)
    }
}

@Composable
private fun GlassDigits(text: String, glass: GlassState?) {
    val density = LocalDensity.current
    val fonts = LocalFontFamilyResolver.current
    val typeface = remember(fonts) { fonts.resolve(InterFontFamily, FontWeight.Bold).value as? Typeface }
    // the figures' own outlines, sized by their ink so a big system font can't push the clock into the cover
    val glyphs = remember(text, typeface, density) {
        val wanted = with(density) { DigitsHeight.toPx() }
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.typeface = typeface
            textSize = wanted
            letterSpacing = -0.03f
        }
        val ink = RectF()
        fun outline() = android.graphics.Path().also {
            paint.getTextPath(text, 0, text.length, 0f, 0f, it)
            it.computeBounds(ink, true)
        }
        outline()
        if (ink.height() > 0f) paint.textSize = wanted * wanted / ink.height()
        val path = outline()
        path.offset(-ink.left, -ink.top)
        ClockGlyphs(path.asComposePath(), ink.width().coerceAtLeast(1f), ink.height().coerceAtLeast(1f))
    }
    val shape = remember(glyphs) { GenericShape { _, _ -> addPath(glyphs.path) } }
    Box(Modifier.size(with(density) { glyphs.width.toDp() }, with(density) { glyphs.height.toDp() })) {
        // a soft shade behind, so the figures keep their shape on a pale cover
        Canvas(
            Modifier.matchParentSize().graphicsLayer {
                translationY = 2.dp.toPx()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) renderEffect = BlurEffect(10.dp.toPx(), 10.dp.toPx(), TileMode.Decal)
            },
        ) { drawPath(glyphs.path, Color.Black.copy(alpha = 0.2f)) }
        if (glass != null) {
            val blurPx = with(density) { 16.dp.toPx() }
            GlassPillBackground(
                state = glass,
                blurRadius = { blurPx },
                tint = Color.White.copy(alpha = 0.42f),
                shape = shape,
                modifier = Modifier.matchParentSize(),
            )
        } else {
            Canvas(Modifier.matchParentSize()) { drawPath(glyphs.path, Color.White.copy(alpha = 0.62f)) }
        }
        // light caught just inside the edges, brightest along the top
        Canvas(Modifier.matchParentSize().clip(shape)) {
            drawPath(
                glyphs.path,
                Brush.verticalGradient(
                    0f to Color.White.copy(alpha = 0.75f),
                    0.5f to Color.White.copy(alpha = 0.14f),
                    1f to Color.White.copy(alpha = 0.4f),
                ),
                style = Stroke(width = 2.5.dp.toPx()),
            )
        }
    }
}
