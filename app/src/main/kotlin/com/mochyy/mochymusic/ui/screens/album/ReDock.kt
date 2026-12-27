// ReDock.kt
// the bottom of the ReEditor: a slim bar of tabs and one row of round buttons over it. a button either does its thing,
// or swaps the row for its own choices or its slider, so the page above keeps its size whatever is open
package com.mochyy.mochymusic.ui.screens.album

import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.detail.coverFxOverlay
import com.mochyy.mochymusic.ui.component.detail.coverGrade
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import kotlin.math.abs

/** what's inside a round button */
internal sealed interface ReFace {
    class Glyph(@param:DrawableRes val icon: Int) : ReFace
    /** "Aa" in a font; null is the app's own */
    class Type(val font: String?) : ReFace
    /** a colour; null means it follows the artwork */
    class Paint(val argb: Int?) : ReFace
    /** the way to any colour */
    data object Rainbow : ReFace
    class Picture(val model: Any?, val whole: Boolean = false) : ReFace
    /** a whole look in small */
    class Page(val look: AlbumLook, val page: Color, val cover: Any?) : ReFace
    class Filter(val filter: ReFilter, val cover: Any?) : ReFace
}

/** what a button swaps the row for */
internal sealed interface ReOpen {
    class Choices(val items: List<ReItem?>) : ReOpen
    class Dial(val value: Float, val range: ClosedFloatingPointRange<Float>, val usual: Float = 0f, val note: String? = null, val change: (Float) -> Unit) : ReOpen
}

/** one round button; null in a list of them is a thin line between two groups */
internal class ReItem(
    val label: String,
    val face: ReFace,
    /** it's the picked one, or it's switched on */
    val on: Boolean = false,
    /** it was changed from how the page usually is */
    val dot: Boolean = false,
    val enabled: Boolean = true,
    val danger: Boolean = false,
    /** the name is only read out, for rows of plain colours */
    val quiet: Boolean = false,
    /** how far its slider is turned, -1 to 1, drawn as a ring */
    val turn: Float = 0f,
    val opens: ReOpen? = null,
    val onLong: (() -> Unit)? = null,
    val onClick: (() -> Unit)? = null,
)

internal fun reDial(
    label: String,
    @DrawableRes icon: Int,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    usual: Float = 0f,
    note: String? = null,
    change: (Float) -> Unit,
): ReItem {
    val reach = if (value >= usual) range.endInclusive - usual else usual - range.start
    return ReItem(label, ReFace.Glyph(icon), turn = if (reach > 0f) (value - usual) / reach else 0f, opens = ReOpen.Dial(value, range, usual, note, change))
}

/** a button that switches something on and off */
internal fun reSwitch(label: String, @DrawableRes icon: Int, on: Boolean, enabled: Boolean = true, change: (Boolean) -> Unit) =
    ReItem(label, ReFace.Glyph(icon), on = on, enabled = enabled) { change(!on) }

/** a button that opens a few choices, with the picked one's picture on it */
internal fun <T> rePick(label: String, options: List<T>, value: T, usual: T, face: (T) -> ReFace, name: (T) -> String, more: List<ReItem?> = emptyList(), pick: (T) -> Unit) =
    ReItem(
        label, face(value), dot = value != usual,
        opens = ReOpen.Choices(options.map { o -> ReItem(name(o), face(o), on = o == value) { pick(o) } } + more),
    )

private val AlwaysColors = listOf(
    0xFFFFFFFF, 0xFF0B0B0D, 0xFFFF3B5C, 0xFFFF8A3D, 0xFFFFD23F, 0xFF3DDC84, 0xFF2EC5FF, 0xFF6C6CFF, 0xFFC06CFF, 0xFFFF7AD9,
).map { it.toInt() }

/** following the artwork, any colour, the artwork's own ones, then a few that always work */
internal fun reColours(value: Int?, none: String?, cover: List<Int>, onAny: () -> Unit, pick: (Int?) -> Unit): List<ReItem?> = buildList {
    if (none != null) add(ReItem(none, ReFace.Paint(null), on = value == null) { pick(null) })
    add(ReItem("Any", ReFace.Rainbow, on = value != null && value !in cover && value !in AlwaysColors, onClick = onAny))
    add(null)
    cover.forEachIndexed { i, c -> add(ReItem("Colour ${i + 1} from the cover", ReFace.Paint(c), on = value == c, quiet = true) { pick(c) }) }
    if (cover.isNotEmpty()) add(null)
    AlwaysColors.forEachIndexed { i, c -> add(ReItem("Colour ${i + 1}", ReFace.Paint(c), on = value == c && c !in cover, quiet = true) { pick(c) }) }
}

