/*
 * A friend's profile as a page of its own: their banner across the top, their picture and moving name over it, what
 * they're playing, their profile song, what you two have in common, their favorites, trophies and most played.
 * Every motion here settles on its own and stays still in smooth mode.
 * Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.ui.screens.friends

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.request.crossfade
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.social.Achievements
import com.mochyy.mochymusic.social.Banners
import com.mochyy.mochymusic.social.FriendStep
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.social.NameStyle
import com.mochyy.mochymusic.social.Pings
import com.mochyy.mochymusic.social.Reactions
import com.mochyy.mochymusic.social.SharedArtist
import com.mochyy.mochymusic.social.ShowcaseSong
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.StyledName
import com.mochyy.mochymusic.social.TasteSong
import com.mochyy.mochymusic.social.friendLevel
import com.mochyy.mochymusic.social.friendSteps
import com.mochyy.mochymusic.social.friendsFor
import com.mochyy.mochymusic.social.lastSeen
import com.mochyy.mochymusic.social.sharedArtistsWithSongs
import com.mochyy.mochymusic.social.sharedSongs
import com.mochyy.mochymusic.social.shortTime
import com.mochyy.mochymusic.social.tasteMatch
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.RingFollows
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.profile.AnthemPlayer
import com.mochyy.mochymusic.ui.screens.profile.CardFinish
import com.mochyy.mochymusic.ui.screens.profile.CardLook
import com.mochyy.mochymusic.ui.screens.profile.CustomFinish
import com.mochyy.mochymusic.ui.screens.profile.OwnerMark
import com.mochyy.mochymusic.ui.screens.profile.OwnerTag
import com.mochyy.mochymusic.ui.screens.profile.ShowcaseCardBack
import com.mochyy.mochymusic.ui.screens.profile.TitleChip
import com.mochyy.mochymusic.ui.screens.profile.TrophyCase
import com.mochyy.mochymusic.ui.screens.profile.cardLookOf
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.Instant
import java.time.temporal.ChronoUnit

private val BannerHeight = 250.dp
private val FaceSize = 116.dp
private val Dim = Color.White.copy(alpha = 0.62f)
private val Glass = Color.White.copy(alpha = 0.07f)
private val PanelShape = RoundedCornerShape(30.dp)

@Composable
internal fun FriendProfilePage(
    friendId: String,
    onBlend: () -> Unit,
    onClose: () -> Unit,
    /** your most played songs, and theirs */
    myTaste: suspend (MusicDatabase) -> List<TasteSong> = { Social.localTaste(it) },
    theirTaste: suspend () -> List<TasteSong> = { Social.tasteOf(friendId).getOrNull().orEmpty() },
) {
    val context = LocalContext.current
    val database = LocalDatabase.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    BackHandler(onBack = onClose)

    val friends by Social.friends.collectAsState()
    // follows the live list, so their song changes here while the page is open
    val friend = friends.firstOrNull { it.profile.id == friendId }
    if (friend == null) {
        // the list can still be on its way when the app comes back; someone who was removed closes right away
        LaunchedEffect(friends.isEmpty()) {
            if (friends.isEmpty()) delay(6_000)
            onClose()
        }
        Box(Modifier.fillMaxSize().background(Color(0xFF0C0C0E)))
        return
    }
    val status = friend.shownStatus
    val now = friend.presence?.takeIf { friend.isListening() }
    val name = friend.name()
    val first = friend.firstName()

    val board by Social.board.collectAsState()
    val pictures by Social.avatars.collectAsState()
    val cards by Social.cards.collectAsState()
    val showcases by Social.showcases.collectAsState()
    val muted by remember(context) { Pings.mutedFriends(context) }.collectAsState(initial = emptySet())
    val inbox by remember(context) { Pings.inbox(context) }.collectAsState(initial = emptyList())
    val showcase = showcases[friendId]
    val week = board.firstOrNull { it.userId == friendId }
    val fromThem = inbox.filter { it.from == friendId }
    val myNow = playerConnection?.mediaMetadata?.collectAsState()?.value

    // their most played and yours, for everything you have in common; null until it's been asked
    var theirs by remember { mutableStateOf<List<TasteSong>?>(null) }
    var mine by remember { mutableStateOf<List<TasteSong>>(emptyList()) }
    LaunchedEffect(friendId) {
        mine = withContext(Dispatchers.IO) { runCatching { myTaste(database) }.getOrDefault(emptyList()) }
        theirs = theirTaste()
    }
    val repeat = theirs.orEmpty()
    val match = if (repeat.isEmpty() || mine.isEmpty()) null else tasteMatch(mine, repeat)
    val songsBoth = remember(mine, theirs) { sharedSongs(mine, theirs.orEmpty()) }
    val artistsBoth = remember(mine, theirs) { sharedArtistsWithSongs(mine, theirs.orEmpty()) }
    val days = remember(friend.since) {
        com.mochyy.mochymusic.social.serverTime(friend.since)?.let { ChronoUnit.DAYS.between(it, Instant.now()).coerceAtLeast(0) } ?: 0L
    }

    // the page takes on their colours: the ones of their name when they picked some, else the one of their letter
    val look = NameStyle.of(showcase?.nameStyle)
    val colors = remember(look, name) { if (look != NameStyle.CLASSIC) look.colors.take(3) else friendColor(name).let { listOf(it, lerp(it, Color(0xFF6A5CFF), 0.6f)) } }
    val page = remember(colors) { lerp(Color(0xFF0B0B0D), colors.first(), 0.07f) }
    val covers = remember(showcase, repeat) { (showcase?.favorites.orEmpty().map { it.art } + repeat.map { it.art }).filterNotNull().distinct().take(12) }

    fun play(title: String, songs: List<TasteSong>, start: Int = 0) {
        haptics.performHapticFeedback(HapticFeedbackType.Confirm)
        playTaste(playerConnection, title, songs, start)
    }

    val scroll = rememberScrollState()
    RingFollows(scroll)
    val top = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val bottom = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues().calculateBottomPadding()
    val bannerHeight = BannerHeight + top

    // the tab underneath must not catch taps that land between things here
    Box(Modifier.fillMaxSize().background(page).clickable(interactionSource = null, indication = null) {}) {
        Column(Modifier.fillMaxSize().verticalScroll(scroll), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.fillMaxWidth()) {
                FriendBanner(friendId, showcase?.banner, covers, colors, page, scroll, Modifier.fillMaxWidth().height(bannerHeight))
                Column(Modifier.fillMaxWidth().widthIn(max = 640.dp).padding(start = FriendsEdge, end = FriendsEdge, top = bannerHeight - FaceSize * 0.62f)) {
                    ProfileFace(name, friendId, status, now != null, colors)
                    Spacer(Modifier.height(12.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        StyledName(
                            name,
                            look,
                            fallback = listOf(Color.White, Color.White),
                            type = HomeTitleStyle.copy(
                                fontSize = when { name.length > 16 -> 26.sp; name.length > 11 -> 32.sp; else -> 38.sp },
                                lineHeight = 43.sp,
                                fontWeight = FontWeight.Black,
                                letterSpacing = (-1.2).sp,
                            ),
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        if (friend.profile.badge == "owner") OwnerMark(26.dp, Modifier.padding(start = 8.dp))
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("@${friend.profile.username}", style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp, color = Dim), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                        Text(
                            "  ·  " + when {
                                now != null -> "Listening now"
                                status == "online" -> "Online"
                                status == "idle" -> "Idle"
                                status == "dnd" -> "Do not disturb"
                                else -> friend.lastSeen() ?: "Offline"
                            },
                            style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp, color = if (status == "offline") Dim else statusColor(status)),
                            maxLines = 1,
                        )
                    }
                    showcase?.bio?.let {
                        Text(it, style = NameText.copy(fontWeight = FontWeight.Medium, lineHeight = 22.sp, color = Color.White.copy(alpha = 0.9f)), modifier = Modifier.padding(top = 12.dp))
                    }
                    val title = showcase?.pinned?.firstOrNull()?.let { Achievements.byId(it) }
                    if (title != null || friend.profile.badge == "owner") Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.padding(top = 12.dp).horizontalScroll(rememberScrollState()),
                    ) {
                        if (friend.profile.badge == "owner") OwnerTag()
                        title?.let { TitleChip(it) }
                    }
                }
            }

            Column(Modifier.fillMaxWidth().widthIn(max = 640.dp).padding(horizontal = FriendsEdge)) {
                Spacer(Modifier.height(18.dp))
                Numbers(match, theirs != null, week?.minutes ?: 0, week?.rank, days)

                // ---- what you can do ----
                Spacer(Modifier.height(16.dp))
                val reachable = status != "offline"
                var reacting by remember { mutableStateOf(false) }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    val jam = now?.jamCode
                    when {
                        jam != null -> BigPill("Join room", R.drawable.group, Modifier.weight(1f)) {
                            scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } }
                        }
                        now != null -> BigPill("Play along", R.drawable.play, Modifier.weight(1f)) { playAlong(playerConnection, friend) }
                        else -> BigPill("Play your Blend", R.drawable.ic_mix_it, Modifier.weight(1f), onClick = onBlend)
                    }
                    GlassButton(R.drawable.re_smile, "React") {
                        if (reachable) reacting = !reacting
                        else TopToaster.show("Reactions reach $first while their app is open", iconRes = R.drawable.re_smile)
                    }
                    GlassButton(R.drawable.send_chat, "Send what you're playing") {
                        when {
                            myNow == null || !Pings.canSend(myNow.id) -> TopToaster.show("Play a song first, then send it to $first", iconRes = R.drawable.send_chat)
                            !reachable -> TopToaster.show("Songs reach $first while their app is open", iconRes = R.drawable.send_chat)
                            else -> {
                                val sent = Pings.send(friend, TasteSong(myNow.id, myNow.title, myNow.artists.joinToString(", ") { it.name }, myNow.thumbnailUrl))
                                haptics.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                                if (sent) TopToaster.show("Sent ${myNow.title} to $first", thumbnail = myNow.thumbnailUrl, iconRes = R.drawable.send_chat)
                            }
                        }
                    }
                }
                AnimatedVisibility(reacting && reachable) {
                    Row(horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth().padding(top = 14.dp)) {
                        Reactions.Emoji.forEach { emoji ->
                            ReactionButton(emoji, enabled = true, size = 48.dp) {
                                val sent = Reactions.send(friend, emoji)
                                haptics.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                                sent
                            }
                        }
                    }
                }

                if (now != null) {
                    Spacer(Modifier.height(16.dp))
                    NowPlaying(now.songTitle.orEmpty(), now.songArtist, now.songArtwork) { playAlong(playerConnection, friend) }
                }
                AnthemPlayer(showcase, key = friendId)

                // ---- the two of you ----
                Heading("You and $first")
                Together(
                    first = first,
                    name = name,
                    friendId = friendId,
                    myPhoto = rememberMyPhoto(),
                    match = match,
                    asked = theirs != null,
                    theyShare = repeat.isNotEmpty(),
                    steps = friendSteps(first, artistsBoth.size, songsBoth.size, fromThem.size, days, match),
                )
                if (songsBoth.isNotEmpty()) {
                    Heading(if (songsBoth.size == 1) "The song you both play" else "${songsBoth.size} songs you both play", "Play all") { play("You and $first", songsBoth) }
                    SongsBoth(songsBoth, name, friendId, rememberMyPhoto()) { play("You and $first", songsBoth, it) }
                }
                if (artistsBoth.isNotEmpty()) {
                    Heading(if (artistsBoth.size == 1) "The artist you share" else "Artists you share")
                    ArtistsBoth(artistsBoth) { play("${it.name} · you and $first", it.songs) }
                }
                // without music on, the big button up top is already the Blend
                if (now != null) {
                    Spacer(Modifier.height(22.dp))
                    BlendTile(name, onBlend)
                }
                if (fromThem.isNotEmpty()) {
                    Heading("Songs $first sent you")
                    SentToYou(fromThem, Modifier.toTheEdge(), FriendsEdge) { playSent(playerConnection, it) }
                }

                // ---- what makes them them ----
                val favorites = showcase?.favorites.orEmpty()
                if (favorites.isNotEmpty()) {
                    val songs = favorites.map { TasteSong(it.id, it.title, it.artist, it.art) }
                    Heading("$first's favorites", if (favorites.size > 1) "Play all" else null) { play("$first's favorites", songs) }
                    Favorites(favorites) { play("$first's favorites", songs, it) }
                }
                val earned = showcase?.badges.orEmpty().filter { Achievements.byId(it) != null }.toSet()
                if (earned.isNotEmpty()) {
                    Heading("Trophies", "${earned.size} of ${Achievements.all.size}")
                    TrophyCase(earned, stats = null, start = showcase?.pinned?.firstOrNull())
                }
                if (repeat.isNotEmpty()) {
                    Heading("On repeat", "Play all") { play("$first's on repeat", repeat) }
                    OnRepeat(repeat) { play("$first's on repeat", repeat, it) }
                }

                Heading("$first's card", "Tap to flip")
                var flipped by remember(friendId) { mutableStateOf(false) }
                LeaningIdCard(
                    name = name,
                    photo = pictures[friendId],
                    number = friend.profile.friendCode,
                    caption = "@${friend.profile.username}",
                    owner = friend.profile.badge == "owner",
                    flipped = flipped,
                    onClick = { flipped = !flipped },
                    inset = 0.dp,
                    back = { ShowcaseCardBack(showcase, first) },
                    look = cardLookOf(cards[friendId]) ?: CardLook(CardFinish.GRAPHITE, CustomFinish.Default),
                )

                // removing takes two taps, so a slip of the thumb doesn't lose a friend
                var sure by remember { mutableStateOf(false) }
                Text(
                    if (sure) "Tap again to remove $name" else "Remove friend",
                    style = NameText.copy(color = StatusDnd, fontSize = 15.sp),
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .padding(top = 26.dp)
                        .fillMaxWidth()
                        .clip(CircleShape)
                        .clickable {
                            if (!sure) {
                                haptics.performHapticFeedback(HapticFeedbackType.Reject)
                                sure = true
                            } else {
                                scope.launch { Social.remove(friendId) }
                                TopToaster.show("Removed $name", iconRes = R.drawable.group)
                                onClose()
                            }
                        }
                        .padding(vertical = 14.dp),
                )
                Spacer(Modifier.height(bottom + 24.dp))
            }
        }

        // ---- the bar that stays: their name comes into it once the big one has gone ----
        val gone = (bannerHeight + 40.dp).value
        TopBar(
            top = top,
            page = page,
            shown = { density -> ((scroll.value - gone * density) / (50f * density)).coerceIn(0f, 1f) },
            onClose = onClose,
            muted = friendId in muted,
            onMute = {
                val isMuted = friendId in muted
                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                scope.launch { Pings.setMuted(context, friendId, !isMuted) }
                TopToaster.show(if (isMuted) "You'll get a ping when $first starts listening" else "Muted pings from $first", iconRes = R.drawable.notification)
            },
        ) {
            Avatar(name, null, 30.dp, userId = friendId)
            Spacer(Modifier.width(10.dp))
            Text(name, style = NameText.copy(fontWeight = FontWeight.Bold), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** as wide as the page again, so a row that scrolls runs out under the screen's edge instead of stopping short of it */
private fun Modifier.toTheEdge(edge: Dp = FriendsEdge) = layout { measurable, constraints ->
    val more = edge.roundToPx()
    val placed = measurable.measure(constraints.copy(minWidth = constraints.maxWidth + more * 2, maxWidth = constraints.maxWidth + more * 2))
    layout(constraints.maxWidth, placed.height) { placed.place(-more, 0) }
}

// ---- the top --------------------------------------------------------------------------------------------------------

/** their own banner, moving when it's one that moves; a drifting wall of the covers they love until it's in, or when they have none */
@Composable
private fun FriendBanner(friendId: String, wire: String?, covers: List<String>, colors: List<Color>, page: Color, scroll: ScrollState, modifier: Modifier) {
    val context = LocalContext.current
    val smooth = rememberSmooth()
    var asked by remember(friendId, wire) { mutableStateOf(wire == null) }
    var broken by remember(friendId, wire) { mutableStateOf(false) }
    val file by produceState<File?>(null, friendId, wire) {
        value = Banners.of(context.applicationContext, friendId, wire)
        asked = true
    }
    // the banner fades in over their colours on its own: a fade by the picture itself could keep a gif from moving
    var ready by remember(friendId, wire) { mutableStateOf(false) }
    val seen by animateFloatAsState(if (ready) 1f else 0f, tween(if (smooth) 0 else 450), label = "banner")
    Box(modifier.clipToBounds()) {
        // it falls behind a little as the page moves up
        Box(Modifier.fillMaxSize().graphicsLayer { translationY = scroll.value * 0.42f }) {
            if (asked && (file == null || broken)) CoverWall(covers, colors, still = smooth) else if (seen < 1f) AuroraBackdrop(colors)
            file?.takeIf { !broken }?.let {
                AsyncImage(
                    model = remember(it, smooth) {
                        ImageRequest.Builder(context).data(it).crossfade(false)
                            // smooth mode shows its first picture and leaves it there
                            .apply { if (smooth) decoderFactory(coil3.decode.BitmapFactoryDecoder.Factory()).memoryCacheKey("${it.name}-still") }
                            .build()
                    },
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    onSuccess = { ready = true },
                    onError = { broken = true },
                    modifier = Modifier.fillMaxSize().graphicsLayer { alpha = seen },
                )
            }
        }
        Box(
            Modifier.fillMaxSize().background(
                Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.42f), 0.3f to Color.Transparent, 0.55f to Color.Transparent, 0.85f to page.copy(alpha = 0.72f), 1f to page),
            ),
        )
    }
}

