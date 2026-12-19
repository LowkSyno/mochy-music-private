// FriendsHero.kt

package com.mochyy.mochymusic.ui.screens.friends

import android.content.Intent
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.SocialProfile
import com.mochyy.mochymusic.ui.component.HeroPill
import com.mochyy.mochymusic.ui.component.HeroPillKind
import com.mochyy.mochymusic.ui.component.HeroScrims
import com.mochyy.mochymusic.ui.component.fadeIntoThemeGlow
import com.mochyy.mochymusic.ui.component.replayThemeOn
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.HomeLabelStyle
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.heroHeight
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// how long each listening friend stays on the hero before the next one fades in
private const val FriendHeroMillis = 7_000L

/**
 * The top of the friends tab, cut like home's hero: whatever a friend is playing right now fills it,
 * one friend after another, with a pill to play the same song or join their room. With nobody
 * listening it glows in your friends' colours and asks you to bring more people in.
 */
@Composable
internal fun FriendsHero(me: SocialProfile, titleCollapse: () -> Float = { 0f }, onClose: (() -> Unit)? = null) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val playerConnection = LocalPlayerConnection.current
    val friends by Social.friends.collectAsState()
    val listening = remember(friends) {
        friends.filter { it.shownStatus != "offline" && it.presence?.songTitle != null }
    }
    var index by remember { mutableIntStateOf(0) }
    LaunchedEffect(listening.size) {
        if (listening.size < 2) return@LaunchedEffect
        while (true) {
            delay(FriendHeroMillis)
            index = (index + 1) % listening.size
        }
    }
    val current = listening.getOrNull(index % listening.size.coerceAtLeast(1))
    val online = friends.count { it.shownStatus != "offline" }

    Box(Modifier.fillMaxWidth().height(heroHeight() * 0.82f).fadeIntoThemeGlow(replayThemeOn())) {
        AnimatedContent(
            targetState = current?.presence?.songArtwork,
            transitionSpec = { fadeIn(tween(700)) togetherWith fadeOut(tween(700)) },
            label = "friendsHeroArt",
            modifier = Modifier.fillMaxSize(),
        ) { art ->
            if (art != null) {
                AsyncImage(
                    model = art.resize(1200, 1200),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                FriendsGlow(friends.map { it.profile.displayName.ifBlank { it.profile.username } } + me.displayName)
            }
        }
        HeroScrims()

        // the page's name and who's around, over the top of the hero like home's bar
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .windowInsetsPadding(WindowInsets.statusBars)
                .padding(start = HomeContentInset, end = HomeContentInset, top = 14.dp)
                .fillMaxWidth()
                // shrinks and fades towards its left edge as you scroll, where the little friends pill takes over
                .graphicsLayer {
                    val c = titleCollapse()
                    alpha = 1f - c
                    transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f)
                    scaleX = 1f - 0.3f * c
                    scaleY = 1f - 0.3f * c
                },
        ) {
            // opened over the profile page: a way back to it
            if (onClose != null) {
                androidx.compose.foundation.layout.Box(
                    Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.35f))
                        .clickable(onClick = onClose),
                    contentAlignment = Alignment.Center,
                ) {
                    androidx.compose.material3.Icon(
                        androidx.compose.ui.res.painterResource(com.mochyy.mochymusic.R.drawable.arrow_back),
                        contentDescription = "Back",
                        tint = Color.White,
                        modifier = Modifier.size(18.dp),
                    )
                }
                Spacer(Modifier.width(12.dp))
            }
            Text(
                "Friends",
                style = HomeTitleStyle.copy(fontSize = 26.sp),
                color = Color.White,
                modifier = Modifier.weight(1f),
            )
            if (friends.isNotEmpty()) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.35f))
                        .padding(horizontal = 11.dp, vertical = 6.dp),
                ) {
                    Box(Modifier.size(7.dp).clip(CircleShape).background(if (online > 0) Color(0xFF3BD671) else Color(0xFF7A7A7A)))
                    Spacer(Modifier.width(6.dp))
                    Text("$online online", style = HomeLabelStyle, color = Color.White.copy(alpha = 0.85f))
                }
            }
        }

        AnimatedContent(
            targetState = current,
            contentKey = { it?.profile?.id to it?.presence?.songId },
            transitionSpec = { fadeIn(tween(420, delayMillis = 160)) togetherWith fadeOut(tween(220)) },
            label = "friendsHeroText",
            modifier = Modifier.align(Alignment.BottomStart),
        ) { friend ->
            Column(Modifier.padding(start = HomeContentInset, end = HomeContentInset, bottom = 40.dp)) {
                if (friend != null) {
                    val p = friend.presence!!
                    val name = friend.profile.displayName.ifBlank { friend.profile.username }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Avatar(name, null, 20.dp, userId = friend.profile.id)
                        Spacer(Modifier.width(7.dp))
                        Text(
                            "$name is listening",
                            style = HomeLabelStyle,
                            color = Color.White.copy(alpha = 0.75f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.height(4.dp))
                    Text(p.songTitle.orEmpty(), style = HomeTitleStyle, color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (!p.songArtist.isNullOrBlank()) {
                        Text(p.songArtist, style = HomeLabelStyle.copy(fontWeight = FontWeight.Medium), color = Color.White.copy(alpha = 0.6f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Spacer(Modifier.height(12.dp))
                    val jam = p.jamCode
                    if (jam != null) {
                        HeroPill(kind = HeroPillKind.Join, onClick = {
                            scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } }
                        })
                    } else {
                        HeroPill(kind = HeroPillKind.Play, onClick = { playAlong(friend, name, playerConnection) })
                    }
                } else {
                    Text(
                        if (friends.isEmpty()) "Bring your people" else "Quiet right now",
                        style = HomeLabelStyle,
                        color = Color.White.copy(alpha = 0.69f),
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        if (friends.isEmpty()) "Music hits different together" else "Nobody's playing anything yet",
                        style = HomeTitleStyle,
                        color = Color.White,
                        maxLines = 2,
                    )
                    Spacer(Modifier.height(12.dp))
                    HeroPill(kind = HeroPillKind.Share, onClick = {
                        context.startActivity(
                            Intent.createChooser(
                                Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Social.inviteText(me)),
                                "Invite a friend",
                            ),
                        )
                    })
                }
            }
        }
    }
}

