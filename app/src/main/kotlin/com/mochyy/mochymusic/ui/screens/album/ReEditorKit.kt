// ReEditorKit.kt
// the small pieces the ReEditor's panels are built from: tiles, sliders, dials, choices, switches, colour rows, font
// chips, and a style drawn as a tiny album page
package com.mochyy.mochymusic.ui.screens.album

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.detail.ArtShape
import com.mochyy.mochymusic.ui.component.detail.CoverFx
import com.mochyy.mochymusic.ui.component.detail.coverGrade
import com.mochyy.mochymusic.ui.component.detail.coverPlace
import com.mochyy.mochymusic.ui.component.detail.outline
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import kotlin.math.abs
import kotlin.math.roundToInt

internal val EditorMuted = Color.White.copy(alpha = 0.55f)
internal val EditorChip = Color.White.copy(alpha = 0.08f)
/** what's been moved away from its usual spot */
internal val EditorLit = Color(0xFFFFD84A)
private val EditorDanger = Color(0xFFFF6B6B)

@Composable
internal fun ReText(
    text: String,
    size: Int,
    modifier: Modifier = Modifier,
    weight: FontWeight = FontWeight.SemiBold,
    color: Color = Color.White,
    font: FontFamily? = null,
    maxLines: Int = 1,
    spacing: TextUnit = 0.em,
) = Text(
    text = text,
    modifier = modifier,
    maxLines = maxLines,
    overflow = TextOverflow.Ellipsis,
    style = TextStyle(
        color = color, fontSize = size.sp, lineHeight = (size * 1.3f).sp, fontWeight = weight,
        fontFamily = font ?: InterFontFamily, letterSpacing = spacing,
    ),
)

/** squishes under the finger and taps back */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun Modifier.reTap(
    enabled: Boolean = true,
    cue: HapticCue? = HapticCue.TAP,
    scale: Float = 0.94f,
    onLong: (() -> Unit)? = null,
    onClick: () -> Unit,
): Modifier {
    val press = remember { MutableInteractionSource() }
    val haptics = LocalMochyHaptics.current
    return pressBounce(press, scale).combinedClickable(
        interactionSource = press,
        indication = null,
        enabled = enabled,
        role = Role.Button,
        onLongClick = onLong?.let { long -> { haptics.play(HapticCue.LONG_PRESS); long() } },
        onClick = {
            if (cue != null) haptics.play(cue)
            onClick()
        },
    )
}

/** a few choices side by side, the picked one filled in */
@Composable
internal fun <T> ReChoice(options: List<T>, value: T, label: (T) -> String, onPick: (T) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
        options.forEach { option ->
            val on = option == value
            val fill by animateColorAsState(if (on) Color.White else EditorChip, tween(180), label = "reChoice")
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .weight(1f)
                    .reTap(cue = HapticCue.TICK, scale = 0.96f) { onPick(option) }
                    .height(38.dp)
                    .clip(CircleShape)
                    .background(fill)
                    .semantics { selected = on }
                    .padding(horizontal = 4.dp),
            ) { ReText(label(option), 13, weight = FontWeight.Bold, color = if (on) Color.Black else Color.White.copy(alpha = 0.75f)) }
        }
    }
}

/**
 * a named slider. it reads -100 to 100 from its [usual] spot, catches there when you drag past it, and a tap on the
 * number puts it back
 */
