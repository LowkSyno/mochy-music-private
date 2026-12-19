// the tap to share screens. sending: the song's cover floats in the middle with rings rippling out of it while it waits
// for the other phone; when that phone has read the link the rings blow out in a shockwave, sparks fly, a check
// pops in and it closes itself. receiving: when re:play is opened by a tap, rings rush in to the middle and the song
// that just came over pops up. the waiting ripple only runs while the screen is open, and closes after two minutes

package com.mochyy.mochymusic.ui.player.share.tap

import android.content.ComponentName
import android.nfc.NfcAdapter
import android.nfc.cardemulation.CardEmulation
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.share.tap.TapShare
import com.mochyy.mochymusic.share.tap.TapShareService
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.cos
import kotlin.math.sin

private val TapColors = listOf(Color(0xFFFF4D8D), Color(0xFFFFB03C), Color(0xFF7B5CFF), Color(0xFF00B8FF))

/** opens and closes the tap screens; the player menu calls [open], a tapped-in link calls [received] */
object TapShareUi {
    internal var song by mutableStateOf<MediaMetadata?>(null)
        private set
    internal var receivedAt by mutableLongStateOf(0L)
        private set

    /** this phone can act as a sticker: it has nfc with card emulation */
    fun available(context: android.content.Context): Boolean =
        context.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)

    fun open(song: MediaMetadata) {
        this.song = song
    }

    internal fun close() {
        song = null
        TapShare.stop()
    }

    fun received() {
        receivedAt = System.currentTimeMillis()
    }

    internal fun resetReceived() {
        receivedAt = 0L
    }
}

/** sits over the whole app; draws whichever tap screen is up */
@Composable
fun TapShareHost() {
    TapShareUi.song?.let { TapSendScreen(it) }
    val at = TapShareUi.receivedAt
    if (at != 0L) TapReceivedScreen(at)
}

