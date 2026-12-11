// CardFinish.kt

package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import com.mochyy.mochymusic.constants.IdCardCustomKey
import com.mochyy.mochymusic.constants.IdCardFinishKey
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.ui.screens.audiolab.LabToggleRow
import com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen
import com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.flow.first
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

/** what your id card is made of; graphite is mochy's own grey. The names are saved, so old ones never change */
enum class CardFinish(val label: String, val kind: Kind, val darkText: Boolean = false) {
    // plain colours
    GRAPHITE("Graphite", Kind.Colour),
    NOIR("Noir", Kind.Colour),
    MIDNIGHT("Midnight", Kind.Colour),
    OCEAN("Ocean", Kind.Colour),
    AURORA("Aurora", Kind.Colour),
    MATCHA("Matcha", Kind.Colour),
    LAVENDER("Lavender", Kind.Colour),
    SAKURA("Sakura", Kind.Colour),
    CHERRY("Cherry", Kind.Colour),
    EMBER("Ember", Kind.Colour),
    SUNSET("Sunset", Kind.Colour),

    // shiny ones catch the light as the card leans
    HOLO("Holo", Kind.Shiny),
    SILVER("Silver", Kind.Shiny, darkText = true),
    GOLD("Gold", Kind.Shiny, darkText = true),
    PEARL("Pearl", Kind.Shiny, darkText = true),

    // live ones move on their own
    PRISM("Prism", Kind.Live),
    LAVA("Lava", Kind.Live),
    GALAXY("Galaxy", Kind.Live),
    TIDE("Tide", Kind.Live),
    NEON("Neon", Kind.Live),

    // your own two colours, still or flowing
    CUSTOM("Yours", Kind.Custom),
    ;

    enum class Kind { Colour, Shiny, Live, Custom }

    /** true when this finish draws something new over time */
    fun moves(custom: CustomFinish): Boolean = kind == Kind.Live || (this == CUSTOM && custom.live)

    companion object {
        fun of(name: String?): CardFinish = entries.firstOrNull { it.name == name } ?: GRAPHITE
    }
}

/** the "Yours" finish: two hues (0..360) from top to bottom, and whether they slowly flow round */
@Immutable
data class CustomFinish(val hueTop: Float, val hueBottom: Float, val live: Boolean) {
    fun encode(): String = "${hueTop.toInt()},${hueBottom.toInt()},${if (live) 1 else 0}"

    /** the two colours, kept dark enough that white writing on the card always reads */
    val top: Color get() = hsl(hueTop, 0.62f, 0.42f)
    val bottom: Color get() = hsl(hueBottom, 0.62f, 0.2f)

    companion object {
        val Default = CustomFinish(hueTop = 280f, hueBottom = 200f, live = false)

        fun decode(raw: String?): CustomFinish {
            val parts = raw?.split(',') ?: return Default
            if (parts.size < 3) return Default
            // a friend's look comes from the server, so anything odd in it just falls back
            val top = parts[0].toFloatOrNull()?.takeIf { it.isFinite() } ?: return Default
            val bottom = parts[1].toFloatOrNull()?.takeIf { it.isFinite() } ?: return Default
            return CustomFinish(top.coerceIn(0f, 360f), bottom.coerceIn(0f, 360f), parts[2] == "1")
        }
    }
}

/** a card's look as friends see it: the finish, and the colours when it's "Yours" */
data class CardLook(val finish: CardFinish, val custom: CustomFinish)

/** reads a friend's look from the server (AURORA, or CUSTOM|280,200,1), null when they haven't sent one */
fun cardLookOf(wire: String?): CardLook? {
    if (wire.isNullOrBlank()) return null
    val finish = CardFinish.entries.firstOrNull { it.name == wire.substringBefore('|') } ?: return null
    val custom = if (finish == CardFinish.CUSTOM) CustomFinish.decode(wire.substringAfter('|', "")) else CustomFinish.Default
    return CardLook(finish, custom)
}

private fun hsl(hue: Float, saturation: Float, lightness: Float): Color =
    Color(ColorUtils.HSLToColor(floatArrayOf(hue.mod(360f), saturation, lightness)))

/** the finish picked in edit profile */
@Composable
internal fun rememberCardFinish(): CardFinish {
    val (name) = rememberPreference(IdCardFinishKey, CardFinish.GRAPHITE.name)
    return CardFinish.of(name)
}

