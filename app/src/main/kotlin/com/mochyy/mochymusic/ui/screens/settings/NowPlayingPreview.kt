// NowPlayingPreview.kt
// the top of settings > now playing: a little live copy of the player with the song playing right
// now, its badge and a lyric line in your lyrics font, so a switch below shows what it changes
package com.mochyy.mochymusic.ui.screens.settings

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.constants.ShowFormatBadgeKey
import com.mochyy.mochymusic.constants.ShowFormatSampleRateKey
import com.mochyy.mochymusic.ui.player.menu.rememberMenuAccent
import com.mochyy.mochymusic.ui.player.rememberLyricsLook
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference

private val PreviewShape = RoundedCornerShape(28.dp)

@Composable
fun NowPlayingPreview(modifier: Modifier = Modifier) {
    val connection = LocalPlayerConnection.current
    val metadata = connection?.mediaMetadata?.collectAsState()?.value
    val (formatBadge) = rememberPreference(ShowFormatBadgeKey, defaultValue = true)
    val (sampleRate) = rememberPreference(ShowFormatSampleRateKey, defaultValue = false)
    val look = rememberLyricsLook()
    val cover = metadata?.thumbnailUrl
    val accent = rememberMenuAccent(cover)
    val context = LocalContext.current

    // the same slow drift as the other hero cards, only the draw step reads it
    val drift by rememberInfiniteTransition(label = "npDrift").animateFloat(
        0f, 1f, infiniteRepeatable(tween(8000, easing = LinearEasing), RepeatMode.Reverse), label = "npDriftT",
    )
    // a karaoke sweep across the sample line, like the lyrics page fills a sung line
    val sweep = rememberInfiniteTransition(label = "npSweep").animateFloat(
        0f, 1f, infiniteRepeatable(tween(3200, easing = LinearEasing), RepeatMode.Restart), label = "npSweepT",
    )

    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp)
            .padding(bottom = 18.dp)
            .clip(PreviewShape)
            .drawBehind {
                drawRect(Color(0xFF0E0D12))
                val r = size.width * 0.8f
                val c = Offset(size.width * (0.2f + 0.5f * drift), size.height * 0.15f)
                drawCircle(Brush.radialGradient(listOf(accent.copy(alpha = 0.6f), Color.Transparent), center = c, radius = r), radius = r, center = c)
                val c2 = Offset(size.width * (0.9f - 0.3f * drift), size.height)
                drawCircle(Brush.radialGradient(listOf(accent.copy(alpha = 0.25f), Color.Transparent), center = c2, radius = r * 0.7f), radius = r * 0.7f, center = c2)
            }
            .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.16f), Color.White.copy(alpha = 0.03f))), PreviewShape)
            .padding(18.dp),
    ) {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("LIVE PREVIEW", color = accent, fontSize = 10.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp)
                Spacer(Modifier.weight(1f))
                AnimatedVisibility(
                    visible = formatBadge,
                    enter = fadeIn() + scaleIn(initialScale = 0.8f),
                    exit = fadeOut() + scaleOut(targetScale = 0.8f),
                ) {
                    Text(
                        text = if (sampleRate) "OPUS · 48 kHz" else "OPUS",
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        letterSpacing = 0.8.sp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(Color.White.copy(alpha = 0.12f))
                            .border(1.dp, Color.White.copy(alpha = 0.16f), RoundedCornerShape(50))
                            .padding(horizontal = 8.dp, vertical = 3.dp),
                    )
                }
            }
            Spacer(Modifier.height(14.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                AsyncImage(
                    model = ImageRequest.Builder(context).data(cover?.resize(360, 360)).build(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(64.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Brush.linearGradient(listOf(accent.copy(alpha = 0.5f), accent.copy(alpha = 0.15f)))),
                )
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = metadata?.title ?: "Play a song",
                        color = Color.White,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = metadata?.artists?.joinToString { it.name }?.ifBlank { null } ?: "and it shows up here",
                        color = Color.White.copy(alpha = 0.6f),
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            Spacer(Modifier.height(16.dp))
            // the sample lyric, in your lyrics font and the album's sung colour when it has one
            val sung = look.sung ?: Color.White
            val base = look.applyTo(TextStyle(fontSize = 22.sp, fontWeight = look.weightFor(FontWeight.ExtraBold)))
            Box {
                Text("this is how your lyrics look", style = base, color = Color.White.copy(alpha = 0.28f), maxLines = 1, overflow = TextOverflow.Clip)
                Text(
                    "this is how your lyrics look",
                    style = base,
                    color = sung,
                    maxLines = 1,
                    overflow = TextOverflow.Clip,
                    modifier = Modifier.drawWithSweep { sweep.value },
                )
            }
        }
    }
}

// shows only the left part of the line up to the sweep, the sung part of a karaoke line
private fun Modifier.drawWithSweep(progress: () -> Float): Modifier = this.then(
    Modifier.drawWithContent {
        clipRect(right = size.width * progress()) { this@drawWithContent.drawContent() }
    },
)
