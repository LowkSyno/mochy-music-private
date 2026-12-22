// SimplePage.kt

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.constants.PureBlackKey
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.LocalCalmPaper
import com.mochyy.mochymusic.ui.theme.LookShapes
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.ui.theme.Paper
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.isLightUi
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference

// ---- the pieces the simple look's pages share ------------------------------------------------

/** a quiet plum, until a song brings a colour of its own */
private val CalmPlum = Color(0xFF241538)

/** [color] made deep and quiet enough to be a whole page */
internal fun calmPaper(color: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    hsl[1] = (hsl[1] * 0.7f).coerceAtMost(0.44f)
    hsl[2] = 0.145f
    return Color(ColorUtils.HSLToColor(hsl))
}

/** the page's light: greyer and paler at the top left, its colour at its strongest at the right, and quiet again at the foot */
private fun DrawScope.drawCalmPaper(at: Color) {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(at.toArgb(), hsl)
    val strong = Color(ColorUtils.HSLToColor(floatArrayOf(hsl[0], (hsl[1] * 1.45f).coerceAtMost(0.66f), (hsl[2] * 1.05f).coerceAtMost(1f))))
    val pale = Color(ColorUtils.HSLToColor(floatArrayOf(hsl[0], hsl[1] * 0.6f, (hsl[2] * 1.38f).coerceAtMost(1f))))
    drawRect(at)
    drawRect(Brush.radialGradient(listOf(strong, strong.copy(alpha = 0f)), Offset(size.width, size.height * 0.4f), size.maxDimension * 0.6f))
    drawRect(Brush.radialGradient(listOf(pale, pale.copy(alpha = 0f)), Offset(0f, 0f), size.maxDimension * 0.55f))
    drawRect(Brush.radialGradient(listOf(pale.copy(alpha = 0.7f), pale.copy(alpha = 0f)), Offset(0f, size.height), size.maxDimension * 0.45f))
}

/** the same colour as writing: nearly white, with a breath of it */
internal fun calmInk(color: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    hsl[1] = if (hsl[1] < 0.08f) hsl[1] else 0.86f
    hsl[2] = 0.9f
    return Color(ColorUtils.HSLToColor(hsl))
}

/** what's drawn on a button filled with that writing: the same colour, deep */
internal fun calmOnInk(ink: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(ink.toArgb(), hsl)
    hsl[1] = if (hsl[1] < 0.08f) hsl[1] else 0.55f
    hsl[2] = 0.3f
    return Color(ColorUtils.HSLToColor(hsl))
}

/**
 * a page of the simple look: one deep, still colour from the playing song's cover with hardly any light at its top. Off, it
 * draws nothing. Light mode, pure black and a look's own background all win over it
 */
@Composable
internal fun CalmPage(on: Boolean, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val (pureBlack) = rememberPreference(PureBlackKey, defaultValue = false)
    val calm = on && !isLightUi && !pureBlack && LookTheme.background == null
    if (!calm) {
        Box(modifier.fillMaxSize(), content = content)
        return
    }
    val cover = LocalPlayerConnection.current?.mediaMetadata?.collectAsState()?.value?.thumbnailUrl
    val fromCover by rememberCoverThemeColor(cover)
    val paper = fromCover?.let { calmPaper(it) } ?: CalmPlum
    // only the drawing glides to a new song's colour, whatever reads the page's colour just takes it
    val drawn = animateColorAsState(paper, tween(900), label = "calmPaper")
    CompositionLocalProvider(LocalCalmPaper provides paper) {
        Box(
            modifier.fillMaxSize().drawBehind { drawCalmPaper(drawn.value) },
            content = content,
        )
    }
}

/** a few words in one outlined capsule, the picked one on a white pill that slides over */
@Composable
internal fun SimpleSwitch(options: List<String>, picked: Int, onPick: (Int) -> Unit, modifier: Modifier = Modifier) {
    val places = remember(options) { mutableStateMapOf<Int, Pair<Float, Float>>() }
    val place = places[picked]
    val x = animateFloatAsState(place?.first ?: 0f, spring(dampingRatio = 0.82f, stiffness = 420f), label = "simpleSwitchX")
    val w = animateFloatAsState(place?.second ?: 0f, spring(dampingRatio = 0.86f, stiffness = 420f), label = "simpleSwitchW")
    val pill = Ink
    val haptics = LocalMochyHaptics.current
    Row(
        modifier
            .height(34.dp)
            .clip(CircleShape)
            .background(Ink.copy(alpha = 0.06f))
            .border(1.dp, Ink.copy(alpha = 0.1f), CircleShape)
            .padding(3.dp)
            .selectableGroup()
            .drawBehind {
                if (w.value > 1f) drawRoundRect(pill, Offset(x.value, 0f), Size(w.value, size.height), CornerRadius(size.height / 2f))
            },
    ) {
        options.forEachIndexed { index, name ->
            val on = index == picked
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxHeight()
                    .onPlaced { places[index] = it.positionInParent().x to it.size.width.toFloat() }
                    .clip(CircleShape)
                    .clickable(interactionSource = null, indication = RemoteFocus, role = Role.Tab) {
                        haptics.play(HapticCue.TAP)
                        onPick(index)
                    }
                    .semantics { selected = on }
                    .padding(horizontal = 13.dp),
            ) { SimpleChipWords(name, null, on) }
        }
    }
}