@Composable
private fun TapSendScreen(song: MediaMetadata) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val nfc = remember { NfcAdapter.getDefaultAdapter(context) }
    val nfcOn = nfc?.isEnabled == true
    var sent by remember { mutableStateOf(false) }
    val burst = remember { Animatable(0f) }
    val pop = remember { Animatable(0f) }
    val enter = remember { Animatable(0f) }

    // the link goes on the "sticker" while this screen is up, and this app answers before any other that claims stickers
    DisposableEffect(song.id) {
        TapShare.offer(TapShare.songUrl(song.id))
        val activity = context as? android.app.Activity
        val emulation = nfc?.let { runCatching { CardEmulation.getInstance(it) }.getOrNull() }
        if (activity != null) runCatching { emulation?.setPreferredService(activity, ComponentName(context, TapShareService::class.java)) }
        onDispose {
            TapShare.stop()
            if (activity != null) runCatching { emulation?.unsetPreferredService(activity) }
        }
    }
    LaunchedEffect(Unit) { enter.animateTo(1f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessLow)) }
    LaunchedEffect(Unit) {
        delay(120_000L)
        TapShareUi.close()
    }
    LaunchedEffect(song.id) {
        TapShare.delivered.collect {
            if (sent) return@collect
            sent = true
            haptic.performHapticFeedback(HapticFeedbackType.Confirm)
            launch { burst.animateTo(1f, tween(1100, easing = FastOutSlowInEasing)) }
            launch {
                pop.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = Spring.StiffnessMediumLow))
            }
            delay(180)
            haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
            delay(2_200)
            TapShareUi.close()
        }
    }
    BackHandler { TapShareUi.close() }

    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer { alpha = enter.value.coerceIn(0f, 1f) }
            .background(Color.Black.copy(alpha = 0.92f))
            .clickable(remember { MutableInteractionSource() }, indication = null) {},
        contentAlignment = Alignment.Center,
    ) {
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
            AsyncImage(
                model = song.thumbnailUrl?.resize(600, 600),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().graphicsLayer { alpha = 0.45f }.blur(80.dp),
            )
        }
        // the rings: rippling out while it waits, one big shockwave and sparks once it's sent
        WaitingRings(running = !sent, Modifier.size(420.dp))
        Shockwave(progress = { burst.value }, Modifier.size(520.dp))

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Box(contentAlignment = Alignment.Center) {
                AsyncImage(
                    model = song.thumbnailUrl?.resize(720, 720),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(190.dp)
                        .graphicsLayer {
                            val e = enter.value
                            val p = pop.value
                            val s = 0.8f + 0.2f * e + 0.12f * sin(p * Math.PI.toFloat())
                            scaleX = s
                            scaleY = s
                            rotationZ = (1f - e) * -8f
                        }
                        .clip(RoundedCornerShape(30.dp))
                        .background(Color.White.copy(alpha = 0.1f)),
                )
                if (sent) {
                    Box(
                        Modifier
                            .align(Alignment.BottomEnd)
                            .graphicsLayer {
                                scaleX = pop.value
                                scaleY = pop.value
                                translationX = 14.dp.toPx()
                                translationY = 14.dp.toPx()
                            }
                            .size(54.dp)
                            .clip(CircleShape)
                            .background(Brush.linearGradient(listOf(Color(0xFF34E089), Color(0xFF00B8FF)))),
                        contentAlignment = Alignment.Center,
                    ) { Text("✓", fontSize = 26.sp, fontWeight = FontWeight.Black, color = Color.White) }
                }
            }
            Spacer(Modifier.height(34.dp))
            Text(
                when {
                    sent -> "Sent! 🔥"
                    !nfcOn -> "Turn on NFC first"
                    else -> "Tap phones to share"
                },
                fontSize = 28.sp,
                fontWeight = FontWeight.Black,
                color = Color.White,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(8.dp))
            Text(
                when {
                    sent -> "${song.title} is on their phone now"
                    !nfcOn -> "Settings → Connected devices → NFC, then come back here"
                    else -> "Hold the back of your phone against theirs. Their screen has to be on and unlocked"
                },
                fontSize = 14.sp,
                color = Color.White.copy(alpha = 0.65f),
                textAlign = TextAlign.Center,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 40.dp),
            )
            Spacer(Modifier.height(10.dp))
            Text(
                "${song.title} · ${song.artists.joinToString(", ") { it.name }}",
                fontSize = 12.sp,
                color = Color.White.copy(alpha = 0.4f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 40.dp),
            )
            Spacer(Modifier.height(36.dp))
            if (!sent) {
                Text(
                    if (nfcOn) "Cancel" else "Open NFC settings",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Color.White,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.12f))
                        .clickable {
                            if (nfcOn) {
                                TapShareUi.close()
                            } else {
                                scope.launch {
                                    runCatching {
                                        context.startActivity(android.content.Intent(android.provider.Settings.ACTION_NFC_SETTINGS))
                                    }
                                }
                            }
                        }
                        .padding(horizontal = 28.dp, vertical = 12.dp),
                )
            }
        }
    }
}

/** three rings in the tap colours, each growing out of the cover and fading, one after another */
@Composable
private fun WaitingRings(running: Boolean, modifier: Modifier) {
    if (!running) return
    val transition = rememberInfiniteTransition(label = "tapRings")
    val t by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(2400, easing = LinearEasing), RepeatMode.Restart), label = "tapRingsT")
    Canvas(modifier) {
        val c = Offset(size.width / 2f, size.height / 2f)
        val minR = 105.dp.toPx()
        val maxR = size.minDimension / 2f
        repeat(3) { i ->
            val p = (t + i / 3f) % 1f
            val r = minR + (maxR - minR) * p
            drawCircle(
                brush = Brush.sweepGradient(TapColors + TapColors.first(), c),
                radius = r,
                center = c,
                alpha = (1f - p) * 0.7f,
                style = Stroke(width = (3.dp.toPx() * (1f - p)) + 1f),
            )
        }
    }
}

