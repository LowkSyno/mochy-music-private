// LookStep.kt

package com.mochyy.mochymusic.ui.screens.look

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.screens.setup.onboarding.Onb
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbButton
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbSubtitleTracking
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbTitleTracking
import com.mochyy.mochymusic.ui.utils.AppMotion
import com.mochyy.mochymusic.ui.utils.HighRefreshWhile
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private val Split = CubicBezierEasing(0.2f, 0.9f, 0.25f, 1f)

/**
 * Re:Play or Simple, asked once on a new phone. One phone comes up showing both looks, half and half, light runs down the
 * middle and it comes apart into two. The one you tap steps forward and the page takes on its light, and taking it lets
 * that phone grow until you're in it.
 */
@Composable
internal fun LookStep(onPicked: (simple: Boolean) -> Unit, startOpen: Boolean = false) {
    val haptics = LocalMochyHaptics.current
    val scope = rememberCoroutineScope()
    val still = startOpen || !AppMotion.enabled
    val clock = rememberLookClock()
    val rise = remember { Animatable(if (still) 1f else 0f) }
    val seam = remember { Animatable(if (still) 1f else 0f) }
    val split = remember { Animatable(if (still) 1f else 0f) }
    val enter = remember { Animatable(0f) }
    var picked by remember { mutableStateOf<Boolean?>(null) }
    var taken by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (still) return@LaunchedEffect
        delay(180)
        rise.animateTo(1f, spring(dampingRatio = 0.72f, stiffness = 170f))
        seam.animateTo(1f, tween(620, easing = CubicBezierEasing(0.5f, 0f, 0.4f, 1f)))
        haptics.play(HapticCue.CONFIRM)
        split.animateTo(1f, tween(760, easing = Split))
    }
    // they move only while drawing, which android 15 would slow to 60hz
    HighRefreshWhile { split.value < 1f || enter.value > 0f }

    // how far each one has stepped forward, and how much of re:play's light is on the page
    val replayOn by animateFloatAsState(if (picked == false) 1f else 0f, spring(dampingRatio = 0.68f, stiffness = 260f), label = "lookReplay")
    val simpleOn by animateFloatAsState(if (picked == true) 1f else 0f, spring(dampingRatio = 0.68f, stiffness = 260f), label = "lookSimple")
    val glow by animateFloatAsState(if (picked == null) 0.35f else if (picked == false) 1f else 0f, tween(600), label = "lookGlow")

    fun take() {
        val choice = picked ?: return
        if (taken) return
        taken = true
        haptics.play(HapticCue.CONFIRM)
        scope.launch {
            if (AppMotion.enabled) enter.animateTo(1f, tween(620, easing = CubicBezierEasing(0.6f, 0f, 0.2f, 1f)))
            onPicked(choice)
        }
    }

    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(Onb.Page)
            .damageBoundary()
            .drawBehind {
                val a = clock() * 2f * PI.toFloat() / 11f
                val reach = size.maxDimension * 0.55f
                fun light(color: Color, x: Float, y: Float, alpha: Float) {
                    val at = Offset(size.width * x, size.height * y)
                    drawCircle(Brush.radialGradient(listOf(color.copy(alpha = alpha * glow * rise.value.coerceIn(0f, 1f)), color.copy(alpha = 0f)), at, reach), reach, at)
                }
                light(LookGlow[0], 0.2f + 0.1f * cos(a), 0.34f + 0.05f * sin(a), 0.5f)
                light(LookGlow[1], 0.85f + 0.08f * sin(a), 0.5f + 0.06f * cos(a), 0.4f)
                light(LookGlow[2], 0.45f + 0.15f * cos(a + 2f), 0.95f, 0.28f)
            },
    ) {
        val page = this
        // a short page (a phone on its side) keeps the room for the phones
        val short = page.maxHeight < 560.dp
        Column(
            Modifier
                .align(Alignment.TopCenter)
                .widthIn(max = Onb.MaxContentWidth)
                .fillMaxSize()
                .navigationBarsPadding()
                .padding(bottom = 18.dp),
        ) {
            Column(
                Modifier
                    .padding(horizontal = 28.dp)
                    .padding(top = if (short) 26.dp else Onb.TopClearance + 14.dp)
                    .graphicsLayer { alpha = 1f - (enter.value * 2.5f).coerceAtMost(1f) },
            ) {
                Text(
                    stringResource(R.string.look_pick_title), color = Onb.Title, fontSize = 34.sp, lineHeight = 38.sp,
                    fontWeight = FontWeight.Bold, letterSpacing = OnbTitleTracking,
                )
                if (!short) {
                    Spacer(Modifier.height(8.dp))
                    Text(
                        stringResource(R.string.look_pick_subtitle), color = Onb.Subtitle, fontSize = 17.sp, lineHeight = 22.sp,
                        fontWeight = FontWeight.Bold, letterSpacing = OnbSubtitleTracking,
                    )
                }
            }

            BoxWithConstraints(
                contentAlignment = Alignment.Center,
                // over the words and the button while it grows
                modifier = Modifier.weight(1f).fillMaxWidth().zIndex(1f).selectableGroup(),
            ) {
                // two of them side by side with the front one a little bigger, or as tall as there's room for
                val phoneWidth = minOf(maxWidth * 0.41f, maxHeight * 0.84f * LookPhoneAspect, 230.dp)
                val fill = page.maxHeight / (phoneWidth / LookPhoneAspect) * 1.12f
                listOf(false, true).forEach { simple ->
                    val on = if (simple) simpleOn else replayOn
                    val other = if (simple) replayOn else simpleOn
                    ChoicePhone(
                        simple = simple,
                        width = phoneWidth,
                        picked = picked == simple,
                        enabled = !taken,
                        clock = clock,
                        rise = { rise.value },
                        split = { split.value },
                        on = { on },
                        other = { other },
                        enter = { if (picked == simple) enter.value else 0f },
                        away = { if (picked != simple) enter.value else 0f },
                        fill = fill,
                        onTap = {
                            if (split.value > 0.5f && picked != simple) {
                                haptics.play(HapticCue.TAP)
                                picked = simple
                            }
                        },
                    )
                }
                // the light that runs down the middle and cuts it in two
                Box(
                    Modifier
                        .width(phoneWidth)
                        .height(phoneWidth / LookPhoneAspect)
                        .drawBehind {
                            val s = seam.value
                            val fade = (1f - split.value * 1.6f).coerceIn(0f, 1f)
                            if (s <= 0f || fade <= 0f) return@drawBehind
                            val x = size.width / 2f
                            val end = size.height * s
                            drawRect(Brush.horizontalGradient(listOf(Color.Transparent, Color.White.copy(alpha = 0.5f * fade), Color.Transparent), x - 16.dp.toPx(), x + 16.dp.toPx()), Offset(x - 16.dp.toPx(), 0f), Size(32.dp.toPx(), end))
                            drawLine(Color.White.copy(alpha = fade), Offset(x, 0f), Offset(x, end), 2.dp.toPx())
                            if (s < 1f) drawCircle(Brush.radialGradient(listOf(Color.White, Color.Transparent), Offset(x, end), 26.dp.toPx()), 26.dp.toPx(), Offset(x, end))
                            // and a ring of it as they come apart
                            val ring = split.value
                            if (ring > 0f) drawCircle(Color.White.copy(alpha = 0.5f * fade), size.width * (0.2f + ring * 1.4f), center, style = Stroke((6f * fade).dp.toPx()))
                        },
                )
            }

            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 28.dp)
                    .graphicsLayer { alpha = split.value * (1f - (enter.value * 2.5f).coerceAtMost(1f)) },
            ) {
                AnimatedContent(
                    targetState = picked,
                    transitionSpec = { (fadeIn(tween(240, 60)) + slideInVertically(tween(300)) { it / 3 }) togetherWith fadeOut(tween(120)) },
                    contentAlignment = Alignment.Center,
                    label = "lookWords",
                    modifier = Modifier.height(if (short) 46.dp else 64.dp),
                ) { now ->
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                        if (now != null) {
                            Text(
                                stringResource(if (now) R.string.look_simple else R.string.look_replay), color = Color.White,
                                fontSize = 21.sp, lineHeight = 26.sp, fontWeight = FontWeight.Bold, letterSpacing = OnbTitleTracking,
                            )
                        }
                        Text(
                            stringResource(if (now == null) R.string.look_pick_hint else if (now) R.string.look_simple_note else R.string.look_replay_note),
                            color = Onb.Subtitle, fontSize = 14.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                        )
                    }
                }
                OnbButton(
                    text = when (picked) {
                        null -> stringResource(R.string.next)
                        true -> stringResource(R.string.look_pick_use, stringResource(R.string.look_simple))
                        false -> stringResource(R.string.look_pick_use, stringResource(R.string.look_replay))
                    },
                    onClick = ::take,
                    enabled = picked != null && !taken,
                )
            }
        }
    }
}

