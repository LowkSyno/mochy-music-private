// HomeReplayTop.kt
// the top of home in the Re:Play style: a big greeting, the song you were on as a glowing "jump back in" card,
// and a grid of quick picks from your library. the rows under it are the same as every other home style
package com.mochyy.mochymusic.ui.screens

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.TextStyle
import java.util.Locale

internal fun greetingFor(hour: Int): String = when (hour) {
    in 5..11 -> "Good morning"
    in 12..17 -> "Good afternoon"
    in 18..22 -> "Good evening"
    else -> "Up late"
}

/** "Good evening, name" big and bold, with the day under it */
@Composable
internal fun ReplayGreeting() {
    val (name) = rememberPreference(UsernameKey, "")
    val hour = remember { LocalTime.now().hour }
    val day = remember {
        val d = LocalDate.now()
        "${d.dayOfWeek.getDisplayName(TextStyle.FULL, Locale.getDefault())} · ${d.dayOfMonth} ${d.month.getDisplayName(TextStyle.SHORT, Locale.getDefault())}"
    }
    Column(Modifier.padding(horizontal = HomeContentInset).padding(bottom = 16.dp)) {
        Text(
            day.uppercase(),
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Bold,
            fontSize = 11.sp,
            letterSpacing = 1.4.sp,
            color = Ink.copy(alpha = 0.5f),
        )
        Spacer(Modifier.height(4.dp))
        Text(
            if (name.isNotBlank()) "${greetingFor(hour)},\n$name" else greetingFor(hour),
            fontFamily = InterFontFamily,
            fontWeight = FontWeight.Black,
            fontSize = 32.sp,
            lineHeight = 34.sp,
            letterSpacing = (-1).sp,
            color = Ink,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** the simple home's one line at the top */
@Composable
internal fun SimpleGreeting() {
    val hour = remember { LocalTime.now().hour }
    Text(
        greetingFor(hour),
        fontFamily = InterFontFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 24.sp,
        lineHeight = 28.sp,
        letterSpacing = (-0.6).sp,
        color = Ink,
        modifier = Modifier.padding(horizontal = HomeContentInset).padding(bottom = 14.dp),
    )
}

/**
 * the song you were on, big: its cover blurred into the card, the cover itself on the left, and a play button lit in the
 * cover's colour. tap it to carry on where you left off, or pause it when it's the one playing
 */
@Composable
internal fun JumpBackInCard(song: MediaMetadata) {
    val playerConnection = LocalPlayerConnection.current ?: return
    val haptics = LocalHapticFeedback.current
    val playing by playerConnection.isPlaying.collectAsState()
    val current by playerConnection.mediaMetadata.collectAsState()
    val isCurrent = current?.id == song.id
    val cover by rememberCoverThemeColor(song.thumbnailUrl)
    val accent by animateColorAsState(cover?.asLight() ?: Color(0xFF8E8EFF), tween(600), label = "jumpAccent")
    val interaction = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(28.dp)
    val onTap = {
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        if (isCurrent) {
            playerConnection.togglePlayPause()
        } else {
            playerConnection.playQueue(YouTubeQueue(WatchEndpoint(videoId = song.id), song))
        }
    }
    Box(
        Modifier
            .padding(horizontal = HomeContentInset - 4.dp)
            .pressBounce(interaction, pressedScale = 0.97f)
            .fillMaxWidth()
            .height(176.dp)
            .clip(shape)
            .background(Color(0xFF16151A))
            .clickable(interactionSource = interaction, indication = null, onClick = onTap),
    ) {
        AsyncImage(
            model = song.thumbnailUrl?.resize(240, 240),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .matchParentSize()
                .graphicsLayer {
                    scaleX = 1.6f
                    scaleY = 1.6f
                }
                .blur(40.dp),
        )
        Box(
            Modifier
                .matchParentSize()
                .drawBehind {
                    drawRect(Brush.horizontalGradient(listOf(Color.Black.copy(alpha = 0.15f), Color.Black.copy(alpha = 0.62f))))
                    drawCircle(
                        Brush.radialGradient(listOf(accent.copy(alpha = 0.45f), Color.Transparent), center = Offset(size.width, size.height), radius = size.width * 0.7f),
                        radius = size.width * 0.7f,
                        center = Offset(size.width, size.height),
                    )
                }
                .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.04f))), shape),
        )
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            AsyncImage(
                model = song.thumbnailUrl?.resize(480, 480),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(144.dp)
                    .graphicsLayer {
                        shadowElevation = 24f
                        this.shape = RoundedCornerShape(20.dp)
                        clip = true
                    }
                    .background(Color.White.copy(alpha = 0.08f)),
            )
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    when {
                        isCurrent && playing -> "NOW PLAYING"
                        isCurrent -> "PAUSED"
                        else -> "JUMP BACK IN"
                    },
                    color = accent,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.6.sp,
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    song.title,
                    color = Color.White,
                    fontFamily = InterFontFamily,
                    fontWeight = FontWeight.Black,
                    fontSize = 19.sp,
                    lineHeight = 22.sp,
                    letterSpacing = (-0.4).sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    song.artists.joinToString { it.name },
                    color = Color.White.copy(alpha = 0.65f),
                    fontSize = 13.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Spacer(Modifier.height(12.dp))
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(Color.White),
                ) {
                    Icon(
                        painterResource(if (isCurrent && playing) R.drawable.pause else R.drawable.play),
                        contentDescription = if (isCurrent && playing) "Pause" else "Play",
                        tint = Color.Black,
                        modifier = Modifier.size(22.dp),
                    )
                }
            }
        }
    }
}

/** the quick picks: up to six of your things in a tidy grid, drawn with home's own hop in cards */
@Composable
internal fun <T> ReplayQuickPicks(
    items: List<T>,
    columns: Int,
    card: @Composable (T, Modifier) -> Unit,
) {
    if (items.isEmpty()) return
    Column {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.padding(horizontal = HomeContentInset).padding(bottom = 10.dp),
        ) {
            Text(
                "Quick picks",
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.Black,
                fontSize = 20.sp,
                letterSpacing = (-0.4).sp,
                color = Ink,
            )
        }
        Column(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset),
        ) {
            items.chunked(columns).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    row.forEach { card(it, Modifier.weight(1f)) }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}