/** the app's own font when allowed, the built-in ones, then any added from files */
internal fun reFonts(value: String?, allowApp: Boolean, added: List<String>, pick: (String?) -> Unit): List<ReItem?> = buildList {
    val keys = (if (allowApp) listOf<String?>(null) else emptyList()) + TitleFont.entries.map { it.name } + added
    keys.forEach { key -> add(ReItem(ReFonts.label(key), ReFace.Type(key), on = key == value) { pick(key) }) }
}

private val DockPad = 14.dp
private val ItemWide = 66.dp
private val FaceSize = 52.dp
private val StripTall = 100.dp

/**
 * the row of buttons for [tab], following [path] into what's been opened. [itemsOf] is asked again on every change, so a
 * button always shows what the page wears right now
 */
@Composable
internal fun <T> ReStrip(tab: T, path: List<String>, itemsOf: (T) -> List<ReItem?>, onPath: (List<String>) -> Unit) {
    // each row keeps its place, so coming back from a choice lands where you were
    val scrolls = remember { HashMap<Any, ScrollState>() }
    val step = with(LocalDensity.current) { ItemWide.roundToPx() }
    AnimatedContent(
        targetState = tab to path,
        transitionSpec = {
            val way = if (initialState.first != targetState.first) 0 else if (targetState.second.size > initialState.second.size) 1 else -1
            (fadeIn(tween(190, 50)) + slideInHorizontally(spring(0.9f, 520f)) { it / 7 * way }) togetherWith
                (fadeOut(tween(110)) + slideOutHorizontally(tween(150)) { -it / 9 * way })
        },
        modifier = Modifier.fillMaxWidth().height(StripTall),
        label = "reStrip",
    ) { (t, trail) ->
        var items = itemsOf(t)
        var open: ReItem? = null
        for (name in trail) {
            val next = items.firstOrNull { it?.label == name && it.opens != null } ?: break
            open = next
            items = (next.opens as? ReOpen.Choices)?.items ?: break
        }
        val dial = open?.opens as? ReOpen.Dial
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxSize()) {
            if (open != null) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier
                        .padding(start = DockPad)
                        .reTap(cue = HapticCue.TICK, scale = 0.9f) { onPath(trail.dropLast(1)) }
                        .width(62.dp)
                        .semantics(mergeDescendants = true) { contentDescription = "Back" },
                ) {
                    Box(Modifier.size(FaceSize), contentAlignment = Alignment.Center) {
                        Box(Modifier.size(42.dp).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                            Icon(painterResource(R.drawable.arrow_back), contentDescription = null, tint = Color.Black, modifier = Modifier.size(20.dp))
                        }
                    }
                    Spacer(Modifier.height(7.dp))
                    ReText(if (dial != null) "Back" else open.label, 12, weight = FontWeight.Bold)
                }
                DockLine()
            }
            if (dial != null) {
                Column(Modifier.weight(1f).padding(start = 12.dp, end = 22.dp)) {
                    ReSlider(open?.label.orEmpty(), dial.value, dial.range, dial.usual, dial.change)
                    if (dial.note != null) ReText(dial.note, 11, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2)
                }
            } else {
                val scroll = scrolls.getOrPut(t to trail) {
                    // opens on the one that's picked, not back at the start of a long row
                    val at = if (trail.isEmpty()) -1 else items.indexOfFirst { it?.on == true }
                    ScrollState(if (at > 3) (at - 1) * step else 0)
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.weight(1f).fillMaxHeight().fadingEdges(scroll).horizontalScroll(scroll).padding(start = if (open == null) DockPad else 2.dp, end = DockPad),
                ) {
                    items.forEach { item ->
                        if (item == null) DockLine() else ReButton(item) {
                            item.onClick?.invoke()
                            if (item.opens != null) onPath(trail + item.label)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DockLine() = Box(Modifier.padding(horizontal = 9.dp).padding(bottom = 22.dp).size(width = 1.dp, height = 34.dp).background(Color.White.copy(alpha = 0.16f)))

/** the row melts into the dark at an end that has more behind it */
private fun Modifier.fadingEdges(scroll: ScrollState): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        val wide = 22.dp.toPx()
        val left = (scroll.value / wide).coerceIn(0f, 1f)
        val right = ((scroll.maxValue - scroll.value) / wide).coerceIn(0f, 1f)
        if (left > 0f) drawRect(Brush.horizontalGradient(listOf(Color.Black.copy(alpha = 1f - left), Color.Black), 0f, wide), size = Size(wide, size.height), blendMode = BlendMode.DstIn)
        if (right > 0f) {
            drawRect(
                Brush.horizontalGradient(listOf(Color.Black, Color.Black.copy(alpha = 1f - right)), size.width - wide, size.width),
                Offset(size.width - wide, 0f), Size(wide, size.height), blendMode = BlendMode.DstIn,
            )
        }
    }

@Composable
private fun ReButton(item: ReItem, onClick: () -> Unit) {
    val picture = item.face is ReFace.Picture || item.face is ReFace.Page || item.face is ReFace.Filter
    val shape = if (picture) RoundedCornerShape(17.dp) else CircleShape
    val ring by animateFloatAsState(if (item.on) 1f else 0f, tween(170), label = "reRing")
    val dot by animateFloatAsState(if (item.dot) 1f else 0f, spring(0.6f, 600f), label = "reDot")
    val ink = (if (item.danger) Color(0xFFFF6B6B) else Color.White).copy(alpha = if (item.enabled) 1f else 0.3f)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .reTap(item.enabled, cue = HapticCue.TICK, scale = 0.9f, onLong = item.onLong, onClick = onClick)
            .width(if (item.quiet) 58.dp else ItemWide)
            .semantics(mergeDescendants = true) {
                selected = item.on
                if (item.quiet) contentDescription = item.label
            },
    ) {
        Box {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(FaceSize)
                    .drawBehind {
                        // the picked ring sits just outside the button, like a frame around it
                        val wide = 2.2.dp.toPx()
                        val round = if (picture) CornerRadius(17.dp.toPx()) else CornerRadius(size.width / 2)
                        if (ring > 0f) drawRoundRect(Color.White.copy(alpha = ring), Offset(wide / 2, wide / 2), Size(size.width - wide, size.height - wide), round, Stroke(wide))
                        else if (abs(item.turn) > 0.01f) drawArc(
                            Color.White, -90f, 360f * item.turn.coerceIn(-1f, 1f), false, Offset(wide / 2, wide / 2),
                            Size(size.width - wide, size.height - wide), style = Stroke(wide, cap = StrokeCap.Round),
                        )
                    }
                    .graphicsLayer {
                        val s = 1f - 0.13f * ring
                        scaleX = s
                        scaleY = s
                    }
                    .padding(if (abs(item.turn) > 0.01f && !item.on) 4.dp else 0.dp)
                    .clip(shape)
                    .background(Color(0xFF1C1C1E)),
            ) { FaceOf(item.face, ink) }
            // it's not how the page usually is
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .graphicsLayer {
                        alpha = dot.coerceIn(0f, 1f)
                        scaleX = dot
                        scaleY = dot
                    }
                    .size(13.dp)
                    .clip(CircleShape)
                    .background(Color.Black)
                    .padding(2.dp)
                    .clip(CircleShape)
                    .background(Color.White),
            )
        }
        Spacer(Modifier.height(7.dp))
        ReText(if (item.quiet) "" else item.label, 12, Modifier.padding(horizontal = 1.dp), color = if (item.danger) ink else Color.White.copy(alpha = if (!item.enabled) 0.3f else if (item.on || item.dot || abs(item.turn) > 0.01f) 1f else 0.62f), spacing = (-0.01).em)
    }
}

