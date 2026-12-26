// the friends page under the stage: requests, who's around, songs they sent you, what they all play, the week and who's away

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.BoardEntry
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.FriendRequest
import com.mochyy.mochymusic.social.FriendsHot
import com.mochyy.mochymusic.social.HotSong
import com.mochyy.mochymusic.social.Pings
import com.mochyy.mochymusic.social.SentSong
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.lastSeen
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.globalTextStyle
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.launch

/** how far everything on these pages sits from the screen's edges */
internal val FriendsEdge = 20.dp
private val CardColor = Color(0xFF1C1C1E)
private val CardHi = Color(0xFF2F2F2F)
private val Quiet = Color.White.copy(alpha = 0.6f)

// in the font picked for the app
private val NameTextCache = globalTextStyle(TextStyle(fontSize = 16.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.02).em, color = Color.White))
internal val NameText: TextStyle get() = NameTextCache.current()
private val LineTextCache = globalTextStyle(TextStyle(fontSize = 13.sp, lineHeight = 17.sp, fontWeight = FontWeight.Medium, letterSpacing = (-0.01).em, color = Quiet))
internal val LineText: TextStyle get() = LineTextCache.current()

// ---- requests -----------------------------------------------------------------------------------------------------

/** someone who wants in gets a proper card; ones you're still waiting on are a quiet line */
@Composable
internal fun RequestCards(requests: List<FriendRequest>) {
    if (requests.isEmpty()) return
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, top = 18.dp)) {
        requests.sortedByDescending { it.incoming }.forEach { req ->
            val name = req.profile.displayName.ifBlank { req.profile.username }
            if (req.incoming) Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(28.dp))
                    .background(CardColor)
                    .background(Brush.linearGradient(listOf(friendColor(name).copy(alpha = 0.3f), Color.Transparent)))
                    .padding(16.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(name, null, 54.dp, userId = req.profile.id)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text("$name wants to be friends", style = NameText, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("@${req.profile.username}", style = LineText, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
                Spacer(Modifier.height(14.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    BigPill("Accept", R.drawable.check, Modifier.weight(1f)) { scope.launch { Social.accept(req.profile.id) } }
                    GlassButton(R.drawable.close, "Decline $name") { scope.launch { Social.remove(req.profile.id) } }
                }
            } else Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = 6.dp)) {
                Avatar(name, null, 34.dp, userId = req.profile.id)
                Spacer(Modifier.width(12.dp))
                Text("Waiting for $name to say yes", style = LineText, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Text(
                    "Cancel",
                    style = LineText.copy(color = Color.White, fontWeight = FontWeight.SemiBold),
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable {
                            haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                            scope.launch { Social.remove(req.profile.id) }
                        }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                )
            }
        }
    }
}

// ---- around now ---------------------------------------------------------------------------------------------------