@Composable
private fun CoverWall(covers: List<String>, colors: List<Color>, still: Boolean) {
    if (covers.size < 3) {
        AuroraBackdrop(colors)
        return
    }
    val drift = remember { Animatable(0f) }
    LaunchedEffect(still) { if (!still) drift.animateTo(1f, tween(26_000, easing = FastOutSlowInEasing)) }
    Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
        Column(
            verticalArrangement = Arrangement.spacedBy(10.dp),
            modifier = Modifier.requiredWidth(1100.dp).requiredHeight(480.dp).graphicsLayer { rotationZ = -11f },
        ) {
            repeat(4) { row ->
                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    modifier = Modifier.graphicsLayer { translationX = (if (row % 2 == 0) -1f else 1f) * (drift.value * 130f - 40f) * density },
                ) {
                    repeat(9) { i ->
                        AsyncImage(
                            covers[(i * 5 + row * 3) % covers.size].resize(300, 300),
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(112.dp).clip(RoundedCornerShape(16.dp)).background(Color(0xFF1C1C1E)),
                        )
                    }
                }
            }
        }
        Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(colors.first().copy(alpha = 0.32f), Color.Black.copy(alpha = 0.3f), colors.last().copy(alpha = 0.32f)))))
    }
}

/** their picture in a ring: the colours go round it while they listen, else it's the colour of their status */
@Composable
private fun ProfileFace(name: String, friendId: String, status: String, listening: Boolean, colors: List<Color>) {
    val smooth = rememberSmooth()
    val enter = remember { Animatable(if (smooth) 1f else 0.7f) }
    LaunchedEffect(Unit) { enter.animateTo(1f, spring(dampingRatio = 0.55f, stiffness = Spring.StiffnessLow)) }
    val spin = rememberSettlingSpin(listening, turns = if (listening) 4f else 0f, millis = 14_000)
    val ring = if (listening) FriendsFx.Live else if (status == "offline") listOf(Color(0xFF4A4A50), Color(0xFF4A4A50)) else (colors + colors.first())
    Box(
        Modifier
            .size(FaceSize)
            .graphicsLayer { scaleX = enter.value; scaleY = enter.value }
            .drawBehind {
                val line = 4.dp.toPx()
                drawCircle(Color.Black.copy(alpha = 0.55f))
                rotate(spin()) { drawCircle(Brush.sweepGradient(ring), radius = size.minDimension / 2f - line / 2f, style = Stroke(line)) }
            }
            .padding(8.dp),
    ) {
        Avatar(name, null, FaceSize - 16.dp, userId = friendId)
        Box(Modifier.align(Alignment.BottomEnd)) { StatusDot(status, 27.dp, Color(0xFF0B0B0D)) }
    }
}

