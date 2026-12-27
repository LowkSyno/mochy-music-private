// DeviceStage.kt

package com.mochyy.mochymusic.ui.screens.devices

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitHorizontalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.horizontalDrag
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.link.DeviceKind
import com.mochyy.mochymusic.link.remote.RemoteNow
import com.mochyy.mochymusic.link.remote.RemoteTarget
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.friends.rememberSmooth
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.squarable
import com.mochyy.mochymusic.utils.makeTimeString
import androidx.compose.foundation.shape.RoundedCornerShape
import kotlin.math.PI
import kotlin.math.sin

internal val TileGrey = Color.White.copy(alpha = 0.07f)
private val StageShape by squarable { RoundedCornerShape(28.dp) }
private val StageNight = Color(0xFF17131F)

// the buttons of the remote at the top of the sheet
@Stable
internal class RemoteDo(
    val toggle: () -> Unit = {},
    val next: () -> Unit = {},
    val previous: () -> Unit = {},
    val seek: (Long) -> Unit = {},
    val volume: (Float) -> Unit = {},
    val bringHere: () -> Unit = {},
    val stop: () -> Unit = {},
)

// the room behind the devices: the song's own colours, or our purple and pink while nothing plays
@Composable
private fun Modifier.stageRoom(song: ScreenSong?): Modifier {
    val haze = remember(song) { song?.haze?.asImageBitmap() }
    return clip(StageShape).drawBehind {
        drawRect(StageNight)
        if (haze != null) {
            drawImage(haze, dstSize = IntSize(size.width.toInt() + 1, size.height.toInt() + 1), alpha = 0.55f)
        } else {
            drawRect(Brush.radialGradient(listOf(Color(0xFF7B5CFF).copy(alpha = 0.55f), Color.Transparent), Offset(size.width * 0.2f, 0f), size.width * 0.8f))
            drawRect(Brush.radialGradient(listOf(Color(0xFFFF4F9A).copy(alpha = 0.45f), Color.Transparent), Offset(size.width, size.height * 0.35f), size.width * 0.75f))
        }
        drawRect(Brush.verticalGradient(0f to Color.Transparent, 0.45f to StageNight.copy(alpha = 0.25f), 1f to StageNight.copy(alpha = 0.92f)))
    }
}

// 0 to 1 over and over while something moves; one still value in smooth mode
@Composable
private fun rememberLoop(on: Boolean, millis: Int): State<Float> {
    if (!on) return remember { mutableFloatStateOf(0f) }
    return rememberInfiniteTransition(label = "stage").animateFloat(0f, 1f, infiniteRepeatable(tween(millis, easing = LinearEasing), RepeatMode.Restart), label = "stageLoop")
}

// what linking is for, shown instead of told: the song on this phone playing on every screen around it
@Composable
internal fun DevicesStage(song: ScreenSong?, playing: Boolean) {
    val smooth = rememberSmooth()
    val float = rememberLoop(!smooth, 6_000)
    val rings = rememberLoop(!smooth && playing, 2_600)
    Column(Modifier.fillMaxWidth().stageRoom(song), horizontalAlignment = Alignment.CenterHorizontally) {
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            // a narrow phone, or one with everything set to big, gets the same picture smaller instead of cut off
            val fit = (maxWidth / 336.dp).coerceIn(0.5f, 1f)
            Box(
                Modifier.fillMaxWidth().height(224.dp * fit).drawBehind {
                    // sound rolling out from the phone while music plays
                    if (!smooth && playing) {
                        val from = Offset(size.width / 2 + 104.dp.toPx() * fit, 150.dp.toPx() * fit)
                        repeat(3) { i ->
                            val t = (rings.value + i / 3f) % 1f
                            drawCircle(Color.White.copy(alpha = 0.22f * (1f - t)), (40.dp.toPx() + 230.dp.toPx() * t) * fit, from, style = Stroke(1.5.dp.toPx()))
                        }
                    }
                },
            ) {
                Standing(DeviceKind.Tv, 212.dp * fit, x = (-4).dp * fit, y = 2.dp * fit, order = 0, song, float)
                Standing(DeviceKind.Tablet, 136.dp * fit, x = (-104).dp * fit, y = 80.dp * fit, order = 1, song, float)
                Standing(DeviceKind.Phone, 128.dp * fit, x = 104.dp * fit, y = 90.dp * fit, order = 2, song, float)
            }
        }
        Text(
            stringResource(R.string.devices_stage_title),
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Bold,
            fontSize = 22.sp,
            lineHeight = 26.sp,
            letterSpacing = (-0.5).sp,
            color = Color.White,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = 20.dp),
        )
        Spacer(Modifier.height(5.dp))
        Text(
            stringResource(R.string.devices_stage_detail),
            fontFamily = InterFontFamily,
            fontSize = 13.sp,
            lineHeight = 18.sp,
            color = Color.White.copy(alpha = 0.72f),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(horizontal = 26.dp),
        )
        Spacer(Modifier.height(22.dp))
    }
}