/** the colours picked for the "Yours" finish */
@Composable
internal fun rememberCustomFinish(): CustomFinish {
    val (raw) = rememberPreference(IdCardCustomKey, "")
    return remember(raw) { CustomFinish.decode(raw) }
}

/**
 * Seconds for the live finishes. It only ticks while [moving], the card can be seen ([held] is false: not under the
 * player, not scrolled away, not mid page change) and smooth mode is off, and then only about 30 times a second: the
 * colours drift slowly, so that looks the same as every frame and costs half as much.
 */
@Composable
internal fun rememberFinishTime(moving: Boolean, held: State<Boolean>): State<Float> {
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    val time = remember { mutableFloatStateOf(0f) }
    val run = moving && !smooth
    LaunchedEffect(run, held) {
        if (!run) return@LaunchedEffect
        var last = 0L
        while (true) {
            if (held.value) {
                snapshotFlow { held.value }.first { !it }
                last = 0L
            }
            withFrameNanos { now ->
                when {
                    last == 0L -> last = now
                    now - last >= FinishFrameNanos -> {
                        time.floatValue += ((now - last) / 1e9f).coerceAtMost(0.1f)
                        last = now
                    }
                }
            }
        }
    }
    return time
}

private const val FinishFrameNanos = 32_000_000L

/**
 * Paints a finish behind the card. [sheen] (0..1 across the card) is where the light catches the shiny ones,
 * [time] (seconds) moves the live ones, [custom] is the "Yours" colours. Everything that doesn't move is built once.
 */
