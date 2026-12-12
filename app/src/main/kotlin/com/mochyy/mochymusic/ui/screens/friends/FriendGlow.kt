// FriendGlow.kt
// the friend page's extras (their stats, what they have on repeat, songs they sent you, live bars) and the toasts
// that pop up when a friend starts listening or sends you a song

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.MediaItem
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.PlayerConnection
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.social.BoardEntry
import com.mochyy.mochymusic.social.Ping
import com.mochyy.mochymusic.social.Pings
import com.mochyy.mochymusic.social.SentSong
import com.mochyy.mochymusic.social.TasteSong
import com.mochyy.mochymusic.ui.component.TopToaster
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

private val GlowSurfaceHi = Color(0xFF2F2F2F)
private val GlowMuted = Color(0xFFB5B5B5)
private val GlowFaint = Color(0xFF7A7A7A)
private val GlowBody = TextStyle(fontSize = 15.sp, color = Color.White)
private val GlowSmall = TextStyle(fontSize = 13.sp, color = GlowMuted)
private val GlowMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = GlowMuted, letterSpacing = 0.6.sp)

private fun artistsOf(artist: String): List<MediaMetadata.Artist> =
    artist.split(", ").filter { it.isNotBlank() }.map { MediaMetadata.Artist(null, it) }

internal fun tasteItems(songs: List<TasteSong>): List<MediaItem> =
    songs.map { MediaMetadata(it.id, it.title, artistsOf(it.artist), -1, it.art).toMediaItem() }

/** plays a list of someone's songs from [start] */
internal fun playTaste(playerConnection: PlayerConnection?, title: String, songs: List<TasteSong>, start: Int = 0) {
    val connection = playerConnection ?: return
    if (songs.isEmpty()) return
    connection.playQueue(ListQueue(title = title, items = tasteItems(songs), startIndex = start.coerceIn(0, songs.lastIndex)))
}

/** plays a song a friend sent, with a radio of similar songs after it */
internal fun playSent(playerConnection: PlayerConnection?, song: SentSong) {
    val connection = playerConnection ?: return
    // a podcast episode comes as "🎙 show name" in the artist's place: it plays on its own in podcast mode, no song radio after it
    val show = song.artist.removePrefix(com.mochyy.mochymusic.podcasts.Podcasts.SentMark)
    if (show != song.artist) {
        com.mochyy.mochymusic.podcasts.Podcasts.rememberSent(song.id, song.title, show, song.art)
        com.mochyy.mochymusic.ui.screens.podcast.playKnownEpisodes(connection, show, listOf(song.id))
        return
    }
    connection.playQueue(YouTubeQueue(WatchEndpoint(videoId = song.id), MediaMetadata(song.id, song.title, artistsOf(song.artist), -1, song.art)))
}

/** "Mar 2026", or null when it isn't known */
internal fun friendsSince(since: String?): String? {
    val at = since?.let { runCatching { Instant.parse(it) }.getOrNull() } ?: return null
    return DateTimeFormatter.ofPattern("MMM yyyy", Locale.getDefault()).format(at.atZone(ZoneId.systemDefault()))
}

private fun isNew(since: String?): Boolean {
    val at = since?.let { runCatching { Instant.parse(it) }.getOrNull() } ?: return false
    return ChronoUnit.DAYS.between(at, Instant.now()) < 7
}

// ---- pings while the app is open --------------------------------------------------------------------------------

/** turns friends' pings into toasts with a button; sits next to the app's toast host */
@Composable
fun FriendPingHost() {
    val playerConnection = LocalPlayerConnection.current
    LaunchedEffect(playerConnection) {
        Pings.events.collect { ping ->
            val name = ping.friend.profile.displayName.ifBlank { ping.friend.profile.username }
            when (ping) {
                is Ping.Started -> {
                    val p = ping.friend.presence
                    TopToaster.show(
                        "$name started listening to ${p?.songTitle.orEmpty()} 🎧",
                        thumbnail = p?.songArtwork,
                        iconRes = R.drawable.group,
                        actionLabel = "Play along",
                        onAction = { playAlong(playerConnection, ping.friend) },
                    )
                }
                is Ping.Sent -> TopToaster.show(
                    "$name sent you ${ping.song.title}",
                    thumbnail = ping.song.art,
                    iconRes = R.drawable.send_chat,
                    actionLabel = "Play",
                    onAction = { playSent(playerConnection, ping.song) },
                )
            }
        }
    }
}

// ---- bits of a friend's page -------------------------------------------------------------------------------------

