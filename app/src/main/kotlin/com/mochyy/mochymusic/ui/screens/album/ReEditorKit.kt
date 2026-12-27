// ReEditorKit.kt
// the small pieces the ReEditor's panels are built from: tiles, sliders, dials, choices, switches, colour rows, font
// chips, and a style drawn as a tiny album page
package com.mochyy.mochymusic.ui.screens.album

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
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
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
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
import com.mochyy.mochymusic.ui.component.detail.ButtonShape
import com.mochyy.mochymusic.ui.component.detail.CoverFx
import com.mochyy.mochymusic.ui.component.detail.coverFxOverlay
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

/** a row that scrolls sideways right to the panel's edges */
@Composable
internal fun ReScroller(gap: Dp = 8.dp, content: @Composable RowScope.() -> Unit) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(gap),
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            // as wide as the panel, past the padding its other pieces sit in
            .layout { measurable, constraints ->
                val out = (PanelPad * 2).roundToPx()
                val p = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + out, maxWidth = constraints.maxWidth + out))
                layout(constraints.maxWidth, p.height) { p.place(-out / 2, 0) }
            }
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = PanelPad),
        content = content,
    )
}

internal val PanelPad = 16.dp

/** a square choice: an icon over its name, filled in while it's the one picked */
@Composable
internal fun ReBig(
    @DrawableRes icon: Int,
    text: String,
    on: Boolean,
    modifier: Modifier = Modifier.width(96.dp),
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val fill by animateColorAsState(if (on) Color.White else EditorChip, tween(180), label = "reBig")
    val ink = if (on) Color.Black else Color.White.copy(alpha = if (enabled) 1f else 0.4f)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = modifier
            .reTap(enabled, onClick = onClick)
            .height(74.dp)
            .clip(RoundedCornerShape(20.dp))
            .background(fill)
            .semantics { selected = on }
            .padding(horizontal = 6.dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(22.dp))
        Spacer(Modifier.height(6.dp))
        ReText(text, 12, weight = FontWeight.Bold, color = ink)
    }
}

/** a titled card in a panel */
@Composable
internal fun ReGroup(title: String, hint: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(
        verticalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .padding(PanelPad),
    ) {
        Column {
            ReText(title, 16, weight = FontWeight.Bold)
            if (hint != null) ReText(hint, 12, weight = FontWeight.Medium, color = EditorMuted, maxLines = 3)
        }
        content()
    }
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

@Composable
private fun RoundIcon(@DrawableRes icon: Int, ink: Color = Color.White) {
    Box(Modifier.size(32.dp).clip(CircleShape).background(ink.copy(alpha = 0.1f)), contentAlignment = Alignment.Center) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(17.dp))
    }
}

@Composable
internal fun ReToggle(@DrawableRes icon: Int, text: String, detail: String? = null, on: Boolean, onChange: (Boolean) -> Unit) {
    val fill by animateColorAsState(if (on) Color.White else Color.White.copy(alpha = 0.14f), tween(180), label = "reSwitch")
    val at by androidx.compose.animation.core.animateFloatAsState(if (on) 1f else 0f, androidx.compose.animation.core.spring(0.75f, 700f), label = "reKnob")
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .reTap(cue = if (on) HapticCue.TOGGLE_OFF else HapticCue.TOGGLE_ON, scale = 0.98f) { onChange(!on) }
            .semantics(mergeDescendants = true) { selected = on },
    ) {
        RoundIcon(icon)
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            ReText(text, 15)
            if (detail != null) ReText(detail, 11, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2)
        }
        Box(
            Modifier
                .size(width = 46.dp, height = 28.dp)
                .drawBehind {
                    drawRoundRect(fill, cornerRadius = CornerRadius(size.height / 2))
                    val r = size.height / 2 - 3.dp.toPx()
                    val x = size.height / 2 + (size.width - size.height) * at
                    drawCircle(androidx.compose.ui.graphics.lerp(Color.White, Color.Black, at), r, Offset(x, size.height / 2))
                },
        )
    }
}

/** something to tap, as a full row */
@Composable
internal fun ReRow(@DrawableRes icon: Int, text: String, detail: String? = null, danger: Boolean = false, trailing: String? = null, onClick: () -> Unit) {
    val ink = if (danger) EditorDanger else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .reTap(scale = 0.98f, onClick = onClick)
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .padding(horizontal = 12.dp, vertical = 9.dp),
    ) {
        RoundIcon(icon, ink)
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            ReText(text, 15, color = ink)
            if (detail != null) ReText(detail, 11, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2)
        }
        if (trailing != null) ReText(trailing, 13, Modifier.padding(start = 10.dp).widthIn(max = 130.dp), color = EditorMuted)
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