internal fun Modifier.cardFinish(
    finish: CardFinish,
    sheen: () -> Float,
    time: () -> Float = { 0f },
    custom: CustomFinish = CustomFinish.Default,
): Modifier = drawWithCache {
    val w = size.width
    val h = size.height
    val diagonal = Offset(w, h)
    val mid = Offset(w / 2f, h / 2f)
    fun diag(vararg colors: Long) = Brush.linearGradient(colors.map { Color(it) }, Offset.Zero, diagonal)
    val base: Brush = when (finish) {
        // the same deep grey as mochy 10.2's plain card
        CardFinish.GRAPHITE -> diag(0xFF171717, 0xFF171717)
        CardFinish.NOIR -> diag(0xFF0B0B0C, 0xFF030303)
        CardFinish.MIDNIGHT -> diag(0xFF243B6B, 0xFF111A33, 0xFF0A0F1F)
        CardFinish.OCEAN -> diag(0xFF0E5C7E, 0xFF0A3148, 0xFF061A2B)
        CardFinish.AURORA -> diag(0xFF115E58, 0xFF2B2463, 0xFF0F3D2E)
        CardFinish.MATCHA -> diag(0xFF4A6B2E, 0xFF2B401C, 0xFF16210F)
        CardFinish.LAVENDER -> diag(0xFF63519A, 0xFF3D3266, 0xFF201B36)
        CardFinish.SAKURA -> diag(0xFF7A3553, 0xFF4A2035, 0xFF2A1420)
        CardFinish.CHERRY -> diag(0xFF8E1630, 0xFF520C1C, 0xFF26050C)
        CardFinish.EMBER -> diag(0xFF7A2E12, 0xFF41170A, 0xFF1E0B05)
        CardFinish.SUNSET -> diag(0xFFB5562C, 0xFF8A2D5A, 0xFF35143F)
        CardFinish.HOLO -> diag(0xFF2C2B36, 0xFF1E1D26)
        CardFinish.SILVER -> Brush.linearGradient(
            0f to Color(0xFFBFC1C6), 0.35f to Color(0xFFE9EAEE), 0.55f to Color(0xFFA9ABB2), 0.8f to Color(0xFFD7D9DE), 1f to Color(0xFF9C9EA5),
            start = Offset.Zero, end = diagonal,
        )
        CardFinish.GOLD -> Brush.linearGradient(
            0f to Color(0xFFC9A44A), 0.35f to Color(0xFFF2DA8C), 0.55f to Color(0xFFB38B30), 0.8f to Color(0xFFE6C870), 1f to Color(0xFF9E7826),
            start = Offset.Zero, end = diagonal,
        )
        CardFinish.PEARL -> Brush.linearGradient(
            0f to Color(0xFFE9E6EF), 0.4f to Color(0xFFF8F6FB), 0.7f to Color(0xFFDDD8E6), 1f to Color(0xFFEDE9F2),
            start = Offset.Zero, end = diagonal,
        )
        CardFinish.PRISM -> SolidColorBrush(0xFF141018)
        CardFinish.LAVA -> Brush.verticalGradient(listOf(Color(0xFF2E0A14), Color(0xFF12040A)))
        CardFinish.GALAXY -> diag(0xFF1C1344, 0xFF0B0A22, 0xFF050611)
        CardFinish.TIDE -> Brush.verticalGradient(listOf(Color(0xFF0D5876), Color(0xFF07283C)))
        CardFinish.NEON -> SolidColorBrush(0xFF09090F)
        CardFinish.CUSTOM -> Brush.linearGradient(listOf(custom.top, custom.bottom), Offset.Zero, diagonal)
    }
    // a soft glow in one corner, so the colours read as a surface rather than a flat fill
    val glowAlpha = when (finish) {
        CardFinish.GRAPHITE -> 0f
        CardFinish.NOIR, CardFinish.NEON -> 0.05f
        else -> 0.12f
    }
    val glow = Brush.radialGradient(
        0f to Color.White.copy(alpha = glowAlpha),
        1f to Color.Transparent,
        center = Offset(w * 0.15f, h * 0.1f),
        radius = size.maxDimension * 0.7f,
    )
    // the live ones: everything they need is made here once, then only moved while drawing
    val reach = size.maxDimension * 1.2f
    val spin = when (finish) {
        CardFinish.PRISM -> Brush.linearGradient(
            PrismColours, start = Offset(mid.x - reach, mid.y), end = Offset(mid.x + reach, mid.y),
        )
        CardFinish.CUSTOM -> Brush.linearGradient(
            listOf(custom.top, custom.bottom, custom.top, custom.bottom), start = Offset(mid.x - reach, mid.y), end = Offset(mid.x + reach, mid.y),
        )
        else -> null
    }
    val blobRadius = size.maxDimension * 0.55f
    val blobs = when (finish) {
        CardFinish.LAVA -> listOf(0xD9FF6A2B, 0xCCFF2E7E, 0xB3FFB443)
        CardFinish.GALAXY -> listOf(0x8C7B3FE4, 0x591FB5C9, 0x40E45FB0)
        CardFinish.NEON -> listOf(0xCC22E4FF, 0xCCFF2BD6, 0x00000000L)
        else -> emptyList()
    }.map { argb ->
        Brush.radialGradient(0f to Color(argb), 1f to Color.Transparent, center = Offset.Zero, radius = blobRadius)
    }
    val stars = if (finish == CardFinish.GALAXY) {
        val random = Random(7)
        List(46) { Star(random.nextFloat() * w, random.nextFloat() * h, (0.6f + random.nextFloat() * 1.2f) * density, random.nextFloat() * 6.3f, 0.8f + random.nextFloat() * 2.2f) }
    } else {
        emptyList()
    }
    val waves = if (finish == CardFinish.TIDE) List(3) { Path() } else emptyList()
    val edge = if (finish == CardFinish.NEON) {
        Brush.linearGradient(listOf(Color(0xFF22E4FF), Color(0xFFB04CFF), Color(0xFFFF2BD6)), Offset.Zero, diagonal)
    } else {
        null
    }
    val edgeStroke = Stroke(width = 4.dp.toPx())

    onDrawBehind {
        drawRect(base)
        when (finish) {
            CardFinish.PRISM -> {
                // a band of every colour turning slowly behind a dark veil, so the writing stays readable
                val t = time()
                rotate(t * 16f, mid) { drawRect(spin!!, topLeft = Offset(mid.x - reach, mid.y - reach), size = Size(reach * 2f, reach * 2f)) }
                drawRect(Color.Black.copy(alpha = 0.34f))
            }
            CardFinish.CUSTOM -> if (custom.live) {
                val t = time()
                rotate(t * 14f, mid) { drawRect(spin!!, topLeft = Offset(mid.x - reach, mid.y - reach), size = Size(reach * 2f, reach * 2f)) }
            }
            CardFinish.LAVA -> {
                // three warm blobs wandering slowly, like a lava lamp seen from the side
                val t = time()
                blob(blobs[0], w * (0.3f + 0.25f * sin(t * 0.5f)), h * (0.5f + 0.4f * sin(t * 0.7f + 1f)))
                blob(blobs[1], w * (0.7f + 0.2f * sin(t * 0.4f + 2f)), h * (0.45f + 0.45f * cos(t * 0.6f)))
                blob(blobs[2], w * (0.5f + 0.35f * cos(t * 0.33f + 4f)), h * (0.6f + 0.35f * sin(t * 0.45f + 3f)))
                drawRect(Color.Black.copy(alpha = 0.2f))
            }
            CardFinish.GALAXY -> {
                // nebula clouds drifting, and stars twinkling each at its own pace
                val t = time()
                blob(blobs[0], w * (0.3f + 0.15f * sin(t * 0.12f)), h * (0.4f + 0.2f * cos(t * 0.1f)))
                blob(blobs[1], w * (0.75f + 0.12f * cos(t * 0.09f + 1f)), h * (0.7f + 0.15f * sin(t * 0.11f)))
                blob(blobs[2], w * (0.55f + 0.2f * sin(t * 0.07f + 2f)), h * (0.15f + 0.1f * sin(t * 0.13f + 3f)))
                stars.forEach { s ->
                    val twinkle = 0.25f + 0.75f * (0.5f + 0.5f * sin(t * s.speed + s.phase))
                    drawCircle(Color.White.copy(alpha = twinkle), radius = s.radius, center = Offset(s.x, s.y))
                }
            }
            CardFinish.TIDE -> {
                // three waves rolling across the lower half, the far one slowest
                val t = time()
                drawWave(waves[0], t * 0.9f, h * 0.48f, h * 0.05f, 1.2f, Color(0x4431C6E8))
                drawWave(waves[1], t * 1.3f + 2f, h * 0.6f, h * 0.06f, 1.6f, Color(0x4420A4C9))
                drawWave(waves[2], t * 1.8f + 4f, h * 0.74f, h * 0.05f, 2.1f, Color(0x5567E8F9))
            }
            CardFinish.NEON -> {
                // a lit edge breathing, with two glows chasing each other round it
                val t = time()
                drawRect(edge!!, style = edgeStroke, alpha = 0.55f + 0.3f * sin(t * 2.2f))
                val a = perimeter((t * 0.12f) % 1f)
                val b = perimeter((t * 0.12f + 0.5f) % 1f)
                blob(blobs[0], a.x, a.y, scale = 0.55f)
                blob(blobs[1], b.x, b.y, scale = 0.55f)
            }
            else -> Unit
        }
        drawRect(glow)
        when (finish) {
            CardFinish.HOLO -> {
                // foil: a rainbow band that slides with the light, plus a fainter one going the other way
                val at = sheen().coerceIn(-0.3f, 1.3f)
                val span = w * 1.4f
                val shift = (at - 0.5f) * w
                drawRect(
                    Brush.linearGradient(
                        0f to Color(0x00FF6FD8), 0.2f to Color(0x66FF6FD8), 0.4f to Color(0x667FD4FF), 0.6f to Color(0x668CF5C8), 0.8f to Color(0x66FFD27A), 1f to Color(0x00FFD27A),
                        start = Offset(shift - span * 0.2f, 0f),
                        end = Offset(shift + span, h),
                    ),
                )
                drawRect(
                    Brush.linearGradient(
                        0f to Color.Transparent, 0.5f to Color.White.copy(alpha = 0.18f), 1f to Color.Transparent,
                        start = Offset(w - shift - w * 0.3f, h),
                        end = Offset(w - shift + w * 0.2f, 0f),
                    ),
                )
            }
            CardFinish.SILVER, CardFinish.GOLD, CardFinish.NOIR -> {
                // a bright streak that follows the light
                val center = sheen().coerceIn(-0.2f, 1.2f) * w
                val strength = when (finish) {
                    CardFinish.NOIR -> 0.07f
                    CardFinish.GOLD -> 0.5f
                    else -> 0.55f
                }
                drawRect(
                    Brush.linearGradient(
                        0f to Color.Transparent, 0.5f to Color.White.copy(alpha = strength), 1f to Color.Transparent,
                        start = Offset(center - w * 0.35f, 0f),
                        end = Offset(center + w * 0.15f, h),
                    ),
                )
            }
            CardFinish.PEARL -> {
                // mother of pearl: a faint pink and blue shimmer that drifts with the light
                val shift = (sheen().coerceIn(-0.3f, 1.3f) - 0.5f) * w
                drawRect(
                    Brush.linearGradient(
                        0f to Color.Transparent, 0.35f to Color(0x30FFB7DA), 0.6f to Color(0x30A9D8FF), 1f to Color.Transparent,
                        start = Offset(shift - w * 0.2f, 0f),
                        end = Offset(shift + w * 1.1f, h),
                    ),
                )
            }
            else -> Unit
        }
    }
}

