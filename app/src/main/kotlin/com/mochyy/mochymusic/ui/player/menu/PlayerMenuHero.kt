// PlayerMenuHero.kt
// the top of the player's menu: a now playing card lit by the cover's colour, then a grid of quick
// tiles (speed, sleep, output, equalizer, video) that open the same sheets as the rows below them
package com.mochyy.mochymusic.ui.player.menu

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.di.AudioLabEntryPoint
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.utils.resize
import dagger.hilt.android.EntryPointAccessors
import java.util.Locale

private val HeroShape = RoundedCornerShape(26.dp)
private val TileShape = RoundedCornerShape(20.dp)
private val Fallback = Color(0xFF8E8EFF)

// keeps the cover's hue but makes sure it glows on the dark sheet, a near black cover still lights the card
private fun glowOf(c: Color?): Color {
    val base = c ?: Fallback
    val lum = 0.2126f * base.red + 0.7152f * base.green + 0.0722f * base.blue
    return if (lum < 0.35f) lerp(base, Color.White, 0.35f - lum) else base
}

@Composable
fun rememberMenuAccent(url: String?): Color {
    val cover by rememberCoverThemeColor(url)
    val accent by animateColorAsState(glowOf(cover), tween(600), label = "menuAccent")
    return accent
}

@Composable
internal fun PlayerMenuHero(
    title: String,
    subtitle: String,
    thumbnailUrl: String?,
    accent: Color,
    liked: Boolean,
    onLike: (() -> Unit)?,
) {
    val context = LocalContext.current
    // one slow drift for the light behind the cover, read only in the draw step so nothing recomposes
    val drift by rememberInfiniteTransition(label = "heroDrift").animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(9000, easing = LinearEasing), RepeatMode.Reverse),
        label = "drift",
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(HeroShape)
            .drawBehind {
                drawRect(Color.White.copy(alpha = 0.04f))
                val r = size.maxDimension * 0.75f
                drawCircle(
                    brush = Brush.radialGradient(
                        listOf(accent.copy(alpha = 0.55f), accent.copy(alpha = 0f)),
                        center = Offset(size.width * (0.12f + 0.18f * drift), size.height * 0.5f),
                        radius = r,
                    ),
                    radius = r,
                    center = Offset(size.width * (0.12f + 0.18f * drift), size.height * 0.5f),
                )
                drawCircle(
                    brush = Brush.radialGradient(
                        listOf(accent.copy(alpha = 0.22f), Color.Transparent),
                        center = Offset(size.width * (0.95f - 0.15f * drift), 0f),
                        radius = r * 0.7f,
                    ),
                    radius = r * 0.7f,
                    center = Offset(size.width * (0.95f - 0.15f * drift), 0f),
                )
            }
            .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.18f), Color.White.copy(alpha = 0.03f))), HeroShape)
            .padding(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(contentAlignment = Alignment.Center) {
                // a soft halo of the cover's colour, like the cover is lit from behind
                Box(
                    Modifier
                        .size(86.dp)
                        .drawBehind {
                            drawCircle(
                                Brush.radialGradient(listOf(accent.copy(alpha = 0.6f), Color.Transparent)),
                                radius = size.minDimension / 2f,
                            )
                        },
                )
                AsyncImage(
                    model = ImageRequest.Builder(context).data(thumbnailUrl?.resize(360, 360)).build(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(72.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(Color.White.copy(alpha = 0.08f))
                        .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(16.dp)),
                )
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = "NOW PLAYING",
                    color = accent,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = 1.6.sp,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = title,
                    color = Color.White,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    color = Color.White.copy(alpha = 0.62f),
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (onLike != null) {
                val interaction = remember { MutableInteractionSource() }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .padding(start = 8.dp)
                        .size(42.dp)
                        .pressBounce(interaction, 0.82f)
                        .clip(CircleShape)
                        .background(if (liked) accent.copy(alpha = 0.26f) else Color.White.copy(alpha = 0.08f))
                        .clickable(interactionSource = interaction, indication = null, onClick = onLike),
                ) {
                    Icon(
                        painter = painterResource(if (liked) R.drawable.ic_untitled_heart else R.drawable.ic_untitled_heart_unfill),
                        contentDescription = stringResource(if (liked) R.string.menu_remove_from_liked else R.string.menu_add_to_liked),
                        tint = if (liked) accent else Color.White,
                        modifier = Modifier.size(20.dp),
                    )
                }
            }
        }
    }
}