/** the sent moment: a fast ring blowing out to the edges and sparks flying off in every direction */
@Composable
private fun Shockwave(progress: () -> Float, modifier: Modifier) {
    val sparks = remember {
        val random = java.util.Random(7)
        List(36) { Triple(random.nextFloat() * 6.283f, 0.55f + random.nextFloat() * 0.45f, TapColors[it % TapColors.size]) }
    }
    Canvas(modifier) {
        val p = progress()
        if (p <= 0f || p >= 1f) return@Canvas
        val c = Offset(size.width / 2f, size.height / 2f)
        val maxR = size.minDimension / 2f
        val ring = FastOutSlowInEasing.transform(p)
        drawCircle(
            brush = Brush.sweepGradient(TapColors + TapColors.first(), c),
            radius = 95.dp.toPx() + (maxR - 95.dp.toPx()) * ring,
            center = c,
            alpha = (1f - p),
            style = Stroke(width = 14.dp.toPx() * (1f - p) + 1f),
        )
        drawCircle(Color.White.copy(alpha = 0.35f * (1f - p) * (1f - p)), 95.dp.toPx() + 60.dp.toPx() * ring, c)
        sparks.forEach { (angle, speed, color) ->
            val d = 100.dp.toPx() + maxR * speed * ring
            drawCircle(color.copy(alpha = (1f - p)), 4.dp.toPx() * (1f - p * 0.6f), Offset(c.x + cos(angle) * d, c.y + sin(angle) * d))
        }
    }
}

/** opened by a tap: rings rush in to the middle and the song that came over pops up, then it all fades away */
@Composable
private fun TapReceivedScreen(at: Long) {
    val haptic = LocalHapticFeedback.current
    val metadata = LocalPlayerConnection.current?.mediaMetadata?.collectAsStateValue()
    val rush = remember(at) { Animatable(0f) }
    val pop = remember(at) { Animatable(0f) }
    val fade = remember(at) { Animatable(1f) }
    LaunchedEffect(at) {
        haptic.performHapticFeedback(HapticFeedbackType.Confirm)
        rush.animateTo(1f, tween(700, easing = FastOutSlowInEasing))
        haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
        pop.animateTo(1f, spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMediumLow))
        delay(1_700)
        fade.animateTo(0f, tween(450))
        TapShareUi.resetReceived()
    }
    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer { alpha = fade.value }
            .background(Color.Black.copy(alpha = 0.85f))
            .clickable(remember { MutableInteractionSource() }, indication = null) { TapShareUi.resetReceived() },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.size(460.dp)) {
            val c = Offset(size.width / 2f, size.height / 2f)
            val maxR = size.minDimension / 2f
            val p = rush.value
            repeat(3) { i ->
                val local = ((p * 1.4f) - i * 0.2f).coerceIn(0f, 1f)
                if (local <= 0f || local >= 1f) return@repeat
                val r = maxR - (maxR - 60.dp.toPx()) * FastOutSlowInEasing.transform(local)
                drawCircle(
                    brush = Brush.sweepGradient(TapColors + TapColors.first(), c),
                    radius = r,
                    center = c,
                    alpha = local,
                    style = Stroke(width = 3.dp.toPx() + 6.dp.toPx() * local),
                )
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            AsyncImage(
                model = metadata?.thumbnailUrl?.resize(600, 600),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(170.dp)
                    .graphicsLayer {
                        scaleX = pop.value
                        scaleY = pop.value
                        rotationZ = (1f - pop.value) * 12f
                    }
                    .clip(RoundedCornerShape(28.dp))
                    .background(Brush.linearGradient(TapColors)),
            )
            Spacer(Modifier.height(26.dp))
            Text(
                "Tapped in 🤝",
                fontSize = 26.sp,
                fontWeight = FontWeight.Black,
                color = Color.White,
                modifier = Modifier.graphicsLayer { alpha = pop.value.coerceIn(0f, 1f) },
            )
            Spacer(Modifier.height(6.dp))
            Text(
                metadata?.let { "${it.title} · ${it.artists.joinToString(", ") { a -> a.name }}" } ?: "Loading the song…",
                fontSize = 14.sp,
                color = Color.White.copy(alpha = 0.65f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 40.dp).graphicsLayer { alpha = pop.value.coerceIn(0f, 1f) },
            )
        }
    }
}

@Composable
private fun <T> kotlinx.coroutines.flow.StateFlow<T>.collectAsStateValue(): T {
    val v by this.collectAsState()
    return v
}