private fun SolidColorBrush(argb: Long): Brush = Brush.linearGradient(listOf(Color(argb), Color(argb)))

private val PrismColours = listOf(
    Color(0xFFFF5F8F), Color(0xFFFFB35C), Color(0xFFF9F871), Color(0xFF6BF5A6), Color(0xFF5CC8FF), Color(0xFFA67CFF), Color(0xFFFF5F8F),
)

private class Star(val x: Float, val y: Float, val radius: Float, val phase: Float, val speed: Float)

/** a soft round light with its centre at (x, y); the brush is made once with its centre at zero and just moved here */
private fun DrawScope.blob(brush: Brush, x: Float, y: Float, scale: Float = 1f) {
    val r = size.maxDimension * 0.55f
    translate(x, y) {
        scale(scale, Offset.Zero) { drawCircle(brush, radius = r, center = Offset.Zero) }
    }
}

/** a filled sine wave from [y] down to the bottom, reusing [path] so nothing is made per frame */
private fun DrawScope.drawWave(path: Path, phase: Float, y: Float, height: Float, cycles: Float, color: Color) {
    val w = size.width
    path.reset()
    path.moveTo(0f, size.height)
    val step = (w / 40f).coerceAtLeast(2f)
    var x = 0f
    while (x <= w + step) {
        path.lineTo(x, y + height * sin(x / w * cycles * 2f * PI.toFloat() + phase))
        x += step
    }
    path.lineTo(w, size.height)
    path.close()
    drawPath(path, color)
}