/** a row of chips, the picked one white; each can say how many it holds */
@Composable
internal fun SimpleChips(options: List<Pair<String, Int?>>, picked: Int, onPick: (Int) -> Unit, sides: Dp, modifier: Modifier = Modifier) {
    val haptics = LocalMochyHaptics.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier.horizontalScroll(rememberScrollState()).padding(horizontal = sides).selectableGroup(),
    ) {
        options.forEachIndexed { index, (name, count) ->
            val on = index == picked
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .height(32.dp)
                    .clip(CircleShape)
                    .background(if (on) Ink else Ink.copy(alpha = 0.06f))
                    .border(1.dp, Ink.copy(alpha = if (on) 0f else 0.12f), CircleShape)
                    .clickable(interactionSource = null, indication = RemoteFocus, role = Role.Tab) {
                        haptics.play(HapticCue.TAP)
                        onPick(index)
                    }
                    .semantics { selected = on }
                    .padding(horizontal = 12.dp),
            ) { SimpleChipWords(name, count, on) }
        }
    }
}

@Composable
private fun SimpleChipWords(name: String, count: Int?, on: Boolean) {
    // a chip with a count is read as a name, one in the switch as one of three
    val ink = if (on) Paper else Ink.copy(alpha = if (count != null) 0.92f else 0.62f)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(name, color = ink, fontFamily = InterFontFamily, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.sp, maxLines = 1)
        if (count != null) Text("$count", color = ink.copy(alpha = ink.alpha * 0.6f), fontFamily = InterFontFamily, fontSize = 13.sp, fontWeight = FontWeight.Medium, letterSpacing = 0.sp, maxLines = 1)
    }
}

private val TallCardShape = RoundedCornerShape(12.dp)

/** a tall card that's all picture, its name and a line or two over the picture's lower end */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun SimpleTallCard(
    title: String,
    subtitle: String?,
    thumbnailUrl: String?,
    width: Dp,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    /** wide over tall: 1 is a square card */
    ratio: Float = 0.75f,
) {
    val press = remember { MutableInteractionSource() }
    val haptics = LocalMochyHaptics.current
    // the foot sinks into the picture's own colour, so the words always have something quiet under them
    val fromCover by rememberCoverThemeColor(thumbnailUrl)
    val foot by animateColorAsState(fromCover ?: Color(0xFF1B1A20), tween(400), label = "tallCardFoot")
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.97f)
            .width(width)
            .aspectRatio(ratio)
            .clip(TallCardShape)
            .background(foot)
            // the hairline goes over the picture
            .drawWithContent {
                drawContent()
                val line = 1.dp.toPx()
                drawRoundRect(
                    Color.White.copy(alpha = 0.14f), Offset(line / 2f, line / 2f), Size(size.width - line, size.height - line),
                    CornerRadius(if (LookShapes.square) 0f else 12.dp.toPx() - line / 2f), style = Stroke(line),
                )
            }
            .combinedClickable(
                interactionSource = press,
                indication = RemoteFocus,
                onClick = {
                    haptics.play(HapticCue.TAP)
                    onClick()
                },
                onLongClick = onLongClick?.let { menu ->
                    {
                        haptics.play(HapticCue.LONG_PRESS)
                        menu()
                    }
                },
            ),
    ) {
        AsyncImage(thumbnailUrl?.resize(544, 544), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        Column(
            Modifier
                .align(Alignment.BottomStart)
                .drawBehind {
                    drawRect(
                        Brush.verticalGradient(0f to Color.Transparent, 0.5f to foot.copy(alpha = 0.6f), 1f to foot.copy(alpha = 0.94f)),
                    )
                }
                .width(width)
                .padding(PaddingValues(start = 11.dp, end = 11.dp, top = 52.dp, bottom = 11.dp)),
        ) {
            Text(
                title, color = Color.White, fontFamily = InterFontFamily, fontSize = if (ratio < 0.9f) 22.sp else 18.sp, lineHeight = if (ratio < 0.9f) 25.sp else 21.sp,
                fontWeight = FontWeight.SemiBold, letterSpacing = (-0.2).sp, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
            if (!subtitle.isNullOrBlank()) {
                Spacer(Modifier.height(2.dp))
                Text(
                    subtitle, color = Color.White.copy(alpha = 0.72f), fontFamily = InterFontFamily, fontSize = 11.5.sp, lineHeight = 14.sp,
                    fontWeight = FontWeight.Medium, letterSpacing = 0.1.sp, maxLines = 3, overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
