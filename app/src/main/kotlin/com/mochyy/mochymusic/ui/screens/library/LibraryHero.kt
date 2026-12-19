// LibraryHero.kt
// the top of the library: a fan of your covers on a glow in their colours, how big the library is and how long
// you've listened to it, and one tap to shuffle or play the whole thing
package com.mochyy.mochymusic.ui.screens.library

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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.db.entities.Song
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.screens.search.SearchHorizontalPadding
import com.mochyy.mochymusic.ui.utils.resize

private val HeroShape = RoundedCornerShape(30.dp)

@Composable
internal fun LibraryHero(songs: List<Song>, artists: Int, albums: Int, modifier: Modifier = Modifier) {
    val playerConnection = LocalPlayerConnection.current
    // the most played covers lead the fan, so it looks like your library and not just the newest adds
    val covers = remember(songs) {
        songs.sortedByDescending { it.song.totalPlayTime }
            .mapNotNull { it.song.thumbnailUrl?.takeIf { url -> url.isNotBlank() } }
            .distinct()
            .take(3)
    }
    val hours = remember(songs) { songs.sumOf { it.song.totalPlayTime } / 3_600_000L }
    val base by rememberCoverThemeColor(covers.firstOrNull())
    val glow = remember(base) { base?.let(::glowOf) ?: Color(0xFFB3A6EC) }
    val transition = rememberInfiniteTransition(label = "libraryHero")
    val sway by transition.animateFloat(-1f, 1f, infiniteRepeatable(tween(5200, easing = LinearEasing), RepeatMode.Reverse), label = "librarySway")

    fun play(shuffle: Boolean) {
        val connection = playerConnection ?: return
        if (songs.isEmpty()) return
        val queue = if (shuffle) songs.shuffled() else songs
        connection.playQueue(ListQueue(title = "Your library", items = queue.map { it.toMediaItem() }, startIndex = 0))
    }

    Box(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = SearchHorizontalPadding)
            .clip(HeroShape)
            .drawBehind {
                drawRect(Color(0xFF0E0D12))
                drawCircle(
                    Brush.radialGradient(listOf(glow.copy(alpha = 0.7f), Color.Transparent), center = Offset(size.width * 0.82f, size.height * 0.35f), radius = size.width * 0.7f),
                    radius = size.width * 0.7f,
                    center = Offset(size.width * 0.82f, size.height * 0.35f),
                )
            }
            .border(1.dp, Brush.linearGradient(listOf(Color.White.copy(alpha = 0.26f), Color.White.copy(alpha = 0.04f), Color.White.copy(alpha = 0.16f))), HeroShape),
    ) {
        Column(Modifier.padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("YOUR LIBRARY", fontFamily = InterFontFamily, fontWeight = FontWeight.Black, fontSize = 11.sp, letterSpacing = 1.6.sp, color = Color.White.copy(alpha = 0.55f))
                    Spacer(Modifier.height(4.dp))
                    Text(
                        "%,d songs".format(songs.size),
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.Black,
                        fontSize = 28.sp,
                        letterSpacing = (-1).sp,
                        color = Color.White,
                        maxLines = 1,
                    )
                    Text(
                        buildString {
                            append("$artists artists · $albums albums")
                            if (hours > 0) append("\n$hours h listened")
                        },
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        lineHeight = 18.sp,
                        color = Color.White.copy(alpha = 0.62f),
                    )
                }
                // the fan: three covers leaning out from behind each other, swaying a touch
                Box(Modifier.size(112.dp, 104.dp), contentAlignment = Alignment.Center) {
                    covers.reversed().forEachIndexed { i, url ->
                        val depth = covers.size - 1 - i
                        AsyncImage(
                            model = url.resize(300, 300),
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .graphicsLayer {
                                    rotationZ = (depth - 1) * 11f + sway * (2f - depth * 0.5f)
                                    translationX = (depth - 1) * 20.dp.toPx()
                                    translationY = depth * 3.dp.toPx()
                                    val s = 1f - depth * 0.08f
                                    scaleX = s
                                    scaleY = s
                                }
                                .size(76.dp)
                                .clip(RoundedCornerShape(16.dp))
                                .background(Color.White.copy(alpha = 0.08f)),
                        )
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                HeroButton(Icons.Rounded.Shuffle, "Shuffle", filled = true, modifier = Modifier.weight(1f)) { play(shuffle = true) }
                HeroButton(Icons.Rounded.PlayArrow, "Play all", filled = false, modifier = Modifier.weight(1f)) { play(shuffle = false) }
            }
        }
    }
}

@Composable
private fun HeroButton(icon: ImageVector, text: String, filled: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .height(42.dp)
            .clip(CircleShape)
            .background(if (filled) Color.White else Color.White.copy(alpha = 0.12f))
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(horizontal = 16.dp),
    ) {
        Icon(icon, contentDescription = null, tint = if (filled) Color.Black else Color.White, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(6.dp))
        Text(text, fontFamily = InterFontFamily, fontWeight = FontWeight.Bold, fontSize = 14.sp, color = if (filled) Color.Black else Color.White)
    }
}

private fun glowOf(color: Color): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(color.toArgb(), hsl)
    if (hsl[1] < 0.12f) return Color(0xFFB3A6EC)
    return Color(ColorUtils.HSLToColor(floatArrayOf(hsl[0], 0.75f, 0.58f)))
}