/** a point going round the card's edge, [u] from 0 to 1 is once round */
private fun DrawScope.perimeter(u: Float): Offset {
    val w = size.width
    val h = size.height
    val total = 2f * (w + h)
    var d = u * total
    if (d < w) return Offset(d, 0f)
    d -= w
    if (d < h) return Offset(w, d)
    d -= h
    if (d < w) return Offset(w - d, h)
    d -= w
    return Offset(0f, h - d)
}

/** the finishes in edit profile, in groups: little cards, the picked one ringed and lifted, the live ones moving */
@Composable
internal fun CardFinishPicker(modifier: Modifier = Modifier) {
    val (name, setName) = rememberPreference(IdCardFinishKey, CardFinish.GRAPHITE.name)
    val picked = CardFinish.of(name)
    val (customRaw, setCustomRaw) = rememberPreference(IdCardCustomKey, "")
    // dragging a colour slider changes this right away and saves when the finger lifts, so a drag isn't hundreds of saves
    var custom by remember(customRaw) { mutableStateOf(CustomFinish.decode(customRaw)) }
    val onScreen = rememberOnScreen()
    val held = rememberPicturesHeld(onScreen)
    // one clock for every little moving preview, and the shiny ones shimmer with it
    val time = rememberFinishTime(moving = true, held = held)
    val sheen = { 0.5f + 0.45f * sin(time.value * 0.9f) }

    Column(modifier.trackOnScreen(onScreen), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        FinishGroup("Colours", CardFinish.entries.filter { it.kind == CardFinish.Kind.Colour }, picked, custom, sheen, time, setName)
        FinishGroup("Shiny", CardFinish.entries.filter { it.kind == CardFinish.Kind.Shiny }, picked, custom, sheen, time, setName)
        FinishGroup("Live, they move", CardFinish.entries.filter { it.kind == CardFinish.Kind.Live }, picked, custom, sheen, time, setName)
        FinishGroup("Make your own", listOf(CardFinish.CUSTOM), picked, custom, sheen, time, setName)
        AnimatedVisibility(
            visible = picked == CardFinish.CUSTOM,
            enter = fadeIn() + expandVertically(),
            exit = fadeOut() + shrinkVertically(),
        ) {
            CustomFinishEditor(
                custom = custom,
                onChange = { custom = it },
                onDone = { setCustomRaw(it.encode()) },
            )
        }
    }
}

