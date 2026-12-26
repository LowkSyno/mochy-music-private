// the top of the friends page: whoever's listening right now, one full-size cover each, to swipe through and jump in on

package com.mochyy.mochymusic.ui.screens.friends

import android.content.Context
import android.content.Intent
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.social.Reactions
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.SocialProfile
import com.mochyy.mochymusic.ui.component.HomeLabelStyle
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.fadeIntoThemeGlow
import com.mochyy.mochymusic.ui.component.heroHeight
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.replayThemeOn
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs

// how long each friend stays before the next one slides in, until you swipe yourself
private const val StageMillis = 8_000L
private val StageInset = FriendsEdge

internal fun Friend.name(): String = profile.displayName.ifBlank { profile.username }
internal fun Friend.firstName(): String = name().substringBefore(' ')
internal fun Friend.isListening(): Boolean = shownStatus != "offline" && presence?.songTitle != null

/** a friend's name in the moving colours they picked, or plain in [type]'s own colour */
@Composable
internal fun FriendName(friend: Friend, type: androidx.compose.ui.text.TextStyle, modifier: Modifier = Modifier, text: String = friend.name()) {
    val showcases by Social.showcases.collectAsState()
    val look = com.mochyy.mochymusic.social.NameStyle.of(showcases[friend.profile.id]?.nameStyle)
    if (look == com.mochyy.mochymusic.social.NameStyle.CLASSIC) Text(text, style = type, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = modifier)
    else com.mochyy.mochymusic.social.StyledName(text, look, modifier = modifier, type = type)
}

/** the colour someone's letter picture gets, for glows that belong to them */
internal fun friendColor(name: String): Color = Color.hsv((((name.lowercase().hashCode() % 360) + 360) % 360).toFloat(), 0.6f, 0.9f)

internal fun inviteFriend(context: Context, me: SocialProfile) {
    context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Social.inviteText(me)), "Invite a friend"))
}

/** [seen] is false once it's scrolled away, so nothing slides by on its own out of sight */
@Composable
internal fun FriendsStage(me: SocialProfile, friends: List<Friend>, seen: () -> Boolean, onOpen: (Friend) -> Unit, onAdd: () -> Unit, onRoom: () -> Unit) {
    val live = remember(friends) { friends.filter { it.isListening() } }
    if (live.isNotEmpty()) LiveStage(live, seen, onOpen) else QuietStage(me, friends, onAdd, onRoom)
}