@Composable
internal fun ReSlider(name: String, value: Float, range: ClosedFloatingPointRange<Float>, usual: Float = 0f, onChange: (Float) -> Unit) {
    val now by rememberUpdatedState(value)
    val change by rememberUpdatedState(onChange)
    val haptics = LocalMochyHaptics.current
    val span = range.endInclusive - range.start
    val reach = if (value >= usual) range.endInclusive - usual else usual - range.start
    val shown = if (reach > 0f) ((value - usual) / reach * 100).roundToInt() else 0
    val moved = shown != 0
    fun put(raw: Float) {
        val v = raw.coerceIn(range.start, range.endInclusive)
        val next = if (abs(v - usual) < span * 0.02f) usual else v
        if (next == now) return
        if (next == usual || next == range.start || next == range.endInclusive) haptics.play(HapticCue.TICK)
        change(next)
    }
    Column(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            ReText(name, 13, Modifier.weight(1f), color = Color.White.copy(alpha = 0.7f))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.reTap(enabled = moved, cue = HapticCue.TICK) { change(usual) }.padding(start = 16.dp, top = 2.dp, bottom = 2.dp),
            ) {
                if (moved) Icon(painterResource(R.drawable.undo), contentDescription = "Put $name back", tint = EditorLit, modifier = Modifier.padding(end = 4.dp).size(13.dp))
                ReText(if (shown > 0 && range.start < usual) "+$shown" else "$shown", 13, weight = FontWeight.Bold, color = if (moved) EditorLit else EditorMuted)
            }
        }
        var raw by remember { mutableFloatStateOf(0f) }
        Box(
            Modifier
                .fillMaxWidth()
                .height(34.dp)
                .semantics {
                    contentDescription = name
                    progressBarRangeInfo = ProgressBarRangeInfo(value, range)
                    setProgress { put(it); true }
                }
                .pointerInput(range) {
                    detectTapGestures { put(range.start + (it.x - Knob.toPx()) / (size.width - 2 * Knob.toPx()) * span) }
                }
                .pointerInput(range, usual) {
                    detectHorizontalDragGestures(onDragStart = { raw = now }) { change, by ->
                        change.consume()
                        raw = (raw + by / (size.width - 2 * Knob.toPx()) * span).coerceIn(range.start, range.endInclusive)
                        put(raw)
                    }
                }
                .drawBehind {
                    val pad = Knob.toPx()
                    val y = size.height / 2
                    fun x(v: Float) = pad + (size.width - 2 * pad) * ((v - range.start) / span)
                    val line = 4.dp.toPx()
                    drawLine(Color.White.copy(alpha = 0.16f), Offset(pad, y), Offset(size.width - pad, y), line, StrokeCap.Round)
                    val from = x(usual)
                    val to = x(value)
                    if (abs(to - from) > 1f) drawLine(Color.White, Offset(from, y), Offset(to, y), line, StrokeCap.Round)
                    if (usual > range.start && usual < range.endInclusive) drawCircle(Color.White.copy(alpha = 0.6f), 3.dp.toPx(), Offset(from, y))
                    drawCircle(Color.Black.copy(alpha = 0.25f), Knob.toPx() + 1.dp.toPx(), Offset(to, y + 1.dp.toPx()))
                    drawCircle(Color.White, Knob.toPx(), Offset(to, y))
                },
        )
    }
}

private val Knob = 10.dp

/** a little round button for a chosen sticker */
@Composable
internal fun ReSmall(@DrawableRes icon: Int, label: String, on: Boolean = false, enabled: Boolean = true, danger: Boolean = false, size: Dp = 42.dp, onClick: () -> Unit) {
    val ink = when {
        on -> Color.Black
        danger -> EditorDanger
        else -> Color.White.copy(alpha = if (enabled) 1f else 0.3f)
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .reTap(enabled, scale = 0.88f, onClick = onClick)
            .size(size)
            .clip(CircleShape)
            .background(if (on) Color.White else Color.White.copy(alpha = if (enabled) 0.12f else 0.05f)),
    ) { Icon(painterResource(icon), contentDescription = label, tint = ink, modifier = Modifier.size(19.dp)) }
}

/** a page's artwork in small: over its whole space, or cut to its shape on a dimmed copy of itself */
@Composable
internal fun MiniArt(fx: CoverFx?, model: Any?, side: Dp, place: Boolean) {
    val shape = fx?.shape ?: ArtShape.FULL
    val worn = Modifier.fillMaxSize().clipToBounds().coverGrade(fx).then(if (place) Modifier.coverPlace(fx) else Modifier)
    Box(worn) {
        AsyncImage(model = model, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        if (shape != ArtShape.FULL) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.5f)))
    }
    if (shape == ArtShape.FULL) return
    Box(Modifier.fillMaxSize(), contentAlignment = androidx.compose.ui.BiasAlignment(0f, -0.35f)) {
        Box(Modifier.size(side * shape.wide, side * shape.tall).clip(shape.outline(side))) {
            Box(worn) { AsyncImage(model = model, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize()) }
        }
    }
}