/** a dial: its icon in a ring that fills with how far it's turned, both ways from the top */
@Composable
internal fun ReDialFace(@DrawableRes icon: Int, name: String, value: Float, range: ClosedFloatingPointRange<Float>, on: Boolean, onClick: () -> Unit) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.reTap(cue = HapticCue.TICK, scale = 0.92f, onClick = onClick).width(60.dp).semantics { selected = on },
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(48.dp)
                .drawBehind {
                    val wide = 2.5.dp.toPx()
                    val inset = wide / 2
                    if (on) drawCircle(Color.White.copy(alpha = 0.18f))
                    val box = Size(size.width - wide, size.height - wide)
                    drawArc(Color.White.copy(alpha = 0.14f), 0f, 360f, false, Offset(inset, inset), box, style = Stroke(wide))
                    val turn = 360f * (value / range.endInclusive).coerceIn(-1f, 1f)
                    if (abs(turn) > 1f) drawArc(EditorLit, -90f, turn, false, Offset(inset, inset), box, style = Stroke(wide, cap = StrokeCap.Round))
                },
        ) { Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp)) }
        Spacer(Modifier.height(5.dp))
        ReText(name, 11, weight = FontWeight.Bold, color = Color.White.copy(alpha = if (on) 1f else 0.55f))
    }
}

private val AlwaysColors = listOf(
    0xFFFFFFFF, 0xFF0B0B0D, 0xFFFF3B5C, 0xFFFF8A3D, 0xFFFFD23F, 0xFF3DDC84, 0xFF2EC5FF, 0xFF6C6CFF, 0xFFC06CFF, 0xFFFF7AD9,
).map { it.toInt() }

/** no colour, any colour, the cover's own, then a few that always work */
@Composable
internal fun ReColors(value: Int?, none: String, cover: List<Int>, onAny: () -> Unit, onPick: (Int?) -> Unit) {
    ReScroller {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .reTap(cue = HapticCue.TICK) { onPick(null) }
                .height(42.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = if (value == null) 0.22f else 0.07f))
                .padding(horizontal = 15.dp),
        ) { ReText(none, 13, weight = FontWeight.Bold) }
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .reTap(onClick = onAny)
                .size(42.dp)
                .clip(CircleShape)
                .background(Brush.sweepGradient((0..6).map { Color.hsv(it * 60f % 360f, 0.85f, 1f) }))
                .semantics { contentDescription = "Any colour" },
        ) {
            Box(Modifier.size(26.dp).clip(CircleShape).background(Color(0xFF17171A)), contentAlignment = Alignment.Center) {
                Icon(painterResource(R.drawable.add), contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
            }
        }
        cover.forEachIndexed { i, c -> ColorDot(c, value == c, "Colour ${i + 1} from the cover") { onPick(c) } }
        if (cover.isNotEmpty()) Box(Modifier.width(1.5.dp).height(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.15f)))
        AlwaysColors.forEachIndexed { i, c -> ColorDot(c, value == c, "Colour ${i + 1}") { onPick(c) } }
    }
}

@Composable
private fun ColorDot(argb: Int, on: Boolean, label: String, onClick: () -> Unit) {
    Box(
        Modifier
            .reTap(cue = HapticCue.TICK, scale = 0.88f, onClick = onClick)
            .size(42.dp)
            .border(if (on) 2.dp else 0.dp, if (on) Color.White else Color.Transparent, CircleShape)
            .padding(4.dp)
            .clip(CircleShape)
            .background(Color(argb))
            .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
            .semantics { contentDescription = label; selected = on },
    )
}

/** which of the page's colours is being picked, with a dot of what it is now */
@Composable
internal fun ReRoleChip(name: String, argb: Int?, on: Boolean, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .reTap(cue = HapticCue.TICK, onClick = onClick)
            .height(38.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = if (on) 0.2f else 0.06f))
            .border(1.2.dp, Color.White.copy(alpha = if (on) 0.7f else 0f), CircleShape)
            .semantics { selected = on }
            .padding(horizontal = 12.dp),
    ) {
        Box(
            Modifier.size(18.dp).drawBehind {
                if (argb != null) drawCircle(Color(argb))
                val dash = if (argb == null) PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())) else null
                drawCircle(Color.White.copy(alpha = 0.5f), size.minDimension / 2 - 1.dp.toPx(), style = Stroke(1.2.dp.toPx(), pathEffect = dash))
            },
        )
        ReText(name, 13, Modifier.padding(start = 8.dp), weight = FontWeight.Bold)
    }
}