/** the numbers under their name, like any profile has */
@Composable
private fun Numbers(match: Int?, asked: Boolean, minutes: Int, rank: Int?, days: Long) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Glass).padding(vertical = 14.dp)) {
        Number(if (match != null) "$match%" else if (asked) "–" else "…", "match", Modifier.weight(1f))
        Number(if (minutes > 0) shortTime(minutes) else "0m", if (minutes > 0 && rank != null) "this week, #$rank" else "this week", Modifier.weight(1.15f))
        Number(friendsFor(days), if (days < 1) "new friends" else "of friendship", Modifier.weight(1.15f))
    }
}

@Composable
private fun Number(value: String, label: String, modifier: Modifier) {
    Column(modifier.padding(horizontal = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = HomeTitleStyle.copy(fontSize = 19.sp, lineHeight = 24.sp), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(label, style = LineText.copy(fontSize = 12.sp, lineHeight = 16.sp, color = Dim), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun TopBar(top: Dp, page: Color, shown: (Float) -> Float, onClose: () -> Unit, muted: Boolean, onMute: () -> Unit, title: @Composable () -> Unit) {
    Box(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(top + 62.dp).graphicsLayer { alpha = shown(density) }.background(page))
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = top + 9.dp).fillMaxWidth()) {
            RoundButton(R.drawable.arrow_back, "Back", onClick = onClose)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.weight(1f).padding(horizontal = 12.dp).graphicsLayer {
                    alpha = shown(density)
                    translationY = (1f - alpha) * 10f * density
                },
            ) { title() }
            RoundButton(R.drawable.notification, if (muted) "Pings muted" else "Pings on", off = muted, onClick = onMute)
        }
    }
}

