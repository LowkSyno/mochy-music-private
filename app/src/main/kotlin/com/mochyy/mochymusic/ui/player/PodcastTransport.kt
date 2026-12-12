// the player's buttons while a podcast episode plays: a speed pill, back 15 and ahead 30 that spin when tapped, and next episode

package com.mochyy.mochymusic.ui.player

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.C
import androidx.media3.common.Player
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.PlayerHorizontalPadding
import com.mochyy.mochymusic.extensions.togglePlayPause
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.pressBounce
import kotlinx.coroutines.launch

private const val BackMs = 15_000L
private const val AheadMs = 30_000L

@Composable
internal fun PodcastTransportRow(
    modifier: Modifier = Modifier,
    flagshipGlyph: Boolean = false,
) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val transportState by playerConnection.uiState.transportState.collectAsState()
    val speed by remember { Podcasts.speed }.collectAsState(Podcasts.data.value.speed)

    fun seekBy(deltaMs: Long) {
        val player = playerConnection.player
        val duration = player.duration.takeIf { it > 0 && it != C.TIME_UNSET } ?: Long.MAX_VALUE
        player.seekTo((player.currentPosition + deltaMs).coerceIn(0L, duration))
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = PlayerHorizontalPadding),
    ) {
        val play = (maxWidth * 0.2f).coerceIn(60.dp, 92.dp)
        val spin = (maxWidth * 0.155f).coerceIn(48.dp, 72.dp)
        val side = (maxWidth * 0.13f).coerceIn(40.dp, 58.dp)
        val gap = (maxWidth * 0.035f).coerceIn(6.dp, 20.dp)

        Row(
            horizontalArrangement = Arrangement.spacedBy(gap, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth(),
        ) {
            SpeedPill(
                speed = speed,
                onClick = { Podcasts.setSpeed(Podcasts.nextSpeed(speed)) },
                width = side * 1.2f,
            )
            SpinSeekButton(back = true, label = "15", size = spin, onClick = { seekBy(-BackMs) })
            AnimatedPressScalePlayPauseButton(
                isPlaying = transportState.isPlaying,
                playbackState = transportState.playbackState,
                onClick = {
                    if (transportState.playbackState == Player.STATE_ENDED) {
                        playerConnection.player.seekTo(0, 0)
                        playerConnection.player.playWhenReady = true
                    } else {
                        playerConnection.togglePlayPause()
                    }
                },
                tint = Color.White,
                iconSize = play * 0.73f,
                flagshipGlyph = flagshipGlyph,
                modifier = Modifier.size(play),
            )
            SpinSeekButton(back = false, label = "30", size = spin, onClick = { seekBy(AheadMs) })
            NextEpisodeButton(
                enabled = transportState.canSkipNext,
                size = side,
                onClick = playerConnection::seekToNext,
            )
        }
    }
}

// the arrow does a full turn the way it points, springing a little past and back, while the number stays still
@Composable
private fun SpinSeekButton(back: Boolean, label: String, size: Dp, onClick: () -> Unit) {
    val turn = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val interaction = remember { MutableInteractionSource() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(size)
            .pressBounce(interaction, pressedScale = 0.84f)
            .clip(CircleShape)
            .clickable(interactionSource = interaction, indication = null) {
                onClick()
                scope.launch {
                    turn.snapTo(0f)
                    turn.animateTo(if (back) -360f else 360f, spring(dampingRatio = 0.6f, stiffness = 200f))
                    turn.snapTo(0f)
                }
            },
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize(0.8f)
                .graphicsLayer { rotationZ = turn.value },
        ) {
            Icon(
                painter = painterResource(R.drawable.replay),
                contentDescription = if (back) "Back 15 seconds" else "Ahead 30 seconds",
                tint = Color.White,
                // the same arrow turned round for ahead
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer { scaleX = if (back) 1f else -1f },
            )
        }
        Text(
            text = label,
            color = Color.White,
            fontSize = (size.value * 0.2f).sp,
            fontWeight = FontWeight.Bold,
            // the arrow's circle sits a touch below the icon's middle
            modifier = Modifier.offset(y = size * 0.035f),
        )
    }
}

@Composable
private fun SpeedPill(speed: Float, onClick: () -> Unit, width: Dp) {
    val interaction = remember { MutableInteractionSource() }
    val fast = kotlin.math.abs(speed - 1f) > 0.01f
    val fill by animateColorAsState(if (fast) Color.White else Color.White.copy(alpha = 0.14f), label = "speedFill")
    val ink by animateColorAsState(if (fast) Color.Black else Color.White, label = "speedInk")
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .width(width)
            .height(34.dp)
            .pressBounce(interaction, pressedScale = 0.82f)
            .clip(RoundedCornerShape(50))
            .background(fill)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
    ) {
        AnimatedContent(
            targetState = speed,
            transitionSpec = {
                (slideInVertically { it } + fadeIn()) togetherWith (slideOutVertically { -it } + fadeOut())
            },
            label = "speed",
        ) { value ->
            Text(
                text = speedLabel(value),
                color = ink,
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun NextEpisodeButton(enabled: Boolean, size: Dp, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(size)
            .pressBounce(interaction, pressedScale = 0.84f)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.10f))
            .clickable(enabled = enabled, interactionSource = interaction, indication = null, onClick = onClick),
    ) {
        Icon(
            painter = painterResource(R.drawable.skip_next),
            contentDescription = "Next episode",
            tint = Color.White.copy(alpha = if (enabled) 1f else 0.35f),
            modifier = Modifier.size(size * 0.5f),
        )
    }
}

/** 1×, 1.25×, 1.5×, 2× */
internal fun speedLabel(speed: Float): String {
    val text = if (speed % 1f == 0f) speed.toInt().toString()
    else String.format(java.util.Locale.US, "%.2f", speed).trimEnd('0').trimEnd('.')
    return "$text×"
}