@Composable
private fun FaceOf(face: ReFace, ink: Color) {
    when (face) {
        is ReFace.Glyph -> Icon(painterResource(face.icon), contentDescription = null, tint = ink, modifier = Modifier.size(21.dp))
        is ReFace.Type -> Text(
            "Aa", color = ink, fontSize = 20.sp, lineHeight = 26.sp, maxLines = 1, softWrap = false,
            fontFamily = if (face.font == null) InterFontFamily else ReFonts.family(face.font),
            fontWeight = if (face.font == null) FontWeight.Medium else ReFonts.weight(face.font),
            // the very wide fonts are drawn smaller, so they stay inside the circle
            modifier = Modifier.layout { measurable, _ ->
                val p = measurable.measure(Constraints())
                val s = minOf(1f, 36.dp.toPx() / p.width.coerceAtLeast(1))
                layout(p.width, p.height) { p.placeWithLayer(0, 0) { scaleX = s; scaleY = s } }
            },
        )
        is ReFace.Paint ->
            if (face.argb == null) Icon(painterResource(R.drawable.sparks), contentDescription = null, tint = ink, modifier = Modifier.size(21.dp))
            else Box(Modifier.size(33.dp).clip(CircleShape).background(Color(face.argb)).border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape))
        ReFace.Rainbow -> Box(
            Modifier.size(33.dp).clip(CircleShape).background(Brush.sweepGradient((0..6).map { Color.hsv(it * 60f % 360f, 0.8f, 1f) })),
            contentAlignment = Alignment.Center,
        ) { Box(Modifier.size(13.dp).clip(CircleShape).background(Color(0xFF1C1C1E))) }
        is ReFace.Picture -> AsyncImage(
            model = face.model, contentDescription = null, contentScale = if (face.whole) ContentScale.Fit else ContentScale.Crop,
            modifier = Modifier.fillMaxSize().padding(if (face.whole) 6.dp else 0.dp),
        )
        is ReFace.Filter -> {
            val fx = remember(face.filter) { face.filter.applyTo(AlbumLook()).coverFx }
            Box(Modifier.fillMaxSize().coverFxOverlay(fx)) {
                Box(Modifier.fillMaxSize().clipToBounds().coverGrade(fx)) {
                    AsyncImage(model = face.cover, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                }
            }
        }
        is ReFace.Page -> PageFace(face)
    }
}