@Composable
private fun LiveStage(live: List<Friend>, seen: () -> Boolean, onOpen: (Friend) -> Unit) {
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val smooth = rememberSmooth()
    val pager = rememberPagerState { live.size }
    val dragged by pager.interactionSource.collectIsDraggedAsState()
    // once you've swiped or picked someone, it stays where you left it
    var yours by remember { mutableStateOf(false) }
    var reacting by remember { mutableStateOf<String?>(null) }
    if (dragged) LaunchedEffect(Unit) { yours = true }
    val visible by rememberUpdatedState(seen)
    LaunchedEffect(live.size, yours, smooth) {
        if (live.size < 2 || yours || smooth) return@LaunchedEffect
        while (true) {
            delay(StageMillis)
            if (visible() && reacting == null) pager.animateScrollToPage((pager.currentPage + 1) % live.size, animationSpec = tween(900))
        }
    }
    Box(Modifier.fillMaxWidth().height(heroHeight() + 40.dp)) {
        HorizontalPager(state = pager, key = { live[it].profile.id }, modifier = Modifier.fillMaxSize()) { page ->
            val friend = live[page]
            // -1 to 1: how far this page is from the middle
            val away = { (page - pager.currentPage) - pager.currentPageOffsetFraction }
            Box(Modifier.fillMaxSize().clipToBounds()) {
                Box(Modifier.fillMaxSize().fadeIntoThemeGlow(replayThemeOn())) {
                    AnimatedContent(
                        targetState = friend.presence?.songArtwork,
                        transitionSpec = { fadeIn(tween(700)) togetherWith fadeOut(tween(700)) },
                        label = "stageArt",
                        // the cover trails behind the swipe a little, so the words feel like they float over it
                        modifier = Modifier.fillMaxSize().graphicsLayer { translationX = -away() * size.width * 0.3f },
                    ) { art ->
                        Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(friendColor(friend.name()).copy(alpha = 0.6f), Color(0xFF111114))))) {
                            if (art != null) AsyncImage(art.resize(1200, 1200), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                        }
                    }
                    Box(
                        Modifier.fillMaxSize().background(
                            Brush.verticalGradient(
                                0f to Color.Black.copy(alpha = 0.55f),
                                0.24f to Color.Black.copy(alpha = 0.08f),
                                0.42f to Color.Black.copy(alpha = 0.1f),
                                0.72f to Color.Black.copy(alpha = 0.72f),
                                1f to Color.Black,
                            ),
                        ),
                    )
                }
                StageWords(
                    friend = friend,
                    reacting = reacting == friend.profile.id,
                    onReacting = { reacting = if (it) friend.profile.id else null },
                    onOpen = { onOpen(friend) },
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .graphicsLayer { alpha = (1f - abs(away()) * 1.7f).coerceIn(0f, 1f) }
                        .padding(start = StageInset, end = StageInset, bottom = if (live.size > 1) 62.dp else 18.dp),
                )
            }
        }
        // everyone who's listening, as small faces: the lit one is who you're looking at
        if (live.size > 1) Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.align(Alignment.BottomStart).padding(start = StageInset - 3.dp, bottom = 10.dp),
        ) {
            live.take(7).forEachIndexed { i, f ->
                val on = pager.currentPage == i
                Box(
                    Modifier
                        .border(2.dp, if (on) Color.White else Color.Transparent, CircleShape)
                        .padding(4.dp)
                        .graphicsLayer { alpha = if (on) 1f else 0.5f }
                        .clip(CircleShape)
                        .clickable(onClickLabel = "Show ${f.name()}") {
                            haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                            yours = true
                            scope.launch { pager.animateScrollToPage(i) }
                        },
                ) { Avatar(f.name(), null, 28.dp, userId = f.profile.id) }
            }
            if (live.size > 7) Text("+${live.size - 7}", style = HomeLabelStyle.copy(fontSize = 13.sp), color = Color.White.copy(alpha = 0.7f))
        }
    }
}

@Composable
private fun StageWords(friend: Friend, reacting: Boolean, onReacting: (Boolean) -> Unit, onOpen: () -> Unit, modifier: Modifier) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    val p = friend.presence ?: return
    val jam = p.jamCode
    Column(modifier.widthIn(max = 560.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.clip(CircleShape).clickable(onClickLabel = "Open profile", onClick = onOpen).padding(end = 14.dp),
        ) {
            Box(Modifier.border(2.dp, Brush.sweepGradient(FriendsFx.Live), CircleShape).padding(4.dp)) {
                Avatar(friend.name(), null, 40.dp, userId = friend.profile.id)
            }
            Spacer(Modifier.width(10.dp))
            Column {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    FriendName(friend, HomeLabelStyle.copy(fontSize = 17.sp, color = Color.White), Modifier.weight(1f, fill = false))
                    if (friend.profile.badge == "owner") com.mochyy.mochymusic.ui.screens.profile.OwnerMark(16.dp, Modifier.padding(start = 5.dp))
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    EqualizerBars(Modifier.padding(end = 6.dp).size(width = 11.dp, height = 10.dp), color = Color.White)
                    Text(if (jam != null) "Room open" else "Listening now", style = LineText, color = Color.White.copy(alpha = 0.75f))
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        Text(
            p.songTitle.orEmpty(),
            style = HomeTitleStyle.copy(fontSize = 32.sp, lineHeight = 35.sp),
            color = Color.White,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        if (!p.songArtist.isNullOrBlank()) {
            Spacer(Modifier.height(3.dp))
            Text(p.songArtist, style = LineText.copy(fontSize = 16.sp, lineHeight = 20.sp), color = Color.White.copy(alpha = 0.72f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.height(16.dp))
        AnimatedContent(
            targetState = reacting,
            transitionSpec = { fadeIn(tween(180)) togetherWith fadeOut(tween(120)) },
            label = "stageActions",
        ) { picking ->
            if (picking) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth().height(48.dp)) {
                    Reactions.Emoji.forEach { emoji ->
                        ReactionButton(emoji, enabled = true, size = 44.dp) {
                            val sent = Reactions.send(friend, emoji)
                            haptics.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                            if (sent) scope.launch {
                                // long enough to see it fly up
                                delay(1_000)
                                onReacting(false)
                            }
                            sent
                        }
                    }
                    GlassButton(R.drawable.close, "Close", size = 38.dp) { onReacting(false) }
                }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    if (jam != null) {
                        BigPill("Join room", R.drawable.group) { scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } } }
                    } else {
                        BigPill("Play along", R.drawable.play) { playAlong(playerConnection, friend) }
                    }
                    GlassButton(R.drawable.re_smile, "React") { onReacting(true) }
                    GlassButton(R.drawable.person, "Profile", onClick = onOpen)
                }
            }
        }
    }
}

