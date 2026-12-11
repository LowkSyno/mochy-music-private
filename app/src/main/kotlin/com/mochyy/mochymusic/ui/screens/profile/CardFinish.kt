// CardFinish.kt

package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.constants.IdCardFinishKey
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberPreference

/** what your id card is made of; graphite is mochy's own grey */
enum class CardFinish(val label: String, val darkText: Boolean = false) {
    GRAPHITE("Graphite"),
    HOLO("Holo"),
    MIDNIGHT("Midnight"),
    SAKURA("Sakura"),
    AURORA("Aurora"),
    EMBER("Ember"),
    SILVER("Silver", darkText = true),
    ;

    companion object {
        fun of(name: String?): CardFinish = entries.firstOrNull { it.name == name } ?: GRAPHITE
    }
}

/** the finish picked in edit profile */
@Composable
internal fun rememberCardFinish(): CardFinish {
    val (name) = rememberPreference(IdCardFinishKey, CardFinish.GRAPHITE.name)
    return CardFinish.of(name)
}

/** paints a finish behind the card; [sheen] (0..1 across the card) is where the light catches it, for holo and silver */
internal fun Modifier.cardFinish(finish: CardFinish, sheen: () -> Float): Modifier = drawWithCache {
    val diagonal = Offset(size.width, size.height)
    val base: Brush = when (finish) {
        // the same deep grey as mochy 10.2's plain card
        CardFinish.GRAPHITE -> Brush.linearGradient(listOf(Color(0xFF171717), Color(0xFF171717)))
        CardFinish.HOLO -> Brush.linearGradient(listOf(Color(0xFF2C2B36), Color(0xFF1E1D26)), Offset.Zero, diagonal)
        CardFinish.MIDNIGHT -> Brush.linearGradient(listOf(Color(0xFF243B6B), Color(0xFF111A33), Color(0xFF0A0F1F)), Offset.Zero, diagonal)
        CardFinish.SAKURA -> Brush.linearGradient(listOf(Color(0xFF7A3553), Color(0xFF4A2035), Color(0xFF2A1420)), Offset.Zero, diagonal)
        CardFinish.AURORA -> Brush.linearGradient(listOf(Color(0xFF115E58), Color(0xFF2B2463), Color(0xFF0F3D2E)), Offset.Zero, diagonal)
        CardFinish.EMBER -> Brush.linearGradient(listOf(Color(0xFF7A2E12), Color(0xFF41170A), Color(0xFF1E0B05)), Offset.Zero, diagonal)
        CardFinish.SILVER -> Brush.linearGradient(
            0f to Color(0xFFBFC1C6),
            0.35f to Color(0xFFE9EAEE),
            0.55f to Color(0xFFA9ABB2),
            0.8f to Color(0xFFD7D9DE),
            1f to Color(0xFF9C9EA5),
            start = Offset.Zero,
            end = diagonal,
        )
    }
    // a soft glow in one corner, so the colours read as a surface rather than a flat fill
    val glow = Brush.radialGradient(
        0f to Color.White.copy(alpha = if (finish == CardFinish.GRAPHITE) 0f else 0.12f),
        1f to Color.Transparent,
        center = Offset(size.width * 0.15f, size.height * 0.1f),
        radius = size.maxDimension * 0.7f,
    )
    onDrawBehind {
        drawRect(base)
        drawRect(glow)
        when (finish) {
            CardFinish.HOLO -> {
                // foil: a rainbow band that slides with the light, plus a fainter one going the other way
                val at = sheen().coerceIn(-0.3f, 1.3f)
                val span = size.width * 1.4f
                val shift = (at - 0.5f) * size.width
                drawRect(
                    Brush.linearGradient(
                        0f to Color(0x00FF6FD8),
                        0.2f to Color(0x66FF6FD8),
                        0.4f to Color(0x667FD4FF),
                        0.6f to Color(0x668CF5C8),
                        0.8f to Color(0x66FFD27A),
                        1f to Color(0x00FFD27A),
                        start = Offset(shift - span * 0.2f, 0f),
                        end = Offset(shift + span, size.height),
                    ),
                )
                drawRect(
                    Brush.linearGradient(
                        0f to Color.Transparent,
                        0.5f to Color.White.copy(alpha = 0.18f),
                        1f to Color.Transparent,
                        start = Offset(size.width - shift - size.width * 0.3f, size.height),
                        end = Offset(size.width - shift + size.width * 0.2f, 0f),
                    ),
                )
            }
            CardFinish.SILVER -> {
                val center = sheen().coerceIn(-0.2f, 1.2f) * size.width
                drawRect(
                    Brush.linearGradient(
                        0f to Color.Transparent,
                        0.5f to Color.White.copy(alpha = 0.55f),
                        1f to Color.Transparent,
                        start = Offset(center - size.width * 0.35f, 0f),
                        end = Offset(center + size.width * 0.15f, size.height),
                    ),
                )
            }
            else -> Unit
        }
    }
}

/** the row of finishes in edit profile: little cards, the picked one ringed and lifted */
@Composable
internal fun CardFinishPicker(modifier: Modifier = Modifier) {
    val (name, setName) = rememberPreference(IdCardFinishKey, CardFinish.GRAPHITE.name)
    val picked = CardFinish.of(name)
    val haptic = LocalHapticFeedback.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = modifier.horizontalScroll(rememberScrollState()),
    ) {
        CardFinish.entries.forEach { finish ->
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
                        .cardFinish(finish) { 0.35f }
                        .border(if (on) 2.dp else 1.dp, Color.White.copy(alpha = if (on) 0.95f else 0.12f), RoundedCornerShape(10.dp))
                        .clickable {
                            haptic.performHapticFeedback(HapticFeedbackType.SegmentTick)
                            setName(finish.name)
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