/** three little bars bouncing, for "listening right now" */
@Composable
internal fun EqualizerBars(color: Color, modifier: Modifier = Modifier) {
    val transition = rememberInfiniteTransition(label = "eq")
    val bars = listOf(520, 380, 640).mapIndexed { i, ms ->
        transition.animateFloat(
            initialValue = 0.25f + i * 0.1f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(tween(ms), RepeatMode.Reverse),
            label = "bar$i",
        )
    }
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.Bottom, modifier = modifier.height(12.dp)) {
        bars.forEach { bar ->
            val h by bar
            Box(Modifier.width(3.dp).height(12.dp * h).clip(RoundedCornerShape(2.dp)).background(color))
        }
    }
}

/** match, this week and friends since, side by side */
@Composable
internal fun FriendStats(match: Int?, week: BoardEntry?, since: String?, modifier: Modifier = Modifier) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = modifier.fillMaxWidth()) {
        StatTile(
            value = match?.let { "$it%" } ?: "–",
            label = "MATCH",
            modifier = Modifier.weight(1f),
            brush = match?.takeIf { it >= 50 }?.let { Brush.linearGradient(listOf(Color(0xFF7B4DFF), Color(0xFF2F8CFF))) },
        )
        val minutes = week?.minutes?.takeIf { it > 0 }
        StatTile(
            value = if (minutes != null) "#${week.rank}" else "–",
            label = if (minutes != null) "${minutes}M THIS WEEK" else "THIS WEEK",
            modifier = Modifier.weight(1f),
        )
        StatTile(
            value = if (isNew(since)) "New 🤝" else friendsSince(since) ?: "–",
            label = "FRIENDS SINCE",
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun StatTile(value: String, label: String, modifier: Modifier = Modifier, brush: Brush? = null) {
    Column(
        modifier
            .clip(RoundedCornerShape(18.dp))
            .then(if (brush != null) Modifier.background(brush) else Modifier.background(GlowSurfaceHi))
            .padding(horizontal = 12.dp, vertical = 12.dp),
    ) {
        Text(value, style = GlowBody.copy(fontWeight = FontWeight.Black, fontSize = 18.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(2.dp))
        Text(
            label,
            style = GlowMono.copy(fontSize = 10.sp, color = if (brush != null) Color.White.copy(alpha = 0.8f) else GlowFaint),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** a row of artist names in pills */
@Composable
internal fun ArtistChips(artists: List<String>, modifier: Modifier = Modifier) {
    val brush = remember { Brush.linearGradient(listOf(Color(0xFF7B4DFF), Color(0xFF2F8CFF), Color(0xFF14C2A3))) }
    Row(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 6.dp),
    ) {
        artists.forEach { artist ->
            Text(
                artist,
                style = GlowSmall.copy(color = Color.White, fontWeight = FontWeight.SemiBold),
                maxLines = 1,
                modifier = Modifier.clip(CircleShape).background(brush).padding(horizontal = 12.dp, vertical = 6.dp),
            )
        }
    }
}

/** their most played songs, numbered; tapping one plays their list from there */
@Composable
internal fun OnRepeat(songs: List<TasteSong>, onPlay: (Int) -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(GlowSurfaceHi)
            .padding(vertical = 6.dp),
    ) {
        songs.take(5).forEachIndexed { index, song ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { onPlay(index) }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
            ) {
                Text(
                    "${index + 1}",
                    style = GlowBody.copy(fontWeight = FontWeight.Black, fontFamily = FontFamily.Monospace, color = GlowFaint),
                    modifier = Modifier.width(22.dp),
                )
                AsyncImage(
                    model = song.art,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(Color(0xFF1C1C1E)),
                )
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(song.title, style = GlowBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (song.artist.isNotBlank()) Text(song.artist, style = GlowSmall.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** covers of the songs they sent you, newest first */
@Composable
internal fun SentToYou(songs: List<SentSong>, onPlay: (SentSong) -> Unit) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 6.dp),
    ) {
        songs.take(12).forEach { song ->
            Column(Modifier.width(96.dp).clickable { onPlay(song) }) {
                Box(Modifier.size(96.dp).clip(RoundedCornerShape(16.dp)).background(GlowSurfaceHi), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.music_note), contentDescription = null, tint = GlowFaint, modifier = Modifier.size(28.dp))
                    if (song.art != null) AsyncImage(song.art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
                }
                Spacer(Modifier.height(6.dp))
                Text(song.title, style = GlowBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 13.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (song.artist.isNotBlank()) Text(song.artist, style = GlowSmall.copy(fontSize = 11.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** what you're playing, with a button that sends it to them */
@Composable
internal fun SendSongRow(song: MediaMetadata, onSend: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(GlowSurfaceHi)
            .padding(10.dp),
    ) {
        AsyncImage(
            model = song.thumbnailUrl,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(Color(0xFF1C1C1E)),
        )
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(song.title, style = GlowBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("You're playing this", style = GlowSmall.copy(fontSize = 12.sp), maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        Pill("Send", primary = true, icon = R.drawable.send_chat, onClick = onSend)
    }
}
