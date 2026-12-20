// the tap to share screens. sending: the song's cover floats in the middle with rings rippling out of it while it waits
// for the other phone; when that phone has read the link the rings blow out in a shockwave, sparks fly, a check
// pops in and it closes itself. receiving: when re:play is opened by a tap, rings rush in to the middle and the song
// that just came over pops up. the waiting ripple only runs while the screen is open, and closes after two minutes
// act 2: the colours come from the cover, a record spins out from behind it while it waits, a little drawing shows
// the two phones meeting, and after a send it can go straight to another phone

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
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Contactless
import androidx.compose.material.icons.rounded.Nfc
import androidx.compose.material3.Icon
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.graphics.toArgb
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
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

/** what the tap screen holds: the link on the "sticker" and how the screen shows it (a song, or you to add as a friend) */
internal data class TapOffer(
    val key: String,
    val url: String,
    val title: String,
    val subtitle: String,
    val cover: Any?,
    val onRecord: Boolean,
    val sentTitle: String,
    val sentBody: String,
    /** shown in place of the cover: your re:play id card when you're the one being added */
    val card: (@Composable () -> Unit)? = null,
)

/** opens and closes the tap screens; the player menu calls [open], a tapped-in link calls [received] */
object TapShareUi {
    internal var offer by mutableStateOf<TapOffer?>(null)
        private set
    internal var receivedAt by mutableLongStateOf(0L)
        private set

    /** this phone can act as a sticker: it has nfc with card emulation */
    fun available(context: android.content.Context): Boolean =
        context.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)

    fun open(song: MediaMetadata) {
        offer = TapOffer(
            key = "song:${song.id}",
            url = TapShare.songUrl(song.id),
            title = song.title,
            subtitle = song.artists.joinToString(", ") { it.name },
            cover = song.thumbnailUrl,
            onRecord = true,
            sentTitle = "It's on their phone",
            sentBody = "Re:Play opens it if they have it, if not it plays on YouTube Music",
        )
    }

    /** puts your add-friend link on the "sticker": their re:play opens it and sends you a friend request */
    fun openFriend(username: String, displayName: String, link: String, avatar: Any?, card: (@Composable () -> Unit)? = null) {
        offer = TapOffer(
            key = "friend:$link",
            url = link,
            title = displayName.ifBlank { "@$username" },
            subtitle = "Tap phones to add @$username",
            cover = avatar,
            onRecord = false,
            sentTitle = "Friend request on its way 🤝",
            sentBody = "Their Re:Play sends it as soon as it opens. They need Re:Play and a friends profile",
            card = card,
        )
    }

    internal fun close() {
        offer = null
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
    TapShareUi.offer?.let { TapSendScreen(it) }
    val at = TapShareUi.receivedAt
    if (at != 0L) TapReceivedScreen(at)
}

