// the flagship friends tab's new pieces: a row of story bubbles for who's around (a spinning ring round anyone
// listening), four big colour tiles for what you can do together, and swipeable cards of what friends play right now

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.launch

private val FxBody = TextStyle(fontSize = 15.sp, color = Color.White)
private val FxSmall = TextStyle(fontSize = 13.sp, color = Color(0xFFB5B5B5))
private val FxMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 10.sp, letterSpacing = 0.8.sp, color = Color(0xFFB5B5B5))

private fun Friend.name(): String = profile.displayName.ifBlank { profile.username }
private fun Friend.isListening(): Boolean = shownStatus != "offline" && presence?.songTitle != null

// ---- story bubbles ------------------------------------------------------------------------------------------------

/** everyone in a row of round faces: listening first with a spinning ring, then whoever's on, then the rest faded */
@Composable
internal fun LiveStrip(friends: List<Friend>, onAdd: () -> Unit, onOpen: (Friend) -> Unit) {
    if (friends.isEmpty()) return
    val sorted = remember(friends) {
        friends.sortedWith(
            compareBy<Friend>({ if (it.isListening()) 0 else if (it.shownStatus != "offline") 1 else 2 }, { it.name().lowercase() }),
        )
    }
    // the rings turn for a few seconds whenever someone starts or stops listening, then rest
    val spin = rememberSettlingSpin(key = sorted.count { it.isListening() })
    LazyRow(
        contentPadding = PaddingValues(horizontal = HomeContentInset - 8.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 14.dp),
    ) {
        item(key = "add") { AddBubble(onAdd) }
        items(sorted, key = { "story-" + it.profile.id }) { f -> StoryBubble(f, spin) { onOpen(f) } }
    }
}

@Composable
private fun AddBubble(onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(68.dp)
            .pressBounce(interaction, pressedScale = 0.9f)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            },
    ) {
        Box(
            Modifier
                .size(68.dp)
                .clip(CircleShape)
                .background(Brush.linearGradient(FriendsFx.Add.map { it.copy(alpha = 0.28f) }))
                .border(1.dp, Color.White.copy(alpha = 0.14f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(R.drawable.add), contentDescription = "Add a friend", tint = Color.White, modifier = Modifier.size(26.dp))
        }
        Spacer(Modifier.height(6.dp))
        Text("Add", style = FxSmall.copy(fontSize = 12.sp, color = Color.White.copy(alpha = 0.8f)), maxLines = 1)
    }
}