@Composable
private fun FinishGroup(
    title: String,
    finishes: List<CardFinish>,
    picked: CardFinish,
    custom: CustomFinish,
    sheen: () -> Float,
    time: State<Float>,
    onPick: (String) -> Unit,
) {
    val haptic = LocalHapticFeedback.current
    Column {
        Text(title, color = Color.White.copy(alpha = 0.5f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(10.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.horizontalScroll(rememberScrollState()).padding(top = 4.dp),
        ) {
            finishes.forEach { finish ->
                val on = finish == picked
                val lift by animateFloatAsState(if (on) 1f else 0f, spring(dampingRatio = 0.6f, stiffness = 500f), label = "finishLift")
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(
                        Modifier
                            .graphicsLayer {
                                val s = 1f + 0.06f * lift
                                scaleX = s
                                scaleY = s
                                translationY = -4.dp.toPx() * lift
                            }
                            .size(width = 76.dp, height = 40.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .cardFinish(finish, sheen, { time.value }, custom)
                            .border(if (on) 2.dp else 1.dp, Color.White.copy(alpha = if (on) 0.95f else 0.12f), RoundedCornerShape(10.dp))
                            .clickable {
                                haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
                                onPick(finish.name)
                            },
                    )
                    Spacer(Modifier.height(8.dp))
                    Text(
                        finish.label,
                        color = Color.White.copy(alpha = if (on) 1f else 0.55f),
                        fontSize = 12.sp,
                        fontWeight = if (on) FontWeight.Bold else FontWeight.Medium,
                    )
                }
            }
        }
    }
}

/** two rainbow sliders for the "Yours" finish's colours, and a switch to make them flow */
@Composable
private fun CustomFinishEditor(custom: CustomFinish, onChange: (CustomFinish) -> Unit, onDone: (CustomFinish) -> Unit) {
    val latest by rememberUpdatedState(custom)
    Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.padding(top = 2.dp)) {
        HueSlider(
            title = "Top colour",
            hue = custom.hueTop,
            swatch = { hsl(it, 0.62f, 0.42f) },
            onHue = { onChange(latest.copy(hueTop = it)) },
            onDone = { onDone(latest) },
        )
        HueSlider(
            title = "Bottom colour",
            hue = custom.hueBottom,
            swatch = { hsl(it, 0.62f, 0.2f) },
            onHue = { onChange(latest.copy(hueBottom = it)) },
            onDone = { onDone(latest) },
        )
        LabToggleRow(
            title = "Make it flow",
            subtitle = "The two colours slowly turn round the card. Stays still in smooth mode",
            checked = custom.live,
            onCheckedChange = { live ->
                val next = latest.copy(live = live)
                onChange(next)
                onDone(next)
            },
        )
    }
}

/** a rounded rainbow track with a thumb in the picked colour; drag or tap anywhere on it */
@Composable
private fun HueSlider(title: String, hue: Float, swatch: (Float) -> Color, onHue: (Float) -> Unit, onDone: () -> Unit) {
    val haptic = LocalHapticFeedback.current
    val currentOnHue by rememberUpdatedState(onHue)
    val currentOnDone by rememberUpdatedState(onDone)
    Column {
        Text(title, color = Color.White.copy(alpha = 0.5f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(8.dp))
        Box(
            Modifier
                .fillMaxWidth()
                .height(30.dp)
                .pointerInput(Unit) {
                    detectTapGestures { at ->
                        currentOnHue((at.x / size.width).coerceIn(0f, 1f) * 360f)
                        haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        currentOnDone()
                    }
                }
                .pointerInput(Unit) {
                    detectHorizontalDragGestures(
                        onDragEnd = { currentOnDone() },
                        onDragCancel = { currentOnDone() },
                    ) { change, _ ->
                        change.consume()
                        currentOnHue((change.position.x / size.width).coerceIn(0f, 1f) * 360f)
                    }
                }
                .drawWithCache {
                    val track = Brush.horizontalGradient(List(13) { swatch(it * 30f) })
                    val trackHeight = size.height * 0.42f
                    val trackTop = (size.height - trackHeight) / 2f
                    val thumb = size.height / 2f
                    onDrawBehind {
                        drawRoundRect(track, topLeft = Offset(0f, trackTop), size = Size(size.width, trackHeight), cornerRadius = CornerRadius(trackHeight / 2f))
                        val x = (hue / 360f * size.width).coerceIn(thumb, size.width - thumb)
                        drawCircle(Color.White, radius = thumb, center = Offset(x, size.height / 2f))
                        drawCircle(swatch(hue), radius = thumb - 3.dp.toPx(), center = Offset(x, size.height / 2f))
                    }
                },
        )
    }
}