@Composable
private fun ChoicePhone(
    simple: Boolean,
    width: Dp,
    picked: Boolean,
    enabled: Boolean,
    clock: () -> Float,
    rise: () -> Float,
    split: () -> Float,
    on: () -> Float,
    other: () -> Float,
    enter: () -> Float,
    away: () -> Float,
    fill: Float,
    onTap: () -> Unit,
) {
    val side = if (simple) 1f else -1f
    val name = stringResource(if (simple) R.string.look_simple else R.string.look_replay)
    Box(
        Modifier
            .zIndex(if (picked) 1f else 0f)
            .width(width)
            .graphicsLayer {
                val s = split()
                val front = on()
                val back = other()
                val grow = enter()
                // side by side, the picked one coming in toward the middle and the other making room
                val apart = size.width * (0.56f - 0.22f * front + 0.06f * back) * s
                // the one that wasn't picked slides off its side as the other grows
                translationX = side * (apart * (1f - grow) + size.width * 2f * away())
                translationY = (1f - rise()) * size.height * 1.1f + size.height * 0.03f * back
                rotationZ = side * (6f - 6f * front + 2f * back) * s * (1f - grow)
                val sized = 1f + 0.08f * front - 0.12f * back
                val scale = sized + (fill - sized) * grow
                scaleX = scale
                scaleY = scale
            }
            // until they come apart each is only its own half of the one phone
            .drawWithContent {
                val hidden = size.width / 2f * (1f - (split() * 2.2f).coerceAtMost(1f))
                if (hidden <= 0f) drawContent()
                else clipRect(left = if (simple) hidden else 0f, right = if (simple) size.width else size.width - hidden) { this@drawWithContent.drawContent() }
            }
            .clickable(interactionSource = null, indication = null, enabled = enabled, role = Role.RadioButton, onClick = onTap)
            .semantics {
                contentDescription = name
                selected = picked
            },
    ) {
        LookPhone(
            simple, clock,
            // in the shade while the other one is in front
            Modifier.fillMaxWidth().drawWithContent {
                drawContent()
                val shade = 0.55f * other().coerceIn(0f, 1f)
                if (shade > 0f) drawRoundRect(Color.Black.copy(alpha = shade), cornerRadius = CornerRadius(size.width * 0.14f))
            },
        )
    }
}