@Composable
private fun TapSendScreen(song: TapOffer) {
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val nfc = remember { NfcAdapter.getDefaultAdapter(context) }
    // checked again each time someone comes back from the nfc settings
    var nfcOn by remember { mutableStateOf(nfc?.isEnabled == true) }
    LifecycleResumeEffect(Unit) {
        nfcOn = nfc?.isEnabled == true
        onPauseOrDispose { }
    }
    var sent by remember { mutableStateOf(false) }
    var sentCount by remember { mutableIntStateOf(0) }
    // bumped by "send to another", which puts the link back on for a fresh two minutes
    var round by remember { mutableIntStateOf(0) }
    var offeredAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
    val burst = remember { Animatable(0f) }
    val pop = remember { Animatable(0f) }
    val enter = remember { Animatable(0f) }
    val colors = rememberTapColors(song.cover as? String)

    // the link goes on the "sticker" while this screen is up, and this app answers before any other that claims stickers
    DisposableEffect(song.key) {
        val activity = context as? android.app.Activity
        val emulation = nfc?.let { runCatching { CardEmulation.getInstance(it) }.getOrNull() }
        if (activity != null) runCatching { emulation?.setPreferredService(activity, ComponentName(context, TapShareService::class.java)) }
        onDispose {
            TapShare.stop()
            if (activity != null) runCatching { emulation?.unsetPreferredService(activity) }
        }
    }
    LaunchedEffect(song.key, round) {
        TapShare.offer(song.url)
        offeredAt = System.currentTimeMillis()
    }
    LaunchedEffect(Unit) { enter.animateTo(1f, spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessLow)) }
    // closes itself once the link has gone stale, or a little while after a send nobody followed up
    LaunchedEffect(round, sent) {
        delay(if (sent) 6_000L else TapWindowMs)
        TapShareUi.close()
    }
    LaunchedEffect(song.key) {
        TapShare.delivered.collect {
            if (sent) return@collect
            sent = true
            sentCount++
            haptic.performHapticFeedback(HapticFeedbackType.Confirm)
            burst.snapTo(0f)
            pop.snapTo(0f)
            launch { burst.animateTo(1f, tween(1100, easing = FastOutSlowInEasing)) }
            launch { pop.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = Spring.StiffnessMediumLow)) }
            delay(180)
            haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
        }
    }
    BackHandler { TapShareUi.close() }

    val waiting = !sent && nfcOn
    Box(
        Modifier
            .fillMaxSize()
            .graphicsLayer { alpha = enter.value.coerceIn(0f, 1f) }
            .background(Color.Black)
            .clickable(remember { MutableInteractionSource() }, indication = null) {},
    ) {
        TapBackdrop(song.cover, colors)

        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.systemBars)
                .padding(horizontal = 24.dp, vertical = 12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                StatusPill(
                    text = when {
                        sent -> if (sentCount > 1) "SENT TO $sentCount PHONES" else "SENT"
                        !nfcOn -> "NFC IS OFF"
                        else -> "READY TO TAP"
                    },
                    color = when {
                        sent -> Color(0xFF34E089)
                        !nfcOn -> Color(0xFFFF5A5F)
                        else -> colors.first()
                    },
                    live = waiting,
                )
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.1f))
                        .clickable { TapShareUi.close() },
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Rounded.Close, contentDescription = "Close", tint = Color.White, modifier = Modifier.size(20.dp)) }
            }

            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                WaitingRings(running = waiting, colors = colors, modifier = Modifier.size(420.dp))
                Shockwave(progress = { burst.value }, colors = colors, modifier = Modifier.size(540.dp))
                val card = song.card
                if (card != null) Box(
                    Modifier.fillMaxWidth().graphicsLayer {
                        val e = enter.value
                        val s = 0.85f + 0.15f * e + 0.08f * sin(pop.value * Math.PI.toFloat())
                        scaleX = s
                        scaleY = s
                        alpha = e.coerceIn(0f, 1f)
                    },
                ) { card() } else CoverOnRecord(song.cover, spinning = waiting, enter = { enter.value }, pop = { pop.value }, record = song.onRecord, initial = song.title)
                if (sent) {
                    Box(
                        Modifier
                            .graphicsLayer {
                                scaleX = pop.value
                                scaleY = pop.value
                                translationX = 82.dp.toPx()
                                translationY = 82.dp.toPx()
                            }
                            .size(58.dp)
                            .clip(CircleShape)
                            .background(Brush.linearGradient(listOf(Color(0xFF34E089), Color(0xFF00B8FF)))),
                        contentAlignment = Alignment.Center,
                    ) { Icon(Icons.Rounded.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(32.dp)) }
                }
            }

            Text(
                song.title,
                fontSize = 26.sp,
                fontWeight = FontWeight.Black,
                color = Color.White,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(4.dp))
            Text(
                song.subtitle,
                fontSize = 15.sp,
                color = Color.White.copy(alpha = 0.6f),
                textAlign = TextAlign.Center,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(22.dp))

            HintCard(colors) {
                when {
                    sent -> {
                        HintText(song.sentTitle, song.sentBody)
                    }
                    !nfcOn -> {
                        HintText("Turn on NFC first", "Settings › Connected devices › NFC, then come back here")
                    }
                    else -> {
                        PhonesTouching(colors, Modifier.size(width = 74.dp, height = 56.dp))
                        Spacer(Modifier.size(14.dp))
                        Column(Modifier.weight(1f)) {
                            Text("Hold the backs together", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White)
                            Spacer(Modifier.height(2.dp))
                            Text("Their screen has to be on and unlocked", fontSize = 13.sp, color = Color.White.copy(alpha = 0.6f))
                            Spacer(Modifier.height(10.dp))
                            TimeLeftBar(offeredAt, colors)
                        }
                    }
                }
            }
            Spacer(Modifier.height(16.dp))

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                when {
                    sent -> {
                        TapButton("Done", primary = false, modifier = Modifier.weight(1f)) { TapShareUi.close() }
                        TapButton("Send to another", primary = true, colors = colors, modifier = Modifier.weight(1.4f)) {
                            sent = false
                            round++
                            haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
                            scope.launch { burst.snapTo(0f); pop.snapTo(0f) }
                        }
                    }
                    !nfcOn -> {
                        TapButton("Cancel", primary = false, modifier = Modifier.weight(1f)) { TapShareUi.close() }
                        TapButton("Open NFC settings", primary = true, colors = colors, modifier = Modifier.weight(1.4f)) {
                            runCatching { context.startActivity(android.content.Intent(android.provider.Settings.ACTION_NFC_SETTINGS)) }
                        }
                    }
                    else -> TapButton("Cancel", primary = false, modifier = Modifier.fillMaxWidth()) { TapShareUi.close() }
                }
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}