/** a dark round button that reads on any banner; [off] crosses it out */
@Composable
private fun RoundButton(icon: Int, label: String, off: Boolean = false, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    Box(
        Modifier
            .pressBounce(press, pressedScale = 0.86f)
            .size(44.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.45f))
            .clickable(interactionSource = press, indication = null, onClickLabel = label, onClick = onClick)
            .drawBehind {
                if (off) drawLine(Color.White, center.copy(x = center.x - size.width * 0.2f, y = center.y - size.height * 0.2f), center.copy(x = center.x + size.width * 0.2f, y = center.y + size.height * 0.2f), 2.dp.toPx())
            },
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), contentDescription = label, tint = Color.White.copy(alpha = if (off) 0.5f else 1f), modifier = Modifier.size(20.dp)) }
}

@Composable
private fun Heading(text: String, trailing: String? = null, onTrailing: (() -> Unit)? = null) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(top = 34.dp, bottom = 13.dp)) {
        Text(text, style = HomeTitleStyle.copy(fontSize = 22.sp, lineHeight = 26.sp), color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        if (trailing != null) Text(
            trailing,
            style = LineText.copy(color = if (onTrailing != null) Color.White else Dim, fontWeight = FontWeight.SemiBold),
            maxLines = 1,
            modifier = Modifier.padding(start = 10.dp).then(
                if (onTrailing == null) Modifier else Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.12f)).clickable(onClick = onTrailing).padding(horizontal = 14.dp, vertical = 9.dp),
            ),
        )
    }
}