// one device on the stage: it pops up in its turn, then floats a little
@Composable
private fun BoxScope.Standing(kind: DeviceKind, size: Dp, x: Dp, y: Dp, order: Int, song: ScreenSong?, float: State<Float>) {
    val smooth = rememberSmooth()
    val up = remember { Animatable(if (smooth) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (smooth) return@LaunchedEffect
        kotlinx.coroutines.delay(120L + order * 90L)
        up.animateTo(1f, spring(dampingRatio = 0.62f, stiffness = 260f))
    }
    val drift = with(LocalDensity.current) { 3.dp.toPx() }
    val rise = with(LocalDensity.current) { 46.dp.toPx() }
    DevicePicture(
        kind,
        Modifier
            .align(Alignment.TopCenter)
            .offset(x, y)
            .size(size)
            .graphicsLayer {
                val shown = up.value
                alpha = shown.coerceIn(0f, 1f)
                scaleX = 0.8f + 0.2f * shown
                scaleY = scaleX
                translationY = rise * (1f - shown) + drift * sin((float.value + order * 0.31f) * 2f * PI.toFloat())
            },
        song = song,
    )
}

// the steered device up close with its song on its screen, and everything a remote needs under it
@Composable
internal fun RemoteStage(target: RemoteTarget, now: RemoteNow?, song: ScreenSong?, reachable: Boolean, actions: RemoteDo) {
    val float = rememberLoop(!rememberSmooth(), 6_000)
    val playing = now?.playing == true
    Column(Modifier.fillMaxWidth().stageRoom(song).padding(horizontal = 20.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().height(if (target.kind.isTv) 190.dp else 182.dp)) {
            Standing(target.kind, if (target.kind.isTv) 212.dp else 172.dp, 0.dp, if (target.kind.isTv) (-8).dp else 6.dp, 0, song, float)
        }
        Text(
            stringResource(if (playing) R.string.tv_menu_sent else R.string.remote_controlling, target.name),
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.SemiBold,
            fontSize = 13.sp,
            color = Color.White.copy(alpha = 0.72f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(4.dp))
        Text(
            when {
                !reachable -> stringResource(R.string.remote_unreachable)
                now == null -> stringResource(R.string.remote_connecting)
                now.song == null -> stringResource(R.string.devices_remote_empty)
                else -> now.song.title
            },
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Bold,
            fontSize = if (reachable && now?.song != null) 22.sp else 16.sp,
            lineHeight = if (reachable && now?.song != null) 26.sp else 21.sp,
            letterSpacing = (-0.4).sp,
            color = Color.White,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        val artists = now?.song?.artists?.joinToString { it.name }
        if (reachable && !artists.isNullOrEmpty()) {
            Text(artists, fontFamily = InterFontFamily, fontSize = 14.sp, color = Color.White.copy(alpha = 0.72f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }

        if (reachable && now?.song != null) {
            Spacer(Modifier.height(16.dp))
            // the device is asked every second, which is also what moves this along
            val at = now.positionAt(System.currentTimeMillis())
            if (now.duration > 0) {
                SlideBar(
                    value = at.toFloat() / now.duration,
                    label = stringResource(R.string.devices_song_place),
                    live = false,
                ) { actions.seek((it * now.duration).toLong()) }
                Row(Modifier.fillMaxWidth()) {
                    TimeText(at, Modifier.weight(1f))
                    TimeText(now.duration, Modifier)
                }
            }
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(26.dp), verticalAlignment = Alignment.CenterVertically) {
                RemoteKey(R.drawable.skip_previous, R.string.remote_previous, 50.dp, false, actions.previous)
                RemoteKey(if (playing) R.drawable.pause else R.drawable.play, R.string.remote_play_pause, 68.dp, true, actions.toggle)
                RemoteKey(R.drawable.skip_next, R.string.remote_next, 50.dp, false, actions.next)
            }
            if (now.volume != null) {
                Spacer(Modifier.height(16.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(painterResource(R.drawable.volume_down), contentDescription = null, tint = Muted, modifier = Modifier.size(18.dp))
                    Box(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                        SlideBar(now.volume, stringResource(R.string.devices_volume), live = true, onChange = actions.volume)
                    }
                    Icon(painterResource(R.drawable.volume_up), contentDescription = null, tint = Muted, modifier = Modifier.size(18.dp))
                }
            }
        }
        Spacer(Modifier.height(18.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            if (reachable && now?.song != null) StageButton(stringResource(R.string.devices_bring_here), Modifier.weight(1f), actions.bringHere)
            StageButton(stringResource(R.string.remote_stop), Modifier.weight(1f), actions.stop)
        }
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun TimeText(millis: Long, modifier: Modifier) {
    Text(makeTimeString(millis), modifier, fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 11.sp, color = Color.White.copy(alpha = 0.6f))
}

@Composable
private fun RemoteKey(icon: Int, label: Int, size: Dp, main: Boolean, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        Modifier
            .pressBounce(interaction, pressedScale = 0.88f)
            .size(size)
            .clip(CircleShape)
            .background(if (main) Color.White else Color.White.copy(alpha = 0.14f))
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), contentDescription = stringResource(label), tint = if (main) Color.Black else Color.White, modifier = Modifier.size(size * 0.48f))
    }
}

@Composable
private fun StageButton(text: String, modifier: Modifier, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier
            .pressBounce(interaction, pressedScale = 0.96f)
            .height(44.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.16f))
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, onClick = onClick)
            .padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

// a thin line to drag sideways; live sends every move (volume), otherwise only where the finger lets go (the song's place)
@Composable
private fun SlideBar(value: Float, label: String, live: Boolean, onChange: (Float) -> Unit) {
    var held by remember { mutableStateOf<Float?>(null) }
    val change by rememberUpdatedState(onChange)
    val shown = (held ?: value).coerceIn(0f, 1f)
    Box(
        Modifier
            .fillMaxWidth()
            .height(28.dp)
            .semantics {
                contentDescription = label
                progressBarRangeInfo = androidx.compose.ui.semantics.ProgressBarRangeInfo(shown, 0f..1f)
                setProgress { change(it.coerceIn(0f, 1f)); true }
            }
            .pointerInput(live) {
                awaitEachGesture {
                    fun at(x: Float) = (x / size.width).coerceIn(0f, 1f)
                    val down = awaitFirstDown()
                    // an up or down swipe is left to the page, so scrolling past never changes the volume
                    val drag = awaitHorizontalTouchSlopOrCancellation(down.id) { change, _ -> change.consume() }
                    if (drag == null) {
                        val up = currentEvent.changes.firstOrNull { it.id == down.id }
                        if (up != null && !up.pressed && !up.isConsumed) change(at(up.position.x))
                        return@awaitEachGesture
                    }
                    held = at(drag.position.x)
                    if (live) change(at(drag.position.x))
                    horizontalDrag(drag.id) {
                        it.consume()
                        held = at(it.position.x)
                        if (live) change(at(it.position.x))
                    }
                    if (!live) held?.let(change)
                    held = null
                }
            }
            .drawBehind {
                val thick = (if (held != null) 8.dp else 5.dp).toPx()
                val top = (size.height - thick) / 2
                val round = CornerRadius(thick / 2)
                drawRoundRect(Color.White.copy(alpha = 0.22f), Offset(0f, top), Size(size.width, thick), round)
                drawRoundRect(Color.White, Offset(0f, top), Size((size.width * shown).coerceAtLeast(thick), thick), round)
            },
    )
}