private const val TapWindowMs = 120_000L

/** four lively shades around the cover's own colour, or the tap colours until it's been sampled */
@Composable
private fun rememberTapColors(url: String?): List<Color> {
    val base by rememberCoverThemeColor(url)
    return remember(base) {
        val c = base ?: return@remember TapColors
        val hsl = FloatArray(3)
        androidx.core.graphics.ColorUtils.colorToHSL(c.toArgb(), hsl)
        // a grey cover stays the tap colours, a hue of nothing would make every ring the same dull grey
        if (hsl[1] < 0.12f) return@remember TapColors
        listOf(0f, 38f, -34f, 80f).map { shift ->
            val h = ((hsl[0] + shift) % 360f + 360f) % 360f
            Color(androidx.core.graphics.ColorUtils.HSLToColor(floatArrayOf(h, 0.82f, 0.62f)))
        }
    }
}

/** the cover blurred huge behind everything, with the colours glowing up from the bottom */
@Composable
private fun TapBackdrop(url: Any?, colors: List<Color>) {
    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
        AsyncImage(
            model = (url as? String)?.resize(400, 400) ?: url,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().graphicsLayer { alpha = 0.5f }.blur(90.dp),
        )
    }
    val transition = rememberInfiniteTransition(label = "tapGlow")
    val drift by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(7000, easing = LinearEasing), RepeatMode.Reverse), label = "tapGlowT")
    Canvas(Modifier.fillMaxSize()) {
        drawRect(Color.Black.copy(alpha = 0.55f))
        drawCircle(
            Brush.radialGradient(
                listOf(colors[0].copy(alpha = 0.45f), Color.Transparent),
                center = Offset(size.width * (0.2f + 0.6f * drift), size.height * 1.02f),
                radius = size.width * 1.1f,
            ),
            radius = size.width * 1.1f,
            center = Offset(size.width * (0.2f + 0.6f * drift), size.height * 1.02f),
        )
        drawCircle(
            Brush.radialGradient(
                listOf(colors[2].copy(alpha = 0.3f), Color.Transparent),
                center = Offset(size.width * (0.9f - 0.5f * drift), size.height * 0.1f),
                radius = size.width * 0.8f,
            ),
            radius = size.width * 0.8f,
            center = Offset(size.width * (0.9f - 0.5f * drift), size.height * 0.1f),
        )
    }
}