private fun playAlong(friend: Friend, name: String, playerConnection: com.mochyy.mochymusic.playback.PlayerConnection?) {
    val p = friend.presence ?: return
    val id = p.songId ?: return
    playerConnection ?: return
    playerConnection.playQueue(
        YouTubeQueue(
            WatchEndpoint(videoId = id),
            MediaMetadata(id, p.songTitle.orEmpty(), listOf(MediaMetadata.Artist(null, p.songArtist.orEmpty())), -1, p.songArtwork),
        ),
    )
    TopToaster.show("Playing what $name's playing", thumbnail = p.songArtwork)
}

// soft blobs in each friend's colour (the same hue their avatar gets), a still picture so it costs nothing per frame
@Composable
private fun FriendsGlow(names: List<String>) {
    val hues = remember(names) {
        names.take(4).map { (((it.lowercase().hashCode() % 360) + 360) % 360).toFloat() }.ifEmpty { listOf(265f, 200f) }
    }
    Box(
        Modifier
            .fillMaxSize()
            .background(Color(0xFF0B0B0C))
            .drawWithCache {
                val spots = listOf(
                    Offset(size.width * 0.18f, size.height * 0.28f),
                    Offset(size.width * 0.86f, size.height * 0.22f),
                    Offset(size.width * 0.66f, size.height * 0.7f),
                    Offset(size.width * 0.12f, size.height * 0.82f),
                )
                val brushes = hues.mapIndexed { i, hue ->
                    Brush.radialGradient(
                        0f to Color.hsv(hue, 0.6f, 0.85f).copy(alpha = 0.55f),
                        1f to Color.Transparent,
                        center = spots[i % spots.size],
                        radius = size.maxDimension * 0.55f,
                    )
                }
                onDrawBehind { brushes.forEach { drawRect(it) } }
            },
    )
}