internal data class QuickTile(
    val icon: Int,
    val label: String,
    val value: String?,
    val active: Boolean,
    val onClick: () -> Unit,
)

// the control center grid: three across, a short last row keeps its tiles the same width as the rest
@Composable
internal fun PlayerQuickTiles(tiles: List<QuickTile>, accent: Color) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        tiles.chunked(3).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                row.forEach { tile -> QuickTileCard(tile, accent, Modifier.weight(1f)) }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun QuickTileCard(tile: QuickTile, accent: Color, modifier: Modifier) {
    val interaction = remember { MutableInteractionSource() }
    val fill by animateColorAsState(
        if (tile.active) accent.copy(alpha = 0.24f) else Color.White.copy(alpha = 0.06f),
        tween(300),
        label = "tileFill",
    )
    Column(
        modifier = modifier
            .height(92.dp)
            .pressBounce(interaction, 0.92f)
            .clip(TileShape)
            .background(fill)
            .border(
                1.dp,
                if (tile.active) accent.copy(alpha = 0.55f) else Color.White.copy(alpha = 0.07f),
                TileShape,
            )
            .clickable(interactionSource = interaction, indication = null, onClick = tile.onClick)
            .padding(12.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(30.dp)
                .clip(CircleShape)
                .background(if (tile.active) accent else Color.White.copy(alpha = 0.1f)),
        ) {
            Icon(
                painter = painterResource(tile.icon),
                contentDescription = null,
                tint = if (tile.active) Color.Black else Color.White,
                modifier = Modifier.size(17.dp),
            )
        }
        Column {
            Text(
                text = tile.label,
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (tile.value != null) {
                Text(
                    text = tile.value,
                    color = if (tile.active) accent else Color.White.copy(alpha = 0.5f),
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

// the speed the playing song plays at: its own "this song only" speed when it has one, else everyone's
@Composable
internal fun rememberPlaybackSpeedNow(songId: String?): Float {
    val context = LocalContext.current
    val entryPoint = remember(context) {
        EntryPointAccessors.fromApplication(context.applicationContext, AudioLabEntryPoint::class.java)
    }
    val store = remember(entryPoint) { entryPoint.audioLabStore() }
    val songTuning = remember(entryPoint) { entryPoint.songTuning() }
    val playback by store.playback.collectAsState()
    val perSong by songTuning.all.collectAsState()
    return perSong[songId]?.speed ?: playback.speed
}

internal fun speedLabel(speed: Float): String =
    if (kotlin.math.abs(speed - 1f) < 0.005f) "Normal"
    else String.format(Locale.US, "%.2f", speed).trimEnd('0').trimEnd('.') + "x"

// the sleep timer's short label for its tile, ticking once a second only while a timer counts down
@Composable
internal fun rememberSleepLabel(): Pair<Boolean, String> {
    val playerConnection = LocalPlayerConnection.current ?: return false to "Off"
    val sleepTimer = playerConnection.service.sleepTimer
    var label by remember { mutableStateOf("Off") }
    LaunchedEffect(sleepTimer.triggerTime, sleepTimer.pauseWhenSongEnd, sleepTimer.isPaused) {
        while (true) {
            label = when {
                sleepTimer.pauseWhenSongEnd -> "End of song"
                sleepTimer.isPaused -> "Paused · ${formatRemaining(sleepTimer.remainingMillisWhenPaused)}"
                sleepTimer.triggerTime > 0L -> {
                    val left = sleepTimer.triggerTime - System.currentTimeMillis()
                    if (left <= 0L) "Off" else "${formatRemaining(left)} left"
                }
                else -> "Off"
            }
            if (!sleepTimer.isRunning) break
            kotlinx.coroutines.delay(1000)
        }
    }
    return sleepTimer.isActive to label
}