/** the cover floating on top of a record that peeks out the side and spins while it waits */
@Composable
private fun CoverOnRecord(url: Any?, spinning: Boolean, enter: () -> Float, pop: () -> Float, record: Boolean = true, initial: String = "") {
    val transition = rememberInfiniteTransition(label = "tapRecord")
    val spin by transition.animateFloat(0f, 360f, infiniteRepeatable(tween(3600, easing = LinearEasing)), label = "tapSpin")
    val bob by transition.animateFloat(-1f, 1f, infiniteRepeatable(tween(2600, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "tapBob")
    val slide = remember { Animatable(0f) }
    LaunchedEffect(spinning) { slide.animateTo(if (spinning) 1f else 0.35f, spring(dampingRatio = 0.75f, stiffness = Spring.StiffnessLow)) }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.graphicsLayer {
            val e = enter()
            val p = pop()
            val s = 0.8f + 0.2f * e + 0.12f * sin(p * Math.PI.toFloat())
            scaleX = s
            scaleY = s
            rotationZ = (1f - e) * -8f
            translationY = bob * 6.dp.toPx()
        },
    ) {
        if (record) Canvas(
            Modifier
                .size(186.dp)
                .graphicsLayer {
                    translationX = 58.dp.toPx() * slide.value
                    rotationZ = spin
                },
        ) {
            val c = center
            val r = size.minDimension / 2f
            drawCircle(Color(0xFF0B0B0D), r, c)
            for (i in 1..9) {
                drawCircle(Color.White.copy(alpha = 0.05f), r * (0.42f + i * 0.06f), c, style = Stroke(1.dp.toPx()))
            }
            // the light catching the grooves, turning with the record
            drawArc(
                Brush.sweepGradient(listOf(Color.Transparent, Color.White.copy(alpha = 0.16f), Color.Transparent), c),
                startAngle = -30f, sweepAngle = 60f, useCenter = true,
            )
            drawCircle(Color(0xFF26262B), r * 0.3f, c)
            drawCircle(Color.Black, r * 0.04f, c)
        }
        // a person sits in a circle with no record behind, their first letter showing until (or unless) a picture loads
        val shape = if (record) RoundedCornerShape(30.dp) else CircleShape
        Box(
            Modifier
                .graphicsLayer { translationX = if (record) -26.dp.toPx() * slide.value else 0f }
                .size(196.dp)
                .clip(shape)
                .background(Color.White.copy(alpha = 0.1f)),
            contentAlignment = Alignment.Center,
        ) {
            if (!record) Text(initial.trim().removePrefix("@").take(1).uppercase(), fontSize = 72.sp, fontWeight = FontWeight.Black, color = Color.White.copy(alpha = 0.8f))
            AsyncImage(
                model = (url as? String)?.resize(720, 720) ?: url,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}

@Composable
private fun StatusPill(text: String, color: Color, live: Boolean) {
    val transition = rememberInfiniteTransition(label = "tapLive")
    val pulse by transition.animateFloat(0.35f, 1f, infiniteRepeatable(tween(800), RepeatMode.Reverse), label = "tapLiveT")
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.1f))
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        Icon(Icons.Rounded.Nfc, contentDescription = null, tint = color, modifier = Modifier.size(16.dp))
        Spacer(Modifier.size(8.dp))
        Text(text, fontSize = 12.sp, fontWeight = FontWeight.Black, color = Color.White, letterSpacing = 1.2.sp)
        if (live) {
            Spacer(Modifier.size(8.dp))
            Box(Modifier.size(7.dp).graphicsLayer { alpha = pulse }.clip(CircleShape).background(color))
        }
    }
}

@Composable
private fun HintCard(colors: List<Color>, content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(24.dp))
            .background(Color.White.copy(alpha = 0.08f))
            .border(1.dp, Brush.linearGradient(listOf(colors[0].copy(alpha = 0.5f), Color.White.copy(alpha = 0.06f), colors[1].copy(alpha = 0.4f))), RoundedCornerShape(24.dp))
            .padding(16.dp),
        content = content,
    )
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.HintText(title: String, body: String) {
    Column(Modifier.weight(1f)) {
        Text(title, fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White)
        Spacer(Modifier.height(2.dp))
        Text(body, fontSize = 13.sp, color = Color.White.copy(alpha = 0.6f), maxLines = 3, overflow = TextOverflow.Ellipsis)
    }
}

