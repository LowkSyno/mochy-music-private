// DjHero.kt

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import com.mochyy.mochymusic.dj.MochyDj
import com.mochyy.mochymusic.playback.PlayerConnection
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

// the dj's colours: violet, teal and pink running into each other round a bright core
private val DjViolet = Color(0xFF7C5CFF)
private val DjTeal = Color(0xFF2EE6D6)
private val DjPink = Color(0xFFFF5DA2)
private val DjNight = Color(0xFF0A0814)

/** the hero card that starts Mochy DJ */
@Immutable
data object DjHeroItem : HeroCarouselItem {
    override fun label(isPlaying: Boolean): HeroLabel = HeroLabel("Mochy DJ")
    override val mainText: String = "Your DJ is ready"
    override val subText: String = ""
    override val thumbnailUrl: String? = null
    override val mediaId: String? = null
    override val songTitle: String? = null
    override val artistName: String? = null
    override val albumTitle: String? = null
    override fun onPlay(playerConnection: PlayerConnection, navController: NavController) = Unit
}

@Composable
internal fun DjHeroPage(
    pageOffset: () -> Float,
    wipeCurve: () -> Float,
    transitionBlur: Boolean,
    playerConnection: PlayerConnection,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val peek = LocalHeroPeek.current
    val session by MochyDj.session.collectAsState()
    val current by MochyDj.current.collectAsState()
    val caption by MochyDj.caption.collectAsState()
    val starting by MochyDj.starting.collectAsState()
    val speaking = caption?.done == false
    var settingsOpen by remember { mutableStateOf(false) }

    PageWipe(pageOffset = pageOffset, curve = wipeCurve, blur = transitionBlur, peek = peek) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .pageMediaDrift(pageOffset, peek)
                .background(Brush.verticalGradient(listOf(Color(0xFF1A1033), DjNight))),
        ) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val orb = maxWidth * 0.78f
                DjOrb(
                    speaking = speaking || starting,
                    size = orb,
                    active = { kotlin.math.abs(pageOffset()) < 0.99f },
                    modifier = Modifier
                        .align(Alignment.Center)
                        .offset(x = maxWidth * 0.12f, y = -maxHeight * 0.1f),
                )
            }
        }

        HeroScrims()

        Box(Modifier.matchParentSize().pageTextDrift(pageOffset, peek)) {
            val active = session != null
            HeroText(
                label = HeroLabel(if (active) "Mochy DJ · live" else "Mochy DJ"),
                title = when {
                    starting -> "Warming up…"
                    active -> current?.run?.title ?: "On air"
                    else -> "Your DJ is ready"
                },
                pill = if (active) HeroPillKind.Switch else HeroPillKind.Play,
                pillEnabled = !starting,
                onPillClick = {
                    if (active) {
                        MochyDj.switchItUp()
                    } else {
                        scope.launch {
                            MochyDj.start(context, playerConnection)?.let { TopToaster.error(it) }
                        }
                    }
                },
                modifier = Modifier.align(Alignment.BottomStart),
            )
            // the dj's settings: its voice and how much it talks
            val tuneInteraction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
            Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .padding(end = HomeContentInset, bottom = HeroTextBottom + 1.dp)
                    .pressBounce(tuneInteraction, pressedScale = 0.88f)
                    .size(44.dp)
                    .clip(androidx.compose.foundation.shape.CircleShape)
                    .background(Color.White.copy(alpha = 0.16f))
                    .clickable(interactionSource = tuneInteraction, indication = null) { settingsOpen = true },
                contentAlignment = Alignment.Center,
            ) {
                androidx.compose.material3.Icon(
                    androidx.compose.ui.res.painterResource(com.mochyy.mochymusic.R.drawable.tune),
                    contentDescription = "DJ settings",
                    tint = Color.White,
                    modifier = Modifier.size(20.dp),
                )
            }
        }
    }
    if (settingsOpen) DjSettingsSheet { settingsOpen = false }
}