/** the song they're on, on a record that's turning */
@Composable
private fun NowPlaying(title: String, artist: String?, art: String?, onPlay: () -> Unit) {
    val spin = rememberSettlingSpin(title, turns = 4f, millis = 12_000)
    val press = remember { MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .pressBounce(press, pressedScale = 0.98f)
            .clip(PanelShape)
            .background(Brush.horizontalGradient(listOf(FriendsFx.Live[0].copy(alpha = 0.34f), FriendsFx.Live[2].copy(alpha = 0.18f))))
            .clickable(interactionSource = press, indication = null, onClickLabel = "Play along", onClick = onPlay)
            .padding(14.dp),
    ) {
        Box(Modifier.size(width = 112.dp, height = 76.dp)) {
            Vinyl(FriendsFx.Live.take(3), spin, Modifier.size(72.dp).align(Alignment.CenterEnd))
            AsyncImage(art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(76.dp).clip(RoundedCornerShape(16.dp)).background(Color(0xFF26262C)))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                EqualizerBars(Modifier.padding(end = 7.dp).size(width = 11.dp, height = 10.dp), color = Color.White)
                Text("Playing right now", style = LineText.copy(color = Color.White.copy(alpha = 0.8f)), maxLines = 1)
            }
            Spacer(Modifier.height(3.dp))
            Text(title, style = NameText.copy(fontSize = 17.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold), maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (!artist.isNullOrBlank()) Text(artist, style = LineText.copy(color = Dim), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

// ---- the two of you -------------------------------------------------------------------------------------------------

/** both your pictures: the more your music matches, the closer they slide together; and what you've reached so far */
@Composable
private fun Together(first: String, name: String, friendId: String, myPhoto: Any?, match: Int?, asked: Boolean, theyShare: Boolean, steps: List<FriendStep>) {
    val smooth = rememberSmooth()
    val close = remember { Animatable(0f) }
    LaunchedEffect(match, smooth) {
        val to = (match ?: 0) / 100f
        if (smooth) close.snapTo(to) else { delay(250); close.animateTo(to, spring(dampingRatio = 0.6f, stiffness = 60f)) }
    }
    val done = steps.count { it.done }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .fillMaxWidth()
            .clip(PanelShape)
            .background(Brush.verticalGradient(listOf(Color(0xFF7B4DFF).copy(alpha = 0.42f), Color(0xFF2F8CFF).copy(alpha = 0.2f), Color(0xFF14C2A3).copy(alpha = 0.16f))))
            .padding(horizontal = 18.dp, vertical = 22.dp),
    ) {
        Box(Modifier.fillMaxWidth().height(92.dp), contentAlignment = Alignment.Center) {
            // a line between you that gets shorter as you get closer
            Spacer(
                Modifier.fillMaxSize().drawBehind {
                    val gap = gapFor(close.value) * density
                    drawLine(Brush.horizontalGradient(listOf(Color(0xFFB57BFF), Color(0xFF14C2A3)), center.x - gap, center.x + gap), center.copy(x = center.x - gap), center.copy(x = center.x + gap), 3.dp.toPx())
                },
            )
            Box(Modifier.graphicsLayer { translationX = gapFor(close.value) * density }.background(Color(0xFF1B1A2B), CircleShape).padding(4.dp)) { Avatar(name, null, 80.dp, userId = friendId) }
            Box(Modifier.graphicsLayer { translationX = -gapFor(close.value) * density }.background(Color(0xFF1B1A2B), CircleShape).padding(4.dp)) { MyFace(myPhoto, 80.dp) }
        }
        Spacer(Modifier.height(14.dp))
        Text(
            when {
                match != null -> "$match% in sync"
                !asked -> "Comparing your music…"
                else -> friendLevel(steps)
            },
            style = HomeTitleStyle.copy(fontSize = 30.sp, lineHeight = 35.sp, fontWeight = FontWeight.Black),
            color = Color.White,
            textAlign = TextAlign.Center,
        )
        Text(
            when {
                match == null && !asked -> "One second"
                match == null && !theyShare -> "$first hasn't got enough plays to compare yet"
                match == null -> "Play a few more songs to see your match"
                match >= 80 -> "Basically music twins"
                match >= 60 -> "Your taste lines up a lot"
                match >= 35 -> "Some overlap, lots to swap"
                else -> "Total opposites, so show each other something new"
            },
            style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp, color = Color.White.copy(alpha = 0.78f)),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 2.dp),
        )

        Spacer(Modifier.height(20.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp), modifier = Modifier.fillMaxWidth()) {
            repeat(steps.size) { i ->
                val lit by animateFloatAsState(if (i < done) 1f else 0f, tween(if (smooth) 0 else 420, delayMillis = if (smooth) 0 else 300 + i * 110), label = "step")
                Box(Modifier.weight(1f).height(7.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f))) {
                    Box(Modifier.fillMaxHeight().fillMaxWidth(lit).background(Color.White))
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(top = 10.dp)) {
            Text(friendLevel(steps), style = NameText.copy(fontWeight = FontWeight.Bold), modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("$done of ${steps.size}", style = LineText.copy(color = Color.White.copy(alpha = 0.78f)))
        }
        steps.firstOrNull { !it.done }?.let {
            Text("Next: ${it.next}", style = LineText.copy(color = Color.White.copy(alpha = 0.78f)), modifier = Modifier.fillMaxWidth().padding(top = 2.dp))
        }
        if (done > 0) Row(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.toTheEdge(18.dp).padding(top = 14.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 18.dp),
        ) {
            steps.filter { it.done }.forEach {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.14f)).padding(start = 10.dp, end = 13.dp, top = 7.dp, bottom = 7.dp)) {
                    Icon(painterResource(R.drawable.check), contentDescription = null, tint = Color.White, modifier = Modifier.size(14.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(it.title, style = LineText.copy(color = Color.White, fontWeight = FontWeight.SemiBold), maxLines = 1)
                }
            }
        }
    }
}

// how far each picture is from the middle, in dp: side by side but apart at nothing in common, half over each other at 100%
private fun gapFor(close: Float) = 104f - 78f * close.coerceIn(0f, 1.1f)

@Composable
private fun MyFace(photo: Any?, size: Dp) {
    Box(Modifier.size(size).clip(CircleShape).background(Brush.linearGradient(listOf(Color(0xFF8E7BFF), Color(0xFF4B3BB8)))), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.person), contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.42f))
        if (photo != null) AsyncImage(photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

/** the songs you both play, with both of you on the corner of each cover */
@Composable
private fun SongsBoth(songs: List<TasteSong>, name: String, friendId: String, myPhoto: Any?, onPlay: (Int) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.toTheEdge().horizontalScroll(rememberScrollState()).padding(horizontal = FriendsEdge)) {
        songs.take(12).forEachIndexed { i, song ->
            val press = remember { MutableInteractionSource() }
            Column(
                Modifier
                    .width(138.dp)
                    .pressBounce(press, pressedScale = 0.95f)
                    .clickable(interactionSource = press, indication = null, onClickLabel = "Play ${song.title}") { onPlay(i) },
            ) {
                Box {
                    AsyncImage(song.art?.resize(400, 400), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(138.dp).clip(RoundedCornerShape(24.dp)).background(Color(0xFF26262C)))
                    Row(Modifier.align(Alignment.BottomEnd).padding(8.dp)) {
                        Box(Modifier.background(Color.Black, CircleShape).padding(2.dp)) { MyFace(myPhoto, 26.dp) }
                        Box(Modifier.offset(x = (-9).dp).background(Color.Black, CircleShape).padding(2.dp)) { Avatar(name, null, 26.dp, userId = friendId) }
                    }
                }
                Spacer(Modifier.height(9.dp))
                Text(song.title, style = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (song.artist.isNotBlank()) Text(song.artist, style = LineText.copy(color = Dim), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun ArtistsBoth(artists: List<SharedArtist>, onPlay: (SharedArtist) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.toTheEdge().horizontalScroll(rememberScrollState()).padding(horizontal = FriendsEdge)) {
        artists.forEach { artist ->
            val press = remember { MutableInteractionSource() }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .width(92.dp)
                    .pressBounce(press, pressedScale = 0.93f)
                    .clickable(interactionSource = press, indication = null, onClickLabel = "Play ${artist.name}") { onPlay(artist) },
            ) {
                AsyncImage(artist.art?.resize(300, 300), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(88.dp).clip(CircleShape).background(Color(0xFF26262C)))
                Spacer(Modifier.height(8.dp))
                Text(artist.name, style = NameText.copy(fontSize = 14.sp, lineHeight = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(if (artist.songs.size == 1) "1 song" else "${artist.songs.size} songs", style = LineText.copy(fontSize = 12.sp, lineHeight = 15.sp, color = Dim), maxLines = 1)
            }
        }
    }
}

// ---- their favorites ------------------------------------------------------------------------------------------------

/** number one gets the whole width, the rest follow on a shelf with their place standing behind the cover */
@Composable
private fun Favorites(songs: List<ShowcaseSong>, onPlay: (Int) -> Unit) {
    val best = songs.first()
    val press = remember { MutableInteractionSource() }
    Box(
        Modifier
            .fillMaxWidth()
            .aspectRatio(1.06f)
            .pressBounce(press, pressedScale = 0.98f)
            .clip(RoundedCornerShape(36.dp))
            .background(Color(0xFF26262C))
            .clickable(interactionSource = press, indication = null, onClickLabel = "Play ${best.title}") { onPlay(0) },
    ) {
        AsyncImage(best.art?.resize(1000, 1000), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.2f), 0.45f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.88f))))
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.padding(16.dp).clip(CircleShape).background(Brush.horizontalGradient(listOf(Color(0xFFFFE9A6), FriendsFx.Gold))).padding(start = 11.dp, end = 14.dp, top = 8.dp, bottom = 8.dp),
        ) {
            Icon(painterResource(R.drawable.crown), contentDescription = null, tint = Color(0xFF4A3200), modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(7.dp))
            Text("All-time number one", style = LineText.copy(color = Color(0xFF4A3200), fontWeight = FontWeight.Bold), maxLines = 1)
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(20.dp)) {
            Column(Modifier.weight(1f)) {
                Text(best.title, style = HomeTitleStyle.copy(fontSize = 29.sp, lineHeight = 32.sp, fontWeight = FontWeight.Black), color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
                if (best.artist.isNotBlank()) Text(best.artist, style = LineText.copy(fontSize = 16.sp, lineHeight = 21.sp, color = Color.White.copy(alpha = 0.78f)), maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.width(14.dp))
            Box(Modifier.size(54.dp).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.Black, modifier = Modifier.size(22.dp))
            }
        }
    }
    if (songs.size > 1) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.toTheEdge().padding(top = 16.dp).horizontalScroll(rememberScrollState()).padding(horizontal = FriendsEdge)) {
        songs.drop(1).forEachIndexed { i, song ->
            val rank = i + 2
            val metal = when (rank) { 2 -> FriendsFx.Silver; 3 -> FriendsFx.Bronze; else -> Color.White.copy(alpha = 0.5f) }
            val tap = remember { MutableInteractionSource() }
            Box(
                Modifier
                    .width(if (rank >= 10) 188.dp else 160.dp)
                    .pressBounce(tap, pressedScale = 0.95f)
                    .clickable(interactionSource = tap, indication = null, onClickLabel = "Play ${song.title}") { onPlay(i + 1) },
            ) {
                Text(
                    "$rank",
                    style = TextStyle(brush = Brush.verticalGradient(listOf(metal, metal.copy(alpha = metal.alpha * 0.3f))), fontSize = 118.sp, lineHeight = 118.sp, fontWeight = FontWeight.Black, letterSpacing = (-8).sp),
                    maxLines = 1,
                    softWrap = false,
                    modifier = Modifier.align(Alignment.TopStart).offset(y = 4.dp),
                )
                Column(Modifier.align(Alignment.TopEnd).width(112.dp)) {
                    AsyncImage(song.art?.resize(400, 400), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(112.dp).clip(RoundedCornerShape(22.dp)).background(Color(0xFF26262C)))
                    Spacer(Modifier.height(8.dp))
                    Text(song.title, style = NameText.copy(fontSize = 14.sp, lineHeight = 17.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (song.artist.isNotBlank()) Text(song.artist, style = LineText.copy(fontSize = 12.sp, lineHeight = 15.sp, color = Dim), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}