/** two little phones sliding back to back, with a flash where they meet: what to do, without reading */
@Composable
private fun PhonesTouching(colors: List<Color>, modifier: Modifier) {
    val transition = rememberInfiniteTransition(label = "tapPhones")
    val t by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(2000, easing = LinearEasing)), label = "tapPhonesT")
    Canvas(modifier) {
        // 0..0.4 slide in, 0.4..0.7 held together, 0.7..1 apart again
        val together = when {
            t < 0.4f -> FastOutSlowInEasing.transform(t / 0.4f)
            t < 0.7f -> 1f
            else -> 1f - FastOutSlowInEasing.transform((t - 0.7f) / 0.3f)
        }
        val w = size.width * 0.3f
        val h = size.height * 0.92f
        val gap = size.width * 0.22f * (1f - together)
        val mid = size.width / 2f
        val top = (size.height - h) / 2f
        val corner = androidx.compose.ui.geometry.CornerRadius(w * 0.22f)
        drawRoundRect(Color.White.copy(alpha = 0.9f), Offset(mid - w - gap, top), androidx.compose.ui.geometry.Size(w, h), corner)
        drawRoundRect(colors[0], Offset(mid + gap, top), androidx.compose.ui.geometry.Size(w, h), corner)
        if (t in 0.4f..0.7f) {
            val f = (t - 0.4f) / 0.3f
            drawCircle(colors[1].copy(alpha = 1f - f), radius = h * 0.2f + h * 0.4f * f, center = Offset(mid, size.height / 2f), style = Stroke(2.dp.toPx()))
        }
    }
}

/** how long the link stays on, as a bar that runs down over the two minutes */
@Composable
private fun TimeLeftBar(offeredAt: Long, colors: List<Color>) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(offeredAt) {
        while (true) {
            now = System.currentTimeMillis()
            delay(1_000)
        }
    }
    val left = (TapWindowMs - (now - offeredAt)).coerceIn(0L, TapWindowMs)
    val fraction = left / TapWindowMs.toFloat()
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier
                .weight(1f)
                .height(4.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.12f)),
        ) {
            Box(
                Modifier
                    .fillMaxWidth(fraction)
                    .height(4.dp)
                    .clip(CircleShape)
                    .background(Brush.horizontalGradient(colors.take(2))),
            )
        }
        Spacer(Modifier.size(10.dp))
        val secs = (left / 1000).toInt()
        Text("%d:%02d".format(secs / 60, secs % 60), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.6f))
    }
}

@Composable
private fun TapButton(text: String, primary: Boolean, modifier: Modifier, colors: List<Color> = TapColors, onClick: () -> Unit) {
    Box(
        modifier
            .height(54.dp)
            .clip(CircleShape)
            .then(if (primary) Modifier.background(Brush.horizontalGradient(colors.take(2))) else Modifier.background(Color.White.copy(alpha = 0.12f)))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1)
    }
}

/** three rings in the tap colours, each growing out of the cover and fading, one after another */
@Composable
private fun WaitingRings(running: Boolean, colors: List<Color>, modifier: Modifier) {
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
                brush = Brush.sweepGradient(colors + colors.first(), c),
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
private fun Shockwave(progress: () -> Float, colors: List<Color>, modifier: Modifier) {
    val sparks = remember {
        val random = java.util.Random(7)
        List(36) { Triple(random.nextFloat() * 6.283f, 0.55f + random.nextFloat() * 0.45f, it % 4) }
    }
    Canvas(modifier) {
        val p = progress()
        if (p <= 0f || p >= 1f) return@Canvas
        val c = Offset(size.width / 2f, size.height / 2f)
        val maxR = size.minDimension / 2f
        val ring = FastOutSlowInEasing.transform(p)
        drawCircle(
            brush = Brush.sweepGradient(colors + colors.first(), c),
            radius = 95.dp.toPx() + (maxR - 95.dp.toPx()) * ring,
            center = c,
            alpha = (1f - p),
            style = Stroke(width = 14.dp.toPx() * (1f - p) + 1f),
        )
        drawCircle(Color.White.copy(alpha = 0.35f * (1f - p) * (1f - p)), 95.dp.toPx() + 60.dp.toPx() * ring, c)
        sparks.forEach { (angle, speed, slot) ->
            val color = colors[slot % colors.size]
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
    val colors = rememberTapColors(metadata?.thumbnailUrl)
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
                    brush = Brush.sweepGradient(colors + colors.first(), c),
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
                    .background(Brush.linearGradient(colors)),
            )
            Spacer(Modifier.height(26.dp))
            com.mochyy.mochymusic.ui.component.GlyphText(
                icon = Icons.Rounded.Contactless,
                text = "Tapped in",
                style = androidx.compose.ui.text.TextStyle(fontSize = 26.sp, fontWeight = FontWeight.Black, color = Color.White),
                colors = colors.take(2),
                iconSize = 28.dp,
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