/** the dj's voice and how often it talks, each voice playable before you pick it */
@Composable
private fun DjSettingsSheet(onDismiss: () -> Unit) {
    val context = LocalContext.current
    val haptics = androidx.compose.ui.platform.LocalHapticFeedback.current
    val (talkName, setTalk) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.DjTalkKey, MochyDj.Talk.Every.name)
    val (voice, setVoice) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.DjVoiceKey, "")
    val talk = MochyDj.Talk.of(talkName)
    var voices by remember { mutableStateOf<List<MochyDj.VoiceOption>?>(null) }
    LaunchedEffect(Unit) { voices = MochyDj.voices(context) }

    com.mochyy.mochymusic.ui.screens.friends.RisingSheet(onDismiss) {
        androidx.compose.foundation.layout.Column(
            Modifier
                .heightIn(max = 560.dp)
                .verticalScroll(androidx.compose.foundation.rememberScrollState()),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp, bottom = 12.dp)) {
                DjOrb(speaking = false, size = 34.dp)
                androidx.compose.foundation.layout.Spacer(Modifier.width(10.dp))
                Text("Mochy DJ", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 20.sp)
            }
            SheetLabel("HOW MUCH IT TALKS")
            MochyDj.Talk.entries.forEach { option ->
                OptionRow(option.label, option.hint, picked = option == talk) {
                    haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.SegmentTick)
                    setTalk(option.name)
                    MochyDj.setTalk(option)
                }
            }
            SheetLabel("VOICE")
            val list = voices
            when {
                list == null -> Text("Waking up the voices…", color = Color.White.copy(alpha = 0.5f), fontSize = 13.sp, modifier = Modifier.padding(start = 14.dp, bottom = 8.dp))
                list.isEmpty() -> Text(
                    "This phone has no offline english voice. Install one in Android's text to speech settings, or pick captions only.",
                    color = Color.White.copy(alpha = 0.5f), fontSize = 13.sp, modifier = Modifier.padding(horizontal = 14.dp, vertical = 4.dp),
                )
                else -> (listOf(MochyDj.VoiceOption("", "Phone default")) + list).forEach { option ->
                    OptionRow(option.label, if (option.name == voice) "Tap to hear it again" else "Tap to hear it", picked = option.name == voice) {
                        haptics.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.SegmentTick)
                        setVoice(option.name)
                        MochyDj.preview(context, option.name)
                    }
                }
            }
        }
    }
}

@Composable
private fun SheetLabel(text: String) {
    Text(
        text,
        color = Color.White.copy(alpha = 0.5f),
        fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace,
        fontSize = 12.sp,
        letterSpacing = 0.6.sp,
        modifier = Modifier.padding(start = 14.dp, top = 12.dp, bottom = 6.dp),
    )
}

@Composable
private fun OptionRow(title: String, hint: String, picked: Boolean, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 2.dp)
            .clip(RoundedCornerShape(20.dp))
            .background(if (picked) Color(0xFF2F2F2F) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
    ) {
        androidx.compose.foundation.layout.Column(Modifier.weight(1f)) {
            Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1)
            Text(hint, color = Color.White.copy(alpha = 0.55f), fontSize = 12.sp, maxLines = 1)
        }
        if (picked) {
            androidx.compose.material3.Icon(
                androidx.compose.ui.res.painterResource(com.mochyy.mochymusic.R.drawable.check),
                contentDescription = "Picked",
                tint = Color.White,
                modifier = Modifier.size(20.dp),
            )
        }
    }
}

/**
 * The dj's orb: three soft blobs that keep changing shape round a bright core, swelling with rings
 * going out while the dj talks. Held still in smooth mode.
 */
@Composable
fun DjOrb(speaking: Boolean, size: Dp, modifier: Modifier = Modifier, active: () -> Boolean = { true }) {
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    // the blobs only move while the orb can be seen: off screen, under a sheet, on a page swiped away or in
    // smooth mode the clock stops, so it costs nothing there
    val onScreen = com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen()
    val held = com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld(onScreen)
    val currentSmooth by androidx.compose.runtime.rememberUpdatedState(smooth)
    val currentActive by androidx.compose.runtime.rememberUpdatedState(active)
    val clock = com.mochyy.mochymusic.ui.screens.audiolab.rememberLabTime(held) { !currentSmooth && currentActive() }
    val talk by animateFloatAsState(if (speaking) 1f else 0f, spring(dampingRatio = 0.6f, stiffness = 120f), label = "djTalk")
    val path = remember { Path() }
    Canvas(modifier.size(size).trackOnScreen(onScreen).damageBoundary()) {
        val t = clock.value
        val center = Offset(this.size.width / 2f, this.size.height / 2f)
        val base = this.size.minDimension * 0.3f * (1f + 0.08f * talk + 0.03f * talk * sin(t * 9f))

        // rings going out while the dj talks
        if (talk > 0.01f) {
            for (i in 0 until 3) {
                val phase = ((t * 0.7f + i / 3f) % 1f)
                drawCircle(
                    color = Color.White.copy(alpha = (1f - phase) * 0.22f * talk),
                    radius = base * (1.15f + phase * 0.75f),
                    center = center,
                    style = Stroke(width = 1.5.dp.toPx()),
                )
            }
        }

        blob(path, center, base * 1.25f, t * 0.6f, 0.16f + 0.1f * talk, DjViolet, 0.75f)
        blob(path, center + Offset(base * 0.18f, -base * 0.1f), base * 1.0f, t * 0.9f + 2f, 0.18f + 0.1f * talk, DjTeal, 0.6f)
        blob(path, center + Offset(-base * 0.16f, base * 0.14f), base * 0.9f, t * 1.1f + 4f, 0.2f + 0.12f * talk, DjPink, 0.6f)
        drawCircle(
            brush = Brush.radialGradient(
                0f to Color.White.copy(alpha = 0.9f),
                0.35f to Color.White.copy(alpha = 0.35f),
                1f to Color.Transparent,
                center = center,
                radius = base * 0.7f,
            ),
            radius = base * 0.7f,
            center = center,
        )
    }
}