@Composable
private fun StoryBubble(friend: Friend, spin: () -> Float, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val status = friend.shownStatus
    val listening = friend.isListening()
    val ring = remember(listening) { Brush.sweepGradient(FriendsFx.Live) }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .width(68.dp)
            .pressBounce(interaction, pressedScale = 0.9f)
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            },
    ) {
        Box(
            Modifier
                .size(68.dp)
                .drawBehind {
                    val stroke = 2.6.dp.toPx()
                    val r = size.minDimension / 2f - stroke / 2f
                    when {
                        listening -> rotate(spin()) { drawCircle(ring, r, style = Stroke(stroke)) }
                        status != "offline" -> drawCircle(statusColor(status), r, style = Stroke(stroke))
                        else -> drawCircle(Color.White.copy(alpha = 0.1f), r, style = Stroke(1.dp.toPx()))
                    }
                },
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.alpha(if (status == "offline") 0.5f else 1f)) {
                Avatar(friend.name(), null, 58.dp, userId = friend.profile.id)
            }
            // what they're playing, as a little cover tucked on the corner
            if (listening) {
                AsyncImage(
                    model = friend.presence?.songArtwork,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .size(24.dp)
                        .clip(RoundedCornerShape(7.dp))
                        .background(Color(0xFF2F2F2F))
                        .border(2.dp, Color.Black, RoundedCornerShape(7.dp)),
                )
            }
        }
        Spacer(Modifier.height(6.dp))
        Text(
            friend.name().substringBefore(' '),
            style = FxSmall.copy(fontSize = 12.sp, color = Color.White.copy(alpha = if (status == "offline") 0.5f else 0.9f)),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

// ---- the four big tiles -------------------------------------------------------------------------------------------

@Composable
internal fun QuickActions(
    friendsCount: Int,
    roomLine: String,
    onRoom: () -> Unit,
    onGuess: () -> Unit,
    onBlend: () -> Unit,
    onAdd: () -> Unit,
) {
    Column(
        verticalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.padding(start = HomeContentInset - 12.dp, end = HomeContentInset - 12.dp, top = 22.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ActionTile("Listen together", roomLine, R.drawable.group, FriendsFx.Room, Modifier.weight(1f), onClick = onRoom)
            ActionTile("Guess the Song", "Speed points & streaks", R.drawable.music_note, FriendsFx.Guess, Modifier.weight(1f), onClick = onGuess)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ActionTile(
                "Blend",
                if (friendsCount > 0) "One playlist, your tastes mixed" else "Add a friend first",
                R.drawable.shuffle,
                FriendsFx.Blend,
                Modifier.weight(1f),
                enabled = friendsCount > 0,
                onClick = onBlend,
            )
            ActionTile("Add friend", "Code, @username or QR", R.drawable.group_add, FriendsFx.Add, Modifier.weight(1f), onClick = onAdd)
        }
    }
}

@Composable
private fun ActionTile(
    title: String,
    subtitle: String,
    icon: Int,
    colors: List<Color>,
    modifier: Modifier,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    Box(
        modifier
            .pressBounce(interaction, pressedScale = 0.95f)
            .height(132.dp)
            .alpha(if (enabled) 1f else 0.45f)
            .clip(RoundedCornerShape(26.dp))
            .background(Brush.linearGradient(colors))
            // a soft light from the top left corner, like the tile is lit from above
            .drawWithCache {
                val sheen = Brush.radialGradient(
                    0f to Color.White.copy(alpha = 0.3f),
                    1f to Color.Transparent,
                    center = Offset(size.width * 0.1f, 0f),
                    radius = size.width * 0.95f,
                )
                val shade = Brush.verticalGradient(0.4f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.22f))
                onDrawBehind {
                    drawRect(sheen)
                    drawRect(shade)
                }
            }
            .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(16.dp),
    ) {
        // the same icon, huge and faint, leaning out of the corner
        Icon(
            painterResource(icon),
            contentDescription = null,
            tint = Color.White.copy(alpha = 0.16f),
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .offset(x = 26.dp, y = 26.dp)
                .size(104.dp)
                .graphicsLayer { rotationZ = -14f },
        )
        Box(
            Modifier.size(38.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.24f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
        }
        Column(Modifier.align(Alignment.BottomStart)) {
            Text(title, style = FxBody.copy(fontWeight = FontWeight.Bold, fontSize = 16.sp, letterSpacing = (-0.2).sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(subtitle, style = FxSmall.copy(fontSize = 12.sp, color = Color.White.copy(alpha = 0.82f)), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

// ---- listening now ------------------------------------------------------------------------------------------------

/**
 * a spotlight of whoever's playing something: one big card at a time you swipe through, the next one peeking in,
 * the cards around the middle shrinking back a little, with dots under it
 */
@Composable
internal fun ListeningNow(friends: List<Friend>, onOpen: (Friend) -> Unit) {
    val live = remember(friends) { friends.filter { it.isListening() } }
    if (live.isEmpty()) return
    SectionLabel("Listening now", trailing = "${live.size} LIVE")
    val pager = androidx.compose.foundation.pager.rememberPagerState { live.size }
    androidx.compose.foundation.pager.HorizontalPager(
        state = pager,
        contentPadding = PaddingValues(horizontal = HomeContentInset - 12.dp),
        pageSpacing = 10.dp,
        key = { "live-" + live[it].profile.id },
        modifier = Modifier.fillMaxWidth(),
    ) { page ->
        LiveCard(
            live[page],
            onOpen,
            Modifier
                .fillMaxWidth()
                .graphicsLayer {
                    val off = kotlin.math.abs((pager.currentPage - page) + pager.currentPageOffsetFraction).coerceIn(0f, 1f)
                    val s = 1f - 0.06f * off
                    scaleX = s
                    scaleY = s
                    alpha = 1f - 0.35f * off
                },
        )
    }
    if (live.size > 1) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
            modifier = Modifier.fillMaxWidth().padding(top = 10.dp),
        ) {
            repeat(live.size.coerceAtMost(8)) { i ->
                val on = pager.currentPage == i
                val w by androidx.compose.animation.core.animateDpAsState(if (on) 18.dp else 6.dp, label = "dot")
                Box(
                    Modifier
                        .height(6.dp)
                        .width(w)
                        .clip(CircleShape)
                        .background(if (on) Color.White else Color.White.copy(alpha = 0.25f)),
                )
            }
        }
    }
}

@Composable
private fun LiveCard(friend: Friend, onOpen: (Friend) -> Unit, modifier: Modifier = Modifier.width(286.dp)) {
    val p = friend.presence ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    val interaction = remember { MutableInteractionSource() }
    val name = friend.name()
    Box(
        Modifier
            .pressBounce(interaction, pressedScale = 0.97f)
            .then(modifier)
            .height(184.dp)
            .clip(RoundedCornerShape(26.dp))
            .background(Color(0xFF2F2F2F))
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onOpen(friend)
            },
    ) {
        // the cover again, blown up and blurred into the card's background
        AsyncImage(
            model = p.songArtwork?.resize(240, 240),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .matchParentSize()
                .graphicsLayer {
                    scaleX = 1.5f
                    scaleY = 1.5f
                }
                .blur(34.dp),
        )
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.28f), Color.Black.copy(alpha = 0.72f)))))
        Row(Modifier.padding(14.dp)) {
            AsyncImage(
                model = p.songArtwork,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(86.dp).clip(RoundedCornerShape(16.dp)).background(Color.Black.copy(alpha = 0.3f)),
            )
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(name, null, 20.dp, userId = friend.profile.id)
                    Spacer(Modifier.width(6.dp))
                    Text(name, style = FxSmall.copy(color = Color.White.copy(alpha = 0.88f), fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    EqualizerBars(Modifier.size(width = 11.dp, height = 10.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("LIVE", style = FxMono.copy(color = StatusOnline, fontWeight = FontWeight.Bold))
                }
                Spacer(Modifier.height(2.dp))
                Text(p.songTitle.orEmpty(), style = FxBody.copy(fontWeight = FontWeight.Bold, fontSize = 16.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (!p.songArtist.isNullOrBlank()) Text(p.songArtist, style = FxSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        val jam = p.jamCode
        Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.align(Alignment.BottomStart).padding(14.dp),
        ) {
            if (jam != null) {
                CardPill("Join room", R.drawable.group, primary = true) {
                    scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } }
                }
            } else {
                CardPill("Play along", R.drawable.play, primary = true) { playAlong(playerConnection, friend) }
            }
            CardPill("Profile", R.drawable.person, primary = false) { onOpen(friend) }
        }
    }
}

@Composable
private fun CardPill(text: String, icon: Int, primary: Boolean, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { MutableInteractionSource() }
    val ink = if (primary) Color.Black else Color.White
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.9f)
            .height(34.dp)
            .clip(CircleShape)
            .background(if (primary) Color.White else Color.White.copy(alpha = 0.18f))
            .clickable(interactionSource = interaction, indication = null) {
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                onClick()
            }
            .padding(horizontal = 14.dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(15.dp))
        Spacer(Modifier.width(6.dp))
        Text(text, style = FxBody.copy(color = ink, fontWeight = FontWeight.SemiBold, fontSize = 13.sp), maxLines = 1)
    }
}