/** the one white button you're meant to press */
@Composable
internal fun BigPill(text: String, icon: Int?, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.93f)
            .height(48.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = if (enabled) 1f else 0.5f))
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(horizontal = 22.dp),
    ) {
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.Black, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(9.dp))
        }
        Text(text, style = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold), color = Color.Black, maxLines = 1)
    }
}

/** faces side by side, each tucked a little under the one before it */
@Composable
internal fun FaceStack(friends: List<Friend>, size: Dp, ring: Color, max: Int = 5) {
    Row(horizontalArrangement = Arrangement.spacedBy(-size * 0.28f), verticalAlignment = Alignment.CenterVertically) {
        friends.take(max).forEach { f ->
            Box(Modifier.background(ring, CircleShape).padding(size * 0.06f)) { Avatar(f.name(), null, size, userId = f.profile.id) }
        }
        if (friends.size > max) {
            Box(Modifier.background(ring, CircleShape).padding(size * 0.06f).size(size).background(Color(0xFF2F2F2F), CircleShape), contentAlignment = Alignment.Center) {
                Text("+${friends.size - max}", color = Color.White, fontWeight = FontWeight.Bold, fontSize = (size.value * 0.3f).sp)
            }
        }
    }
}

/** nobody's playing anything, or there's nobody yet: your friends' colours, and the thing to do about it */
@Composable
private fun QuietStage(me: SocialProfile, friends: List<Friend>, onAdd: () -> Unit, onRoom: () -> Unit) {
    val context = LocalContext.current
    val colors = remember(friends) { friends.take(3).map { friendColor(it.name()) }.ifEmpty { listOf(Color(0xFF6A5CFF), Color(0xFFFF5CC8), Color(0xFF00B8FF)) } }
    val around = friends.filter { it.shownStatus != "offline" }
    Box(Modifier.fillMaxWidth().height(heroHeight() * if (friends.isEmpty()) 1.1f else 0.86f)) {
        Box(Modifier.fillMaxSize().fadeIntoThemeGlow(replayThemeOn())) {
            AuroraBackdrop(colors, key = Unit)
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color.Black)))
        }
        Column(Modifier.align(Alignment.BottomStart).padding(horizontal = StageInset).padding(bottom = 18.dp).widthIn(max = 560.dp)) {
            if (friends.isNotEmpty()) {
                FaceStack(around.ifEmpty { friends }, 58.dp, Color.Black.copy(alpha = 0.35f))
                Spacer(Modifier.height(18.dp))
            }
            Text(
                when {
                    friends.isEmpty() -> "Music hits different together"
                    around.isNotEmpty() -> "Nobody's playing anything yet"
                    else -> "It's quiet right now"
                },
                style = HomeTitleStyle.copy(fontSize = 32.sp, lineHeight = 35.sp),
                color = Color.White,
            )
            Spacer(Modifier.height(6.dp))
            Text(
                when {
                    friends.isEmpty() -> "Add your friends to see what they're playing, listen in sync and mix your tastes."
                    around.isNotEmpty() -> "Be the first. Start a room and they can jump in."
                    else -> "Whoever presses play first shows up here."
                },
                style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp),
                color = Color.White.copy(alpha = 0.75f),
            )
            Spacer(Modifier.height(18.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (around.isNotEmpty()) BigPill("Start a room", R.drawable.group, onClick = onRoom)
                else BigPill("Add a friend", R.drawable.group_add, onClick = onAdd)
                GlassButton(R.drawable.share, "Invite someone") { inviteFriend(context, me) }
            }
        }
    }
}