// one wobbling blob, its edge pushed in and out by a few sine waves turning at their own speeds
private fun DrawScope.blob(path: Path, center: Offset, radius: Float, t: Float, wobble: Float, color: Color, alpha: Float) {
    path.reset()
    val steps = 72
    for (i in 0..steps) {
        val a = (i.toFloat() / steps) * 2f * PI.toFloat()
        val r = radius * (1f + wobble * (0.5f * sin(3f * a + t) + 0.3f * sin(5f * a - t * 1.3f) + 0.2f * cos(2f * a + t * 0.7f)))
        val x = center.x + r * cos(a)
        val y = center.y + r * sin(a)
        if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
    }
    path.close()
    drawPath(
        path = path,
        brush = Brush.radialGradient(
            0f to color.copy(alpha = alpha),
            0.7f to color.copy(alpha = alpha * 0.55f),
            1f to color.copy(alpha = 0f),
            center = center,
            radius = radius * 1.3f,
        ),
    )
}

/** what the dj is saying, word by word as the voice says it, in a dark pill at the top of the app; a tap hides it */
@Composable
fun DjCaptionHost(modifier: Modifier = Modifier) {
    val caption by MochyDj.caption.collectAsState()
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        AnimatedVisibility(
            visible = caption != null,
            enter = fadeIn(tween(220)) + slideInVertically(spring(dampingRatio = 0.8f, stiffness = 400f)) { -it / 2 },
            exit = fadeOut(tween(260)) + slideOutVertically(tween(260)) { -it / 3 },
            modifier = Modifier.windowInsetsPadding(WindowInsets.statusBars).padding(top = 8.dp, start = 16.dp, end = 16.dp),
        ) {
            val shown = remember { androidx.compose.runtime.mutableStateOf(caption) }
            caption?.let { shown.value = it }
            val c = shown.value ?: return@AnimatedVisibility
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .widthIn(max = 520.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(24.dp))
                    .background(Color(0xF0121016))
                    .clickable { MochyDj.dismissCaption() }
                    .padding(horizontal = 12.dp, vertical = 12.dp),
            ) {
                DjOrb(speaking = !c.done, size = 40.dp)
                Spacer(Modifier.width(10.dp))
                val spoken = c.spokenTo.coerceIn(0, c.text.length)
                Text(
                    text = buildAnnotatedString {
                        withStyle(SpanStyle(color = Color.White)) { append(c.text.substring(0, spoken)) }
                        withStyle(SpanStyle(color = Color.White.copy(alpha = 0.32f))) { append(c.text.substring(spoken)) }
                    },
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f),
                )
                // switch it up from wherever you are, the player included
                if (MochyDj.session.collectAsState().value != null) {
                    Spacer(Modifier.width(8.dp))
                    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .pressBounce(interaction)
                            .size(36.dp)
                            .clip(androidx.compose.foundation.shape.CircleShape)
                            .background(Color.White.copy(alpha = 0.12f))
                            .clickable(interactionSource = interaction, indication = null) { MochyDj.switchItUp() },
                    ) {
                        androidx.compose.material3.Icon(
                            androidx.compose.ui.res.painterResource(com.mochyy.mochymusic.R.drawable.shuffle),
                            contentDescription = "Switch it up",
                            tint = Color.White,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            }
        }
    }
}
