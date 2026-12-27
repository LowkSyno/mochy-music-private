// ArtShape.kt
// the shapes a page's artwork can be cut to in the ReEditor. it stands in the middle of the artwork band on a soft, dimmed
// copy of itself, over the title
package com.mochyy.mochymusic.ui.component.detail

import androidx.annotation.DrawableRes
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.BlurEffectCache
import com.mochyy.mochymusic.ui.utils.resize

/** [wide] and [tall] are its sides next to a plain square's */
enum class ArtShape(val label: String, @param:DrawableRes val icon: Int, internal val wide: Float = 1f, internal val tall: Float = 1f) {
    FULL("Full", R.drawable.fullscreen),
    CARD("Card", R.drawable.re_card),
    SQUARE("Square", R.drawable.re_square),
    CIRCLE("Circle", R.drawable.re_circle, 1.06f, 1.06f),
    ARCH("Arch", R.drawable.re_arch, 0.86f, 1.14f),
    WIDE("Wide", R.drawable.re_wide, 1.38f, 0.84f),
    HEART("Heart", R.drawable.re_heart, 1.16f, 1.08f),
}

private val Arch: Shape = GenericShape { size, _ ->
    val w = size.width
    val r = w / 2
    val k = r * 0.5523f
    val foot = w * 0.05f
    moveTo(0f, r)
    cubicTo(0f, r - k, r - k, 0f, r, 0f)
    cubicTo(r + k, 0f, w, r - k, w, r)
    lineTo(w, size.height - foot)
    quadraticTo(w, size.height, w - foot, size.height)
    lineTo(foot, size.height)
    quadraticTo(0f, size.height, 0f, size.height - foot)
    close()
}

private val Heart: Shape = GenericShape { size, _ ->
    val w = size.width
    val h = size.height
    moveTo(w * 0.5f, h)
    cubicTo(w * 0.34f, h * 0.87f, 0f, h * 0.64f, 0f, h * 0.31f)
    cubicTo(0f, h * 0.12f, w * 0.13f, 0f, w * 0.28f, 0f)
    cubicTo(w * 0.38f, 0f, w * 0.46f, h * 0.06f, w * 0.5f, h * 0.15f)
    cubicTo(w * 0.54f, h * 0.06f, w * 0.62f, 0f, w * 0.72f, 0f)
    cubicTo(w * 0.87f, 0f, w, h * 0.12f, w, h * 0.31f)
    cubicTo(w, h * 0.64f, w * 0.66f, h * 0.87f, w * 0.5f, h)
    close()
}

internal fun ArtShape.outline(side: Dp): Shape = when (this) {
    ArtShape.FULL, ArtShape.SQUARE -> RoundedCornerShape(0.dp)
    ArtShape.CARD, ArtShape.WIDE -> RoundedCornerShape(side * 0.1f)
    ArtShape.CIRCLE -> CircleShape
    ArtShape.ARCH -> Arch
    ArtShape.HEART -> Heart
}

/**
 * the artwork with its light, its place and its drift: over the whole space, or cut to the look's shape. [soft] stands
 * behind a shape, or the cover at [coverUrl] when that's null; [band] is how tall the space over the title is
 */
@Composable
internal fun BoxScope.CoverStage(fx: CoverFx?, coverUrl: String?, soft: (@Composable (Modifier) -> Unit)?, band: Dp, picture: @Composable BoxScope.() -> Unit) {
    val worn = Modifier.fillMaxSize().clipToBounds().coverGrade(fx).coverPlace(fx).coverDrift(fx?.drift == true)
    if (fx == null || fx.shape == ArtShape.FULL) {
        Box(worn, content = picture)
        return
    }
    val blurs = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S
    val behind = Modifier
        .fillMaxSize()
        .then(
            if (!blurs) Modifier else Modifier.graphicsLayer {
                renderEffect = BlurEffectCache.get(38.dp.toPx(), android.graphics.Shader.TileMode.CLAMP)
                scaleX = 1.25f
                scaleY = 1.25f
            },
        )
        // before android 12 there's no blur, so it's darker instead
        .drawWithContent {
            drawContent()
            drawRect(Color.Black.copy(alpha = if (blurs) 0.34f else 0.62f))
        }
    Box(Modifier.fillMaxSize().clipToBounds().coverGrade(fx)) {
        if (soft != null) soft(behind)
        else AsyncImage(coverUrl?.resize(544, 544), contentDescription = null, contentScale = ContentScale.Crop, modifier = behind)
    }
    val side = minOf(LocalConfiguration.current.screenWidthDp.dp * 0.58f, band * 0.44f) * fx.shapeSize.coerceIn(0.5f, 1.4f)
    val wide = side * fx.shape.wide
    val tall = side * fx.shape.tall
    val shape = fx.shape.outline(side)
    Box(
        Modifier
            .align(Alignment.TopCenter)
            // under the top bar, over the title
            .offset(y = band * 0.4f - tall / 2)
            .size(wide, tall)
            .shadow(30.dp, shape, ambientColor = Color.Black, spotColor = Color.Black)
            .clip(shape),
    ) { Box(worn, content = picture) }
    Box(Modifier.align(Alignment.TopCenter).offset(y = band * 0.4f - tall / 2).size(wide, tall).border(1.dp, Color.White.copy(alpha = 0.2f), shape))
}

/** a title someone moved by hand, off its usual place */
@Composable
internal fun Modifier.titleMoved(look: DetailLook?, band: Dp = playlistCoverHeight()): Modifier {
    if (look == null || (look.titleX == 0f && look.titleY == 0f)) return this
    val wide = LocalConfiguration.current.screenWidthDp.dp
    return graphicsLayer {
        translationX = look.titleX * wide.toPx()
        translationY = look.titleY * band.toPx()
    }
}