/** the artwork melting into the look's page, with "Aa" in its own font and colour */
@Composable
private fun PageFace(face: ReFace.Page) {
    val look = face.look
    val back = look.background?.let { Color(it) } ?: face.page
    val end = look.background2?.let { Color(it) } ?: back
    val fx = look.coverFx
    val lettered = look.mode == TitleMode.FONT
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to back, 1f to end))) {
        Box(Modifier.fillMaxWidth().height(38.dp).coverFxOverlay(fx)) {
            MiniArt(fx, face.cover, 22.dp, place = false)
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.25f to back.copy(alpha = 0f), 1f to back)))
        }
        Text(
            "Aa", color = look.primary?.let { Color(it) } ?: Color.White, fontSize = 17.sp, lineHeight = 22.sp, maxLines = 1, softWrap = false,
            fontFamily = if (lettered) ReFonts.family(look.font) ?: look.titleFont.family else InterFontFamily,
            fontWeight = if (lettered) ReFonts.weight(look.font) else FontWeight.ExtraBold,
            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 3.dp),
        )
    }
}

/** the tabs in one slim bar, the open one on a lighter pill that slides, and a dot under every one that changed something */
@Composable
internal fun <T : Any> ReTabs(tabs: List<T>, open: T, name: (T) -> String, changed: (T) -> Boolean, modifier: Modifier = Modifier, onOpen: (T) -> Unit) {
    val scroll = rememberScrollState()
    val room = remember { mutableIntStateOf(0) }
    val spots = remember { mutableStateMapOf<T, Pair<Float, Float>>() }
    val spot = spots[open]
    val x by animateFloatAsState(spot?.first ?: 0f, spring(0.82f, 480f), label = "reTabX")
    val w by animateFloatAsState(spot?.second ?: 0f, spring(0.82f, 480f), label = "reTabW")
    // brings the open tab to the middle
    LaunchedEffect(open, spot, room.intValue, scroll.maxValue) {
        if (spot != null && room.intValue > 0) scroll.animateScrollTo((spot.first + spot.second / 2 - room.intValue / 2).toInt().coerceIn(0, scroll.maxValue))
    }
    Box(modifier.height(52.dp).clip(CircleShape).background(Color(0xFF141416)).onSizeChanged { room.intValue = it.width }) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxHeight()
                .fadingEdges(scroll)
                .horizontalScroll(scroll)
                .padding(horizontal = 5.dp)
                .drawBehind {
                    if (w <= 0f) return@drawBehind
                    val pad = 4.dp.toPx()
                    val tall = size.height - 2 * pad
                    drawRoundRect(Color(0xFF2B2B2E), Offset(x, pad), Size(w, tall), CornerRadius(tall / 2))
                    drawRoundRect(
                        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.05f)), pad, pad + tall),
                        Offset(x, pad), Size(w, tall), CornerRadius(tall / 2), style = Stroke(1.dp.toPx()),
                    )
                },
        ) {
            tabs.forEach { t ->
                val on = t == open
                val ink by animateColorAsState(Color.White.copy(alpha = if (on) 1f else 0.5f), tween(180), label = "reTab")
                val dot by animateFloatAsState(if (changed(t)) 1f else 0f, spring(0.6f, 600f), label = "reTabDot")
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .onPlaced { spots[t] = it.positionInParent().x to it.size.width.toFloat() }
                        .reTap(cue = HapticCue.TICK, scale = 0.95f) { onOpen(t) }
                        .fillMaxHeight()
                        .semantics(mergeDescendants = true) { selected = on }
                        .padding(horizontal = 16.dp),
                ) {
                    ReText(name(t).uppercase(), 14, weight = FontWeight.Bold, color = ink)
                    Box(
                        Modifier
                            .align(Alignment.BottomCenter)
                            .padding(bottom = 8.dp)
                            .size(4.5.dp)
                            .graphicsLayer {
                                alpha = dot.coerceIn(0f, 1f)
                                scaleX = dot
                                scaleY = dot
                            }
                            .clip(CircleShape)
                            .background(Color.White),
                    )
                }
            }
        }
    }
}