/** fonts as chips: the app's own when allowed, the built-in ones and any added from files */
@Composable
internal fun ReFontChips(current: String?, allowApp: Boolean, onPick: (String?) -> Unit) {
    val added by ReFonts.all.collectAsState()
    val keys = buildList {
        if (allowApp) add(null)
        TitleFont.entries.forEach { add(it.name) }
        added.forEach { add(it.key) }
    }
    ReScroller {
        keys.forEach { key ->
            val on = key == current
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .reTap { onPick(key) }
                    .widthIn(min = 66.dp, max = 120.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color.White.copy(alpha = if (on) 0.18f else 0.06f))
                    .border(1.dp, Color.White.copy(alpha = if (on) 0.7f else 0.08f), RoundedCornerShape(16.dp))
                    .semantics { selected = on }
                    .padding(horizontal = 12.dp, vertical = 9.dp),
            ) {
                Text("Aa", color = Color.White, fontSize = 20.sp, lineHeight = 26.sp, fontFamily = ReFonts.family(key), fontWeight = ReFonts.weight(key), maxLines = 1)
                ReText(ReFonts.label(key), 11, weight = FontWeight.Medium, color = Color.White.copy(alpha = 0.7f))
            }
        }
    }
}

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

/** the artwork in a filter's light and colours */
@Composable
internal fun ReFilterCard(filter: ReFilter, cover: Any?, on: Boolean, onClick: () -> Unit) {
    val fx = remember(filter) { filter.applyTo(AlbumLook()).coverFx }
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.reTap(onClick = onClick).semantics { selected = on }) {
        Box(
            Modifier
                .size(68.dp)
                .border(if (on) 2.dp else 0.dp, if (on) Color.White else Color.Transparent, RoundedCornerShape(20.dp))
                .padding(if (on) 4.dp else 0.dp)
                .clip(RoundedCornerShape(if (on) 16.dp else 20.dp))
                .background(Color.White.copy(alpha = 0.08f))
                .coverFxOverlay(fx),
        ) {
            Box(Modifier.fillMaxSize().clipToBounds().coverGrade(fx)) {
                AsyncImage(model = cover, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            }
        }
        Spacer(Modifier.height(6.dp))
        ReText(filter.name, 11, weight = FontWeight.Bold, color = Color.White.copy(alpha = if (on) 1f else 0.65f))
    }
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

/** a style as a tiny page */
@Composable
internal fun ReStyleCard(name: String, look: AlbumLook, cover: Any?, page: Color, on: Boolean = false, onLong: (() -> Unit)? = null, onClick: () -> Unit) {
    val back = look.background?.let { Color(it) } ?: page
    val end = look.background2?.let { Color(it) } ?: back
    val ink = look.primary?.let { Color(it) } ?: Color.White
    val fx = look.coverFx
    val shape = RoundedCornerShape(20.dp)
    val ring by animateColorAsState(if (on) Color.White else Color.White.copy(alpha = 0.16f), tween(180), label = "reCard")
    Box(
        Modifier
            .reTap(onLong = onLong, onClick = onClick)
            .size(width = 94.dp, height = 126.dp)
            .clip(shape)
            .background(Brush.verticalGradient(0.5f to back, 1f to end))
            .semantics { contentDescription = name; selected = on },
    ) {
        Box(Modifier.fillMaxWidth().height(88.dp).coverFxOverlay(fx)) {
            MiniArt(fx, cover, 46.dp, place = false)
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient((0.55f - 0.4f * look.blend) to back.copy(alpha = 0f), 1f to back)))
        }
        Column(Modifier.align(Alignment.BottomStart).padding(10.dp)) {
            val lettering = look.mode == TitleMode.FONT
            Text(
                text = if (look.titleCaps) name.uppercase() else name,
                color = ink, fontSize = 14.sp, lineHeight = 23.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                fontFamily = if (lettering) ReFonts.family(look.font) ?: look.titleFont.family else InterFontFamily,
                fontWeight = if (lettering) ReFonts.weight(look.font) else FontWeight.ExtraBold,
            )
            Spacer(Modifier.height(3.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Box(
                    Modifier
                        .size(width = 24.dp, height = 8.dp)
                        .clip(RoundedCornerShape(if (look.buttonShape == ButtonShape.SQUARE) 1.dp else 4.dp))
                        .background(look.tertiary?.let { Color(it) } ?: Color.White),
                )
                Box(Modifier.size(width = 26.dp, height = 4.dp).clip(CircleShape).background((look.secondary?.let { Color(it) } ?: ink).copy(alpha = 0.6f)))
            }
        }
        Box(Modifier.fillMaxSize().border(if (on) 2.dp else 1.dp, ring, shape))
    }
}