/** whoever's online without music on; the ones who are listening are already up on the stage */
@Composable
internal fun AroundRow(friends: List<Friend>, onOpen: (Friend) -> Unit) {
    val around = remember(friends) { friends.filter { it.shownStatus != "offline" && !it.isListening() } }
    if (around.isEmpty()) return
    SectionLabel("Around now", trailing = "${around.size}")
    LazyRow(contentPadding = PaddingValues(horizontal = FriendsEdge - 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items(around, key = { it.profile.id }) { f ->
            val interaction = remember { MutableInteractionSource() }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .animateItem()
                    .width(88.dp)
                    .pressBounce(interaction, pressedScale = 0.93f)
                    .clickable(interactionSource = interaction, indication = null) { onOpen(f) },
            ) {
                Avatar(f.name(), f.shownStatus, 72.dp, userId = f.profile.id)
                Spacer(Modifier.height(8.dp))
                Text(f.firstName(), style = NameText.copy(fontSize = 14.sp, lineHeight = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(when (f.shownStatus) { "idle" -> "Idle"; "dnd" -> "Busy"; else -> "Online" }, style = LineText.copy(fontSize = 12.sp, lineHeight = 15.sp))
            }
        }
    }
}

// ---- sent to you --------------------------------------------------------------------------------------------------

internal fun timeAgo(at: Long, now: Long = System.currentTimeMillis()): String {
    val minutes = ((now - at) / 60_000L).coerceAtLeast(0)
    return when {
        minutes < 1 -> "just now"
        minutes < 60 -> "${minutes}m ago"
        minutes < 24 * 60 -> "${minutes / 60}h ago"
        else -> "${minutes / (24 * 60)}d ago"
    }
}

/** songs friends sent you, wherever you were when they came in */
@Composable
internal fun SentShelf(friends: List<Friend>) {
    val context = LocalContext.current
    val playerConnection = LocalPlayerConnection.current
    val haptics = LocalHapticFeedback.current
    val inbox by remember(context) { Pings.inbox(context) }.collectAsState(initial = emptyList())
    val sent: List<Pair<SentSong, Friend>> = remember(inbox, friends) {
        val byId = friends.associateBy { it.profile.id }
        inbox.mapNotNull { song -> byId[song.from]?.let { song to it } }.take(12)
    }
    if (sent.isEmpty()) return
    SectionLabel("Sent to you")
    LazyRow(contentPadding = PaddingValues(horizontal = FriendsEdge), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(sent, key = { (song, _) -> song.from + song.id }) { (song, friend) ->
            val interaction = remember { MutableInteractionSource() }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .width(276.dp)
                    .pressBounce(interaction, pressedScale = 0.96f)
                    .clip(RoundedCornerShape(24.dp))
                    .background(CardColor)
                    .clickable(interactionSource = interaction, indication = null) {
                        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                        playSent(playerConnection, song)
                    }
                    .padding(10.dp),
            ) {
                Cover(song.art, 68.dp, 16.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(song.title, style = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (song.artist.isNotBlank()) Text(song.artist, style = LineText, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Spacer(Modifier.height(6.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Avatar(friend.name(), null, 18.dp, userId = friend.profile.id)
                        Spacer(Modifier.width(6.dp))
                        Text("${friend.firstName()}, ${timeAgo(song.at)}", style = LineText.copy(fontSize = 12.sp, lineHeight = 15.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

@Composable
private fun Cover(art: String?, size: Dp, corner: Dp) {
    Box(Modifier.size(size).clip(RoundedCornerShape(corner)).background(CardHi), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.music_note), contentDescription = null, tint = Color.White.copy(alpha = 0.3f), modifier = Modifier.size(size * 0.34f))
        if (art != null) AsyncImage(art.resize(400, 400), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
    }
}

// ---- hot with your friends ------------------------------------------------------------------------------------------

/** "Nova and Ada", "Nova, Ada and 2 more", or whose favourite it is when it's just one of them */
internal fun fansLine(names: List<String>): String = when (names.size) {
    0 -> ""
    1 -> "${names[0]} loves this"
    2 -> "${names[0]} and ${names[1]}"
    else -> "${names[0]}, ${names[1]} and ${names.size - 2} more"
}

@Composable
internal fun HotShelf(friends: List<Friend>) {
    val songs by FriendsHot.songs.collectAsState()
    val playerConnection = LocalPlayerConnection.current
    val haptics = LocalHapticFeedback.current
    LaunchedEffect(friends.map { it.profile.id }.toSet()) { FriendsHot.load(friends.map { it.profile.id }) }
    val byId = remember(friends) { friends.associateBy { it.profile.id } }
    // someone you removed since it was loaded doesn't stay on the row
    val shown = remember(songs, byId) { songs.mapNotNull { hot -> hot.fans.filter { it in byId }.takeIf { it.isNotEmpty() }?.let { HotSong(hot.song, it) } } }
    if (shown.isEmpty()) return
    fun play(index: Int) {
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        playTaste(playerConnection, "Hot with your friends", shown.map { it.song }, index)
    }
    SectionLabel("Hot with your friends", trailing = "Play all") { play(0) }
    LazyRow(contentPadding = PaddingValues(horizontal = FriendsEdge), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        itemsIndexed(shown, key = { _, hot -> hot.song.id }) { index, hot ->
            val fans = hot.fans.mapNotNull { byId[it] }
            val interaction = remember { MutableInteractionSource() }
            Column(
                Modifier
                    .width(156.dp)
                    .pressBounce(interaction, pressedScale = 0.95f)
                    .clickable(interactionSource = interaction, indication = null) { play(index) },
            ) {
                Box {
                    Cover(hot.song.art, 156.dp, 22.dp)
                    // a little shade so the faces stand out on any cover
                    Box(Modifier.matchParentSize().clip(RoundedCornerShape(22.dp)).background(Brush.verticalGradient(0.55f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.5f))))
                    Box(Modifier.align(Alignment.BottomStart).padding(8.dp)) { FaceStack(fans, 28.dp, Color.Black.copy(alpha = 0.55f), max = 3) }
                }
                Spacer(Modifier.height(9.dp))
                Text(hot.song.title, style = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(fansLine(fans.map { it.firstName() }), style = LineText, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

// ---- this week ------------------------------------------------------------------------------------------------------

internal fun listenedFor(minutes: Int): String = when {
    minutes < 60 -> "$minutes min"
    minutes % 60 == 0 -> "${minutes / 60} h"
    else -> "${minutes / 60} h ${minutes % 60} min"
}

/** where you stand in one line: who's ahead of you and by how much, or how far clear you are */
internal fun raceLine(board: List<BoardEntry>): String {
    val mine = board.firstOrNull { it.isMe } ?: return "Play something to join in"
    if (board.size == 1) return "You're the first one in this week"
    val ahead = board.lastOrNull { it.rank < mine.rank }
    if (ahead != null) return "${listenedFor((ahead.minutes - mine.minutes).coerceAtLeast(1))} behind ${ahead.name.substringBefore(' ')}"
    val next = board.first { it.rank > mine.rank }
    val lead = mine.minutes - next.minutes
    return if (lead > 0) "${listenedFor(lead)} ahead of ${next.name.substringBefore(' ')}" else "Neck and neck with ${next.name.substringBefore(' ')}"
}

/** everyone's listening this week as a race: the longest bar is first, and they run out from the left when it shows up */
@Composable
internal fun WeekRace(myPhoto: Any?) {
    val context = LocalContext.current
    val database = com.mochyy.mochymusic.LocalDatabase.current
    val board by Social.board.collectAsState()
    val friends by Social.friends.collectAsState()
    LaunchedEffect(friends.size) {
        Social.uploadWeeks(context, database)
        Social.refreshBoard()
    }
    if (board.isEmpty()) return
    val smooth = rememberSmooth()
    val most = board.maxOf { it.minutes }.coerceAtLeast(1)
    val mine = board.firstOrNull { it.isMe }
    SectionLabel("This week")
    Column(
        Modifier
            .padding(horizontal = FriendsEdge)
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(CardColor)
            .padding(horizontal = 18.dp, vertical = 18.dp),
    ) {
        Text(
            if (mine != null) "You're ${placeOf(mine.rank)}" else "You're not on the board yet",
            style = HomeTitleStyle.copy(fontSize = 28.sp, lineHeight = 32.sp),
            color = Color.White,
        )
        Text(raceLine(board), style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp))
        Spacer(Modifier.height(10.dp))
        board.take(10).forEachIndexed { index, entry ->
            val run = remember(entry.userId) { Animatable(if (smooth) 1f else 0f) }
            LaunchedEffect(entry.userId) {
                kotlinx.coroutines.delay(70L * index)
                run.animateTo(1f, spring(dampingRatio = 0.85f, stiffness = 90f))
            }
            val share = (entry.minutes.toFloat() / most).coerceIn(0f, 1f)
            val fill = when {
                entry.isMe -> Brush.horizontalGradient(FriendsFx.Room)
                entry.rank == 1 -> Brush.horizontalGradient(listOf(Color(0xFFFF9A3C), FriendsFx.Gold))
                else -> Brush.horizontalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.34f)))
            }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                if (entry.isMe && myPhoto != null) {
                    AsyncImage(myPhoto, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(40.dp).clip(CircleShape))
                } else {
                    Avatar(entry.name, null, 40.dp, userId = entry.userId)
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
                            Text(
                                if (entry.isMe) "You" else entry.name,
                                style = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp),
                                maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false),
                            )
                            if (entry.owner) com.mochyy.mochymusic.ui.screens.profile.OwnerMark(14.dp, Modifier.padding(start = 4.dp))
                            // moved up or down since last week
                            val moved = entry.lastRank?.let { it - entry.rank } ?: 0
                            if (moved != 0) Icon(
                                painterResource(if (moved > 0) R.drawable.arrow_upward else R.drawable.arrow_downward),
                                contentDescription = if (moved > 0) "Up since last week" else "Down since last week",
                                tint = if (moved > 0) StatusOnline else StatusDnd,
                                modifier = Modifier.padding(start = 5.dp).size(13.dp),
                            )
                        }
                        Text(listenedFor(entry.minutes), style = LineText.copy(color = if (entry.isMe) Color.White else Quiet, fontWeight = FontWeight.Medium), maxLines = 1, modifier = Modifier.padding(start = 8.dp))
                    }
                    Spacer(Modifier.height(7.dp))
                    Box(
                        Modifier
                            .fillMaxWidth()
                            .height(8.dp)
                            .drawBehind {
                                val round = CornerRadius(size.height / 2f)
                                drawRoundRect(Color.White.copy(alpha = 0.07f), cornerRadius = round)
                                drawRoundRect(fill, size = Size((size.width * share * run.value).coerceIn(size.height, size.width), size.height), cornerRadius = round)
                            },
                    )
                }
            }
        }
    }
}

internal fun placeOf(rank: Int): String = when {
    rank % 100 in 11..13 -> "${rank}th"
    rank % 10 == 1 -> "${rank}st"
    rank % 10 == 2 -> "${rank}nd"
    rank % 10 == 3 -> "${rank}rd"
    else -> "${rank}th"
}

// ---- away -----------------------------------------------------------------------------------------------------------

private const val AwayShown = 4

/** friends who are offline, the first few and the rest behind a tap */
internal fun LazyListScope.awayList(friends: List<Friend>, all: Boolean, onAll: () -> Unit, onOpen: (Friend) -> Unit) {
    val away = friends.filter { it.shownStatus == "offline" }
    if (away.isEmpty()) return
    item(key = "away-label") { SectionLabel("Offline", trailing = "${away.size}") }
    items(if (all) away else away.take(AwayShown), key = { "away-" + it.profile.id }) { f ->
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .animateItem()
                .padding(horizontal = FriendsEdge - 10.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .clickable { onOpen(f) }
                .padding(horizontal = 10.dp, vertical = 8.dp),
        ) {
            Box(Modifier.graphicsLayer { alpha = 0.55f }) { Avatar(f.name(), null, 46.dp, userId = f.profile.id) }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(f.name(), style = NameText.copy(color = Color.White.copy(alpha = 0.85f)), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (f.profile.badge == "owner") com.mochyy.mochymusic.ui.screens.profile.OwnerMark(15.dp, Modifier.padding(start = 5.dp))
                }
                Text(f.lastSeen() ?: "@${f.profile.username}", style = LineText, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
    if (!all && away.size > AwayShown) item(key = "away-more") {
        Box(Modifier.fillMaxWidth().padding(top = 8.dp), contentAlignment = Alignment.Center) { Pill("Show all ${away.size}", onClick = onAll) }
    }
}
