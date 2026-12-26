// the friends tab, in the profile page's look: your id card up top (it leans with your finger and the phone),
// then listen together, adding friends, requests and what everyone is playing right now

package com.mochyy.mochymusic.ui.screens.friends

import com.mochyy.mochymusic.ui.screens.profile.showEditProfileSheet
import androidx.compose.material.icons.rounded.WorkspacePremium
import android.content.ClipData
import android.content.Intent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.material3.pulltorefresh.pullToRefresh
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import com.mochyy.mochymusic.viewmodels.HomePull
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.lifecycle.repeatOnLifecycle
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.heightIn
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ProfilePicUriKey
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.lastSeen
import com.mochyy.mochymusic.social.FriendRequest
import com.mochyy.mochymusic.social.JamSession
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.Pings
import com.mochyy.mochymusic.social.Reactions
import com.mochyy.mochymusic.social.SocialProfile
import com.mochyy.mochymusic.social.SocialShareListeningKey
import com.mochyy.mochymusic.social.SocialState
import com.mochyy.mochymusic.social.SocialStatus
import com.mochyy.mochymusic.social.SocialStatusKey
import com.mochyy.mochymusic.ui.component.AppSwitch
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.damageBoundary
import com.mochyy.mochymusic.ui.screens.audiolab.trackOnScreen
import com.mochyy.mochymusic.ui.component.rememberDeviceTilt
import com.mochyy.mochymusic.ui.screens.setup.onboarding.IdCardAspect
import com.mochyy.mochymusic.ui.screens.setup.onboarding.ProfileIdCard
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlin.math.cos
import kotlin.math.sin

// discord's colours, so the dots read the way people already know them
val StatusOnline = Color(0xFF23A55A)
val StatusIdle = Color(0xFFF0B232)
val StatusDnd = Color(0xFFF23F43)
val StatusOffline = Color(0xFF80848E)

fun statusColor(wire: String): Color = when (wire) {
    "online" -> StatusOnline
    "idle" -> StatusIdle
    "dnd" -> StatusDnd
    else -> StatusOffline
}

private fun SocialStatus.hint(): String = when (this) {
    SocialStatus.ONLINE -> "Friends see you and your music"
    SocialStatus.IDLE -> "Shown as away"
    SocialStatus.DND -> "Shown as busy"
    SocialStatus.INVISIBLE -> "You look offline, your music is hidden"
}

// the same greys the id card uses, so everything under it reads as one set
// how long the card keeps swaying after it shows up or gets touched, before it settles and lets the screen rest
private const val CardAwakeMillis = 10_000L

private val Surface = Color(0xFF1C1C1E)
private val SurfaceHi = Color(0xFF2F2F2F)
private val Muted = Color(0xFFB5B5B5)
private val Faint = Color(0xFF7A7A7A)
private val Title = TextStyle(fontWeight = FontWeight.Bold, fontSize = 23.sp, letterSpacing = (-0.6).sp, color = Color.White)
private val Mono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = Muted, letterSpacing = 0.6.sp)
private val Body: TextStyle get() = NameText.copy(fontSize = 15.sp, fontWeight = FontWeight.Medium)
private val Small: TextStyle get() = LineText.copy(color = Muted)

/** set while the friends page is opening out of the profile page's id card, so your card here can be where the photo and name land */
internal class FriendsMorphLink(val state: com.mochyy.mochymusic.ui.screens.profile.ProfileMorphState) {
    /** the landing card's name, so the flying copy is drawn in exactly its type */
    var landingName by mutableStateOf<androidx.compose.ui.text.TextLayoutResult?>(null)
}

internal val LocalFriendsMorph = androidx.compose.runtime.staticCompositionLocalOf<FriendsMorphLink?> { null }

/** [onClose] puts a back button by the title, for when the page opens over the profile page instead of as its tab */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun FriendsScreen(navController: NavController, onClose: (() -> Unit)? = null) {
    val context = LocalContext.current
    val state by Social.state.collectAsState()
    val (localName) = rememberPreference(UsernameKey, "")
    val (photoPref) = rememberPreference(ProfilePicUriKey, "")
    val photo: Any? = photoPref.takeIf { it.isNotBlank() }?.let { if (it.contains("://")) it else "file://$it" }

    val lifecycle = androidx.lifecycle.compose.LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle) {
        Social.start(context)
        // while the tab is open and on screen, check every half minute so someone who closed the app turns offline here too;
        // with the app in the background it stops, it used to keep asking the server for as long as the tab stayed open
        lifecycle.repeatOnLifecycle(androidx.lifecycle.Lifecycle.State.STARTED) {
            while (true) {
                Social.refreshFriends()
                kotlinx.coroutines.delay(30_000)
            }
        }
    }
    // a new profile picture goes out to friends too
    LaunchedEffect(state, photoPref) {
        if (state is SocialState.Ready) Social.uploadAvatar(context)
    }
    // the name friends see follows your profile's name
    LaunchedEffect(state, localName) {
        if (state is SocialState.Ready && localName.isNotBlank()) Social.syncDisplayName(localName)
    }

    val scope = rememberCoroutineScope()
    val friends by Social.friends.collectAsState()
    var openFriend by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    // opened by tapping the id card on the profile page: your photo and name are flying to your card here, so that's the page to open on
    val openedFromCard = LocalFriendsMorph.current != null
    var tab by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(if (openedFromCard) FriendsTab.You else FriendsTab.People) }
    // each page keeps its own place
    val listStates = FriendsTab.entries.map { rememberLazyListState() }
    val listState = listStates[tab.ordinal]
    com.mochyy.mochymusic.ui.component.RingFollows(listState)
    val requests by Social.requests.collectAsState()
    val waiting = requests.count { it.incoming }
    // the friends a Blend is open with, and whether the group Blend picker is up
    var blendWith by remember { mutableStateOf<List<String>?>(null) }
    var pickingBlend by remember { mutableStateOf(false) }
    var adding by remember { mutableStateOf(false) }
    val room by ListenTogether.session.collectAsState()
    val headerRoom = WindowInsets.statusBars.asPaddingValues().calculateTopPadding() + FriendsHeaderHeight
    var allAway by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }

    // pulling down asks for everything again: your friends, the week and what's hot
    val database = com.mochyy.mochymusic.LocalDatabase.current
    val pullState = androidx.compose.material3.pulltorefresh.rememberPullToRefreshState()
    var pull by remember { mutableStateOf(HomePull.Idle) }
    fun refresh() {
        if (pull != HomePull.Idle) return
        pull = HomePull.Busy
        scope.launch {
            try {
                val started = System.currentTimeMillis()
                val ok = Social.refreshFriends()
                if (ok) {
                    Social.uploadWeeks(context, database)
                    Social.refreshBoard()
                    com.mochyy.mochymusic.social.FriendsHot.load(Social.friends.value.map { it.profile.id }, force = true)
                }
                // a turn of the ring at least, so it doesn't just blink
                kotlinx.coroutines.delay((700 - (System.currentTimeMillis() - started)).coerceAtLeast(0))
                pull = if (ok) HomePull.Done else HomePull.Failed
                kotlinx.coroutines.delay(700)
            } finally {
                pull = HomePull.Idle
            }
        }
    }

    Box(
        Modifier
            .fillMaxSize()
            .pullToRefresh(
                // the mark holds itself up while it works, so the page is free as soon as you let go
                isRefreshing = false,
                state = pullState,
                enabled = state is SocialState.Ready && pull == HomePull.Idle,
                threshold = com.mochyy.mochymusic.ui.screens.HomePullDistance,
                onRefresh = ::refresh,
            ),
    ) {
        val ready = state as? SocialState.Ready
        if (ready == null) LazyColumn(modifier = Modifier.fillMaxSize(), contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues()) {
            // before you're signed in it's a plain title and what's needed next
            item {
                Column(Modifier.windowInsetsPadding(WindowInsets.statusBars)) {
                    if (onClose != null) Pill("Back", icon = R.drawable.arrow_back, modifier = Modifier.padding(start = HomeContentInset - 12.dp, top = 12.dp), onClick = onClose)
                    Text(
                        "Friends",
                        style = Title,
                        modifier = Modifier
                            .padding(start = HomeContentInset, end = HomeContentInset, top = if (onClose != null) 20.dp else 56.dp, bottom = 18.dp),
                    )
                }
            }
            when (val s = state) {
                SocialState.NotSetUp -> item { Notice("Friends isn't set up in this build", "Re:Play needs its friends server address. Ask whoever gave you the app for a new build.") }
                SocialState.Connecting -> item {
                    LeaningIdCard(localName, photo, "··········", "connecting…")
                    Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                    }
                }
                is SocialState.Failed -> item {
                    Notice("Couldn't connect", s.message) { Pill("Try again", primary = true) { Social.start(context) } }
                }
                SocialState.NeedsProfile -> item { ClaimUsername(localName, photo) }
                is SocialState.Ready -> Unit
            }
        } else {
            androidx.compose.animation.AnimatedContent(
                targetState = tab,
                transitionSpec = {
                    // the pages sit side by side, so they come in from the side you're heading to
                    val side = if (targetState.ordinal > initialState.ordinal) 1 else -1
                    (slideInHorizontally(tween(320)) { side * it / 6 } + fadeIn(tween(260))) togetherWith
                        (slideOutHorizontally(tween(260)) { -side * it / 6 } + fadeOut(tween(160)))
                },
                label = "friendsPage",
            ) { page ->
                LazyColumn(
                    state = listStates[page.ordinal],
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues(),
                ) {
                    // the stage runs up under the header; the other pages start below it
                    if (page != FriendsTab.People) item(key = "room") { Spacer(Modifier.height(headerRoom + 10.dp)) }
                    when (page) {
                        FriendsTab.People -> {
                            item(key = "stage") {
                                FriendsStage(
                                    me = ready.me,
                                    friends = friends,
                                    seen = { listStates[FriendsTab.People.ordinal].firstVisibleItemIndex == 0 },
                                    onOpen = { openFriend = it.profile.id },
                                    onAdd = { adding = true },
                                    onRoom = { tab = FriendsTab.Together },
                                )
                            }
                            // each friend is in one place: on the stage while they listen, then around, then offline
                            item(key = "requests") { RequestCards(requests) }
                            item(key = "around") { AroundRow(friends) { openFriend = it.profile.id } }
                            item(key = "sent") { SentShelf(friends) }
                            item(key = "hot") { HotShelf(friends) }
                            if (friends.isNotEmpty()) item(key = "week") { WeekRace(photo) }
                            awayList(friends, all = allAway, onAll = { allAway = true }) { openFriend = it.profile.id }
                        }
                        FriendsTab.Together -> {
                            if (room != null) item(key = "rooms") { ListenTogetherSection() }
                            else {
                                item(key = "open") { OpenRooms(friends) }
                                item(key = "start") { RoomCard(friends) }
                            }
                            item(key = "games") { GamesSection { navController.navigate(GuessGameRoute) } }
                            if (friends.isNotEmpty()) item(key = "blends") {
                                BlendsSection(friends, onOpen = { blendWith = it }, onGroup = { pickingBlend = true })
                            }
                        }
                        FriendsTab.You -> item(key = "card") { MyCard(ready.me, localName, photo, friends.size) }
                    }
                    item(key = "end") { Spacer(Modifier.height(24.dp)) }
                }
            }
            val density = androidx.compose.ui.platform.LocalDensity.current
            FriendsHeader(
                tab = tab,
                waiting = waiting,
                lift = {
                    // over the stage it waits until the cover is nearly gone, on the other pages it comes in right away
                    if (listState.firstVisibleItemIndex > 0) 1f
                    else with(density) {
                        val from = if (tab == FriendsTab.People) 220.dp.toPx() else 4.dp.toPx()
                        (listState.firstVisibleItemScrollOffset - from) / 60.dp.toPx()
                    }
                },
                onClose = onClose,
                onAdd = { adding = true },
                onSelect = { picked ->
                    // the page you're already on goes back to its top
                    if (picked == tab) scope.launch { listState.animateScrollToItem(0) } else tab = picked
                },
            )
        }
        com.mochyy.mochymusic.ui.screens.HomeRefreshMark(pullState, pull, Modifier.align(Alignment.TopCenter))
        ReactionsRain()
    }
    openFriend?.let { id ->
        FriendSheet(id, onBlend = { openFriend = null; blendWith = listOf(id) }) { openFriend = null }
    }
    if (adding) AddFriendSheet(onDismiss = { adding = false })
    if (pickingBlend) BlendPicker(friends, onDismiss = { pickingBlend = false }) { picked ->
        pickingBlend = false
        blendWith = picked
    }
    blendWith?.let { ids ->
        BlendSheet(
            friends = friends.filter { it.profile.id in ids },
            onOpenPlaylist = { id ->
                blendWith = null
                navController.navigate("local_playlist/$id")
            },
            onDismiss = { blendWith = null },
        )
    }
}

// ---- pieces in the profile page's style --------------------------------------------------------------------------

/** a section's title; [trailing] is a small word at its end, a button when it does something */
@Composable
internal fun SectionLabel(text: String, trailing: String? = null, onTrailing: (() -> Unit)? = null) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, top = 30.dp, bottom = 12.dp),
    ) {
        Text(text, style = com.mochyy.mochymusic.ui.component.HomeTitleStyle.copy(fontSize = 21.sp, lineHeight = 25.sp), color = Color.White, modifier = Modifier.weight(1f))
        if (trailing != null) Text(
            trailing,
            style = Small.copy(color = if (onTrailing != null) Color.White else Faint, fontWeight = FontWeight.SemiBold),
            modifier = if (onTrailing == null) Modifier else Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.1f)).clickable(onClick = onTrailing).padding(horizontal = 14.dp, vertical = 8.dp),
        )
    }
}

@Composable
internal fun Panel(content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Surface)
            .padding(18.dp)
            .animateContentSize(),
    ) { content() }
}

@Composable
private fun Notice(title: String, body: String, action: (@Composable () -> Unit)? = null) {
    Panel {
        Text(title, style = Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
        Spacer(Modifier.height(6.dp))
        Text(body, style = Small)
        if (action != null) {
            Spacer(Modifier.height(14.dp))
            action()
        }
    }
}

/** a rounded pill button: white for the main thing, grey for the rest */
@Composable
internal fun Pill(
    text: String,
    modifier: Modifier = Modifier,
    primary: Boolean = false,
    enabled: Boolean = true,
    icon: Int? = null,
    onClick: () -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    // squishes under the finger like mochy's other pills
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = modifier
            .pressBounce(interaction, pressedScale = 0.92f)
            .height(44.dp)
            .clip(CircleShape)
            .background(if (primary) Color.White.copy(alpha = if (enabled) 1f else 0.35f) else SurfaceHi)
            .clickable(interactionSource = interaction, indication = androidx.compose.material3.ripple(), enabled = enabled) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            }
            .padding(horizontal = 18.dp),
    ) {
        val tint = if (primary) Color.Black else Color.White
        if (icon != null) {
            Icon(painterResource(icon), contentDescription = null, tint = tint, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, style = Body.copy(color = tint.copy(alpha = if (enabled) 1f else 0.6f), fontWeight = FontWeight.SemiBold, fontSize = 14.sp))
    }
}

/** a pill text field with a button riding at its right end */
@Composable
internal fun PillField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    action: String,
    busy: Boolean,
    prefix: String? = null,
    onAction: () -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .height(52.dp)
            .clip(CircleShape)
            .background(SurfaceHi)
            .padding(start = 20.dp, end = 4.dp),
    ) {
        if (prefix != null) Text(prefix, style = Body.copy(color = Faint))
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (value.isEmpty()) Text(placeholder, style = Body.copy(color = Faint), maxLines = 1, overflow = TextOverflow.Ellipsis)
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = Body,
                cursorBrush = SolidColor(Color.White),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { onAction() }),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        Spacer(Modifier.width(8.dp))
        Pill(if (busy) "…" else action, primary = true, enabled = !busy && value.isNotBlank(), onClick = onAction)
    }
}

@Composable
private fun StatusDot(wire: String, size: Dp, ring: Color = Color.Black) {
    Box(
        Modifier
            .size(size)
            .border(size * 0.22f, ring, CircleShape)
            .padding(size * 0.22f)
            .clip(CircleShape)
            .background(statusColor(wire)),
    )
}

/** a friend's round picture: their first letter on a colour picked from their name, with their status dot */
@Composable
internal fun Avatar(name: String, status: String?, size: Dp = 48.dp, ring: Color = Color.Black, userId: String? = null) {
    val hue = ((name.lowercase().hashCode() % 360) + 360) % 360
    val tint = Color.hsv(hue.toFloat(), 0.45f, 0.62f)
    val pictures by Social.avatars.collectAsState()
    val picture = userId?.let { pictures[it] }
    Box(Modifier.size(size)) {
        Box(
            Modifier
                .size(size)
                .clip(CircleShape)
                .background(Brush.linearGradient(listOf(tint, tint.copy(alpha = 0.55f).compositeOver(Color.Black)))),
            contentAlignment = Alignment.Center,
        ) {
            Text(name.take(1).uppercase(), color = Color.White, fontWeight = FontWeight.Bold, fontSize = (size.value / 2.4f).sp)
            // their real picture over the letter, once it has arrived
            if (picture != null) {
                AsyncImage(model = picture, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
            }
        }
        if (status != null) Box(Modifier.align(Alignment.BottomEnd)) { StatusDot(status, size * 0.34f, ring) }
    }
}

private fun Color.compositeOver(bg: Color): Color {
    val a = alpha
    return Color(red * a + bg.red * (1 - a), green * a + bg.green * (1 - a), blue * a + bg.blue * (1 - a), 1f)
}

// ---- your card ----------------------------------------------------------------------------------------------------

/** the profile page's id card: leans after your finger, follows the phone's tilt and sways a little on its own */
@Composable
internal fun LeaningIdCard(
    name: String,
    photo: Any?,
    number: String,
    caption: String,
    onClick: (() -> Unit)? = null,
    owner: Boolean = false,
    /** turned over: the card spins round to [back] */
    flipped: Boolean = false,
    back: (@Composable (sheen: () -> Float) -> Unit)? = null,
    /** room on each side of the card */
    inset: Dp = HomeContentInset,
    /** where the photo and name sit, for the profile page's card morph */
    anchors: com.mochyy.mochymusic.ui.screens.setup.onboarding.IdCardAnchors? = null,
    photoAlpha: () -> Float = { 1f },
    nameAlpha: () -> Float = { 1f },
    /** a friend's card finish; null uses your own from settings */
    look: com.mochyy.mochymusic.ui.screens.profile.CardLook? = null,
) {
    // a springy half turn with a little overshoot, so the card lands with weight instead of stopping dead
    val flip by androidx.compose.animation.core.animateFloatAsState(
        if (flipped && back != null) 180f else 0f,
        spring(dampingRatio = 0.62f, stiffness = 170f),
        label = "idCardFlip",
    )
    val tiltX = remember { Animatable(0f) }
    val tiltY = remember { Animatable(0f) }
    var target by remember { mutableStateOf(Offset.Zero) }
    var pressed by remember { mutableStateOf(false) }
    val device = rememberDeviceTilt()
    var sway by remember { mutableFloatStateOf(0f) }
    // the idle sway and the side strip draw a frame every vsync, which also re-blurs the glass bars over them. So
    // they only run while the card can be seen (not under the player, not scrolled away, not mid page change) and
    // for a little while after it shows up or gets touched, then the card eases to rest and the screen goes quiet
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    val onScreen = com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen()
    val held = com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld(onScreen)
    var wokenAt by remember { mutableStateOf(0L) }
    var awake by remember { mutableStateOf(true) }
    val swayAmount = remember { Animatable(0f) }
    LaunchedEffect(wokenAt, flipped) {
        awake = true
        swayAmount.animateTo(1f, tween(700))
        kotlinx.coroutines.delay(CardAwakeMillis)
        awake = false
        swayAmount.animateTo(0f, tween(1400))
    }
    LaunchedEffect(smooth, held) {
        if (smooth) return@LaunchedEffect
        var last = 0L
        while (true) {
            if (held.value || (!awake && swayAmount.value == 0f)) {
                snapshotFlow { !held.value && (awake || swayAmount.value > 0f) }.first { it }
                last = 0L
            }
            withInfiniteAnimationFrameNanos { now ->
                if (last != 0L) sway += ((now - last) / 1_000_000_000f).coerceAtMost(0.05f)
                last = now
            }
        }
    }
    LaunchedEffect(Unit) {
        snapshotFlow { target }.collect { t ->
            val spec = if (t == Offset.Zero) spring<Float>(dampingRatio = 0.42f, stiffness = Spring.StiffnessLow) else spring(stiffness = Spring.StiffnessMediumLow)
            launch { tiltX.animateTo(t.y, spec) }
            launch { tiltY.animateTo(t.x, spec) }
        }
    }
    val pressScale = remember { Animatable(1f) }
    LaunchedEffect(pressed) {
        if (pressed) wokenAt = android.os.SystemClock.uptimeMillis()
        pressScale.animateTo(if (pressed) 0.965f else 1f, spring(dampingRatio = 0.72f, stiffness = 500f))
    }

    Box(
        Modifier
            .padding(horizontal = inset)
            .widthIn(max = 380.dp)
            .fillMaxWidth()
            .aspectRatio(IdCardAspect)
            .trackOnScreen(onScreen)
            .graphicsLayer {
                val amount = swayAmount.value
                rotationX = tiltX.value + device.rotationX + cos(sway * 0.7f) * 2f * amount
                rotationY = tiltY.value + device.rotationY + sin(sway * 0.9f) * 3f * amount + flip
                // it dips back a touch mid turn, like a card flipped between two fingers
                val mid = sin(Math.toRadians(flip.toDouble()).toFloat().coerceIn(0f, Math.PI.toFloat()))
                scaleX = pressScale.value * (1f - 0.06f * mid)
                scaleY = pressScale.value * (1f - 0.06f * mid)
                cameraDistance = 14f * density
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    pressed = true
                    var acc = Offset.Zero
                    var moved = false
                    var released = false
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) {
                            released = true
                            break
                        }
                        acc += change.positionChange()
                        if (acc.getDistance() > 12f) moved = true
                        target = Offset((acc.x * 0.09f).coerceIn(-26f, 26f), (-acc.y * 0.07f).coerceIn(-18f, 18f))
                    }
                    pressed = false
                    target = Offset.Zero
                    // a tap that a button on the card already took (copy, share on the back) doesn't flip it too
                    val takenByChild = released && awaitPointerEvent(PointerEventPass.Final).changes.any { it.id == down.id && it.isConsumed }
                    if (!moved && !takenByChild) onClick?.invoke()
                }
            },
    ) {
        // the shine on the finish slides as the card turns and leans, cheap since it's only read while drawing
        val sheen = { (0.5f + (tiltY.value + device.rotationY) / 140f + 0.35f * sin(Math.toRadians(flip.toDouble()).toFloat())).coerceIn(0f, 1f) }
        if (flip <= 90f || back == null) {
            ProfileIdCard(
                username = name,
                photo = photo,
                cardNumber = number,
                joinedText = caption,
                showIdCardOf = true,
                pressed = { pressed },
                owner = owner,
                sheen = sheen,
                marqueeRunning = { !held.value && awake },
                anchors = anchors,
                photoAlpha = photoAlpha,
                nameAlpha = nameAlpha,
                look = look,
            )
        } else {
            // drawn turned round once more, so it reads the right way once the card has flipped
            Box(Modifier.graphicsLayer { rotationY = 180f }) { back(sheen) }
        }
    }
}

@Composable
private fun ClaimUsername(localName: String, photo: Any?) {
    val scope = rememberCoroutineScope()
    val suggested = remember(localName) { localName.filter { it.isLetterOrDigit() || it == '_' || it == '.' }.take(24) }
    var handle by remember(suggested) { mutableStateOf(suggested) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun claim() {
        if (busy || handle.length < 3) return
        busy = true
        scope.launch {
            error = Social.createProfile(handle, localName.ifBlank { handle })
            busy = false
        }
    }

    LeaningIdCard(localName.ifBlank { handle }, photo, "RP-?????", if (handle.isNotBlank()) "@$handle" else "pick your @")
    SectionLabel("Claim your @")
    Column(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
        PillField(
            value = handle,
            onValueChange = { handle = it.filter { c -> c.isLetterOrDigit() || c == '_' || c == '.' }.take(24); error = null },
            placeholder = "username",
            action = "Claim",
            busy = busy,
            prefix = "@",
            onAction = ::claim,
        )
        Text(
            error ?: "Friends find you by this. Your card name and picture come from your profile.",
            style = Small.copy(color = if (error != null) StatusDnd else Faint),
            modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 10.dp),
        )
    }
}

@Composable
private fun MyCard(me: SocialProfile, localName: String, photo: Any?, friendCount: Int) {
    val context = LocalContext.current
    val (statusName, setStatus) = rememberPreference(SocialStatusKey, SocialStatus.ONLINE.name)
    val (share, setShare) = rememberPreference(SocialShareListeningKey, true)
    val status = SocialStatus.of(statusName)
    val haptics = LocalHapticFeedback.current
    // tap the card and it turns over to your qr code; the front just shows your @ big enough to type in
    var flipped by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }

    // opening out of the profile page's card: this card is where its photo and name land
    val morph = LocalFriendsMorph.current
    val anchors = remember(morph) { morph?.let { com.mochyy.mochymusic.ui.screens.setup.onboarding.IdCardAnchors() } }
    if (morph != null && anchors != null) LaunchedEffect(morph) {
        val state = morph.state
        val busy = setOf(
            com.mochyy.mochymusic.ui.screens.profile.ProfilePhase.Preparing,
            com.mochyy.mochymusic.ui.screens.profile.ProfilePhase.Opening,
            com.mochyy.mochymusic.ui.screens.profile.ProfilePhase.Closing,
        )
        // hands the morph this card's parts every frame while it flies, the copies read them live
        snapshotFlow { state.phase }.collect { phase ->
            do {
                state.target.photo = anchors.photo
                state.target.name = anchors.name
                state.target.nameLayout = anchors.nameLayout
                if (morph.landingName !== anchors.nameLayout) morph.landingName = anchors.nameLayout
                androidx.compose.runtime.withFrameNanos { }
            } while (phase in busy && state.phase == phase)
        }
    }
    val landed = { if (morph == null || morph.state.isOpen) 1f else 0f }

    Box {
        LeaningIdCard(
            name = localName.ifBlank { me.displayName.ifBlank { me.username } },
            photo = photo,
            number = me.friendCode,
            caption = "@${me.username}",
            anchors = anchors,
            photoAlpha = landed,
            nameAlpha = landed,
            onClick = {
                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                flipped = !flipped
            },
            owner = me.badge == "owner",
            flipped = flipped,
            back = { sheen -> IdCardBack(me, sheen) },
        )
    }
    Text(
        if (flipped) "Tap to flip back" else "Tap your card for your QR code",
        style = Small.copy(color = Faint, fontSize = 12.sp),
        modifier = Modifier.fillMaxWidth().padding(top = 10.dp),
        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
    )
    // your picture, banner, card finish and name, all in one editor
    val popup = com.mochyy.mochymusic.ui.component.LocalZoomOutOverlayState.current
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, top = 18.dp)) {
        BigPill("Edit profile", R.drawable.edit, Modifier.weight(1f)) { popup.showEditProfileSheet(localName.ifBlank { me.displayName.ifBlank { me.username } }, photo) }
        GlassButton(R.drawable.share, "Invite a friend") { inviteFriend(context, me) }
    }
    val board by Social.board.collectAsState()
    val mine = board.firstOrNull { it.isMe }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, top = 12.dp)) {
        YouNumber("$friendCount", if (friendCount == 1) "Friend" else "Friends", Modifier.weight(1f))
        YouNumber(mine?.let { placeOf(it.rank) } ?: "–", "This week", Modifier.weight(1f))
        YouNumber(mine?.let { listenedShort(it.minutes) } ?: "–", "Listened", Modifier.weight(1f))
    }

    SectionLabel("Your status")
    StatusRow(status) { option ->
        setStatus(option.name)
        Social.republish(context)
    }
    SectionLabel("What friends see")
    // what friends can see of you, both switches in one card
    val (pings, setPings) = rememberPreference(com.mochyy.mochymusic.social.SocialPingsKey, true)
    Column(
        Modifier
            .padding(horizontal = FriendsEdge)
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(Surface),
    ) {
        PrivacyRow(
            icon = R.drawable.music_note,
            colors = FriendsFx.Room,
            title = "Show what I'm listening to",
            body = if (status == SocialStatus.INVISIBLE) "Hidden while you appear offline" else "Friends see your song live",
            checked = share,
        ) { setShare(it); Social.republish(context) }
        Box(Modifier.padding(start = 66.dp).fillMaxWidth().height(0.75.dp).background(Color.White.copy(alpha = 0.06f)))
        PrivacyRow(
            icon = R.drawable.group,
            colors = FriendsFx.Add,
            title = "Listening pings",
            body = if (status == SocialStatus.DND) "Quiet while you're on do not disturb" else "A heads up when a friend starts listening",
            checked = pings,
        ) { setPings(it) }
    }
}

@Composable
private fun PrivacyRow(icon: Int, colors: List<Color>, title: String, body: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onChange(!checked) }
            .padding(horizontal = 14.dp, vertical = 12.dp),
    ) {
        Box(Modifier.size(38.dp).clip(RoundedCornerShape(12.dp)).background(Brush.linearGradient(colors)), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = Body)
            Text(body, style = Small)
        }
        AppSwitch(checked = checked, onCheckedChange = onChange)
    }
}

private fun listenedShort(minutes: Int): String = if (minutes < 60) "${minutes}m" else "${minutes / 60}h"

@Composable
private fun YouNumber(value: String, label: String, modifier: Modifier) {
    Column(modifier.clip(RoundedCornerShape(24.dp)).background(Surface).padding(horizontal = 16.dp, vertical = 14.dp)) {
        Text(value, style = com.mochyy.mochymusic.ui.component.HomeTitleStyle.copy(fontSize = 24.sp, lineHeight = 28.sp), color = Color.White, maxLines = 1)
        Text(label, style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** the four statuses side by side, the one you're on lit in its colour, with what it means under them */
@Composable
private fun StatusRow(current: SocialStatus, onPick: (SocialStatus) -> Unit) {
    val haptics = LocalHapticFeedback.current
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(horizontal = FriendsEdge)) {
        SocialStatus.entries.forEach { option ->
            val on = option == current
            val color = statusColor(option.wire)
            val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
            val fill by androidx.compose.animation.animateColorAsState(if (on) color.copy(alpha = 0.26f) else Surface, label = "statusFill")
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .weight(1f)
                    .pressBounce(interaction, pressedScale = 0.93f)
                    .clip(RoundedCornerShape(22.dp))
                    .background(fill)
                    .border(1.5.dp, if (on) color else Color.Transparent, RoundedCornerShape(22.dp))
                    .semantics { selected = on }
                    .clickable(interactionSource = interaction, indication = null, role = androidx.compose.ui.semantics.Role.RadioButton) {
                        haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        if (!on) onPick(option)
                    }
                    .padding(vertical = 14.dp),
            ) {
                Box(Modifier.size(14.dp).clip(CircleShape).background(color))
                Spacer(Modifier.height(8.dp))
                Text(
                    when (option) { SocialStatus.ONLINE -> "Online"; SocialStatus.IDLE -> "Idle"; SocialStatus.DND -> "Busy"; SocialStatus.INVISIBLE -> "Hidden" },
                    style = Body.copy(fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = if (on) 1f else 0.7f)), maxLines = 1,
                )
            }
        }
    }
    Text(current.hint(), style = Small, modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, top = 10.dp))
}

// ---- listen together ----------------------------------------------------------------------------------------------

@Composable
private fun ListenTogetherSection() {
    val session by ListenTogether.session.collectAsState()
    val s = session ?: return
    if (s.hosting) HostingRoom(s) else GuestRoom(s)
}

@Composable
private fun RoomNowPlaying(title: String?, artist: String?, artwork: String?, line: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        AsyncImage(
            model = artwork, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.size(56.dp).clip(RoundedCornerShape(12.dp)).background(SurfaceHi),
        )
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(line.uppercase(), style = Mono.copy(fontSize = 10.sp))
            Text(title ?: "Nothing playing yet", style = Body.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!artist.isNullOrBlank()) Text(artist, style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun HostingRoom(s: JamSession) {
    val context = LocalContext.current
    Panel {
        Text("ROOM", style = Mono.copy(fontSize = 10.sp))
        Text(s.code, style = Title.copy(fontSize = 34.sp, letterSpacing = 6.sp, fontFamily = FontFamily.Monospace))
        Spacer(Modifier.height(2.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(if (s.listeners > 0) StatusOnline else StatusOffline))
            Spacer(Modifier.width(8.dp))
            Text(
                when (s.listeners) { 0 -> "Waiting for friends to join"; 1 -> "1 friend listening"; else -> "${s.listeners} friends listening" },
                style = Small,
            )
        }
        Spacer(Modifier.height(16.dp))
        val np = s.nowPlaying
        RoomNowPlaying(np?.title, np?.artist, np?.artwork, "Everyone hears")
        Spacer(Modifier.height(16.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Pill("Share code", primary = true, icon = R.drawable.share, modifier = Modifier.weight(1f)) {
                val text = "Listen with me on Re:Play 🎧 room code ${s.code}\nreplay://jam/${s.code}"
                context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Share room"))
            }
            Pill("End") { ListenTogether.leave() }
        }
    }
}

@Composable
private fun GuestRoom(s: JamSession) {
    Panel {
        val np = s.nowPlaying
        RoomNowPlaying(
            np?.title, np?.artist, np?.artwork,
            if (s.hostName.isNotBlank()) "Listening with ${s.hostName}" else "Room ${s.code}",
        )
        if (np == null) Text("Waiting for the host's music…", style = Small, modifier = Modifier.padding(top = 8.dp))
        Spacer(Modifier.height(16.dp))
        Pill("Leave room", modifier = Modifier.fillMaxWidth()) { ListenTogether.leave() }
    }
}

// ---- adding friends and requests ----------------------------------------------------------------------------------

/** adding someone by code, @ or link, in a sheet that rises from the bottom instead of a field always on the page */
@Composable
private fun AddFriendSheet(onDismiss: () -> Unit) {
    val (myName) = rememberPreference(UsernameKey, "")
    val (myPhotoPref) = rememberPreference(ProfilePicUriKey, "")
    val myPhoto: Any? = myPhotoPref.takeIf { it.isNotBlank() }?.let { if (it.contains("://")) it else "file://$it" }
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    var input by remember { mutableStateOf("") }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun send() {
        if (input.isBlank() || busy) return
        busy = true
        scope.launch {
            val error = Social.addFriend(input)
            result = if (error == null) true to "Request sent 🤝" else false to error
            haptics.performHapticFeedback(if (error == null) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
            if (error == null) input = ""
            busy = false
        }
    }
    RisingSheet(onDismiss) {
        Text("ADD A FRIEND", style = Mono, modifier = Modifier.padding(start = 14.dp, bottom = 10.dp))
        PillField(
            value = input,
            onValueChange = { input = it.take(80); result = null },
            placeholder = "Code, @username or invite link",
            action = "Add",
            busy = busy,
            onAction = ::send,
        )
        AnimatedVisibility(result != null) {
            val (ok, text) = result ?: (true to "")
            Text(text, style = Small.copy(color = if (ok) StatusOnline else StatusDnd), modifier = Modifier.padding(start = 20.dp, top = 10.dp))
        }
        // side by side: your phone becomes an nfc "sticker" holding your add link, and theirs reads it with a tap
        val context = LocalContext.current
        val socialState by Social.state.collectAsState()
        val me = (socialState as? SocialState.Ready)?.me
        val canTap = remember(context) { com.mochyy.mochymusic.ui.player.share.tap.TapShareUi.available(context) }
        if (me != null && canTap) {
            Pill("Tap phones to add me", modifier = Modifier.fillMaxWidth().padding(top = 14.dp)) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onDismiss()
                val pic: Any? = myPhoto ?: Social.avatars.value[me.id]
                val name = myName.ifBlank { me.displayName.ifBlank { me.username } }
                com.mochyy.mochymusic.ui.player.share.tap.TapShareUi.openFriend(me.username, name, addLink(me), pic) {
                    LeaningIdCard(name, pic, me.friendCode, "@${me.username}", owner = me.badge == "owner")
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp, end = 14.dp, top = 16.dp, bottom = 8.dp)) {
            Icon(painterResource(R.drawable.qr_code), contentDescription = null, tint = Faint, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(10.dp))
            Text(
                if (me != null && canTap) "Together? Tap phones, or have them tap their card and scan the QR with your camera."
                else "Together? Have them tap their card and scan the QR with your camera.",
                style = Small.copy(color = Faint),
            )
        }
    }
}

/** a dark card that springs up from the bottom over a dimmed page; tapping outside closes it */
@Composable
internal fun RisingSheet(onDismiss: () -> Unit, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
    val rise = remember { Animatable(0f) }
    LaunchedEffect(Unit) { rise.animateTo(1f, spring(dampingRatio = 0.78f, stiffness = 420f)) }
    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null, onClick = onDismiss)
                .then(Modifier.imePadding()),
            contentAlignment = Alignment.BottomCenter,
        ) {
            Column(
                Modifier
                    .padding(horizontal = 12.dp)
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(bottom = 12.dp)
                    .widthIn(max = 460.dp)
                    .fillMaxWidth()
                    .graphicsLayer {
                        alpha = rise.value.coerceIn(0f, 1f)
                        translationY = (1f - rise.value) * 120.dp.toPx()
                    }
                    .clip(RoundedCornerShape(30.dp))
                    .background(Surface)
                    .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null) {}
                    // a friend's sheet with their card on top can be taller than a small phone
                    .verticalScroll(rememberScrollState())
                    .padding(10.dp),
            ) {
                Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 4.dp, bottom = 10.dp).size(36.dp, 4.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)))
                content()
            }
        }
    }
}

internal fun playAlong(playerConnection: com.mochyy.mochymusic.playback.PlayerConnection?, friend: Friend) {
    val p = friend.presence ?: return
    val id = p.songId ?: return
    playerConnection ?: return
    val name = friend.profile.displayName.ifBlank { friend.profile.username }
    playerConnection.playQueue(
        YouTubeQueue(
            WatchEndpoint(videoId = id),
            MediaMetadata(id, p.songTitle.orEmpty(), listOf(MediaMetadata.Artist(null, p.songArtist.orEmpty())), -1, p.songArtwork),
        ),
    )
    TopToaster.show("Playing what $name's playing", thumbnail = p.songArtwork)
}

/** three little bars bouncing like a level meter, only while they can be seen and never in smooth mode */
@Composable
internal fun EqualizerBars(modifier: Modifier = Modifier, color: Color = StatusOnline) {
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    val onScreen = com.mochyy.mochymusic.ui.screens.audiolab.rememberOnScreen()
    val held = com.mochyy.mochymusic.ui.screens.audiolab.rememberPicturesHeld(onScreen)
    val currentSmooth by androidx.compose.runtime.rememberUpdatedState(smooth)
    val clock = com.mochyy.mochymusic.ui.screens.audiolab.rememberLabTime(held) { !currentSmooth }
    androidx.compose.foundation.Canvas(
        modifier
            .trackOnScreen(onScreen)
            .damageBoundary(),
    ) {
        val t = clock.value
        val w = size.width / 5f
        for (i in 0 until 3) {
            val level = if (currentSmooth) 0.6f else 0.35f + 0.65f * (0.5f + 0.5f * sin(t * (7f + i * 2.3f) + i * 1.7f))
            val h = size.height * level
            drawRoundRect(color, topLeft = Offset(i * 2f * w, size.height - h), size = androidx.compose.ui.geometry.Size(w, h), cornerRadius = androidx.compose.ui.geometry.CornerRadius(w / 2f))
        }
    }
}

// ---- a friend's page ---------------------------------------------------------------------------------------------

/**
 * tapping a friend: their card glowing in the colours of what they play, what's on now, how alike you are, what they
 * have on repeat, songs they sent you, reactions and a song to send back, and remove at the bottom
 */
@Composable
private fun FriendSheet(friendId: String, onBlend: () -> Unit, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val database = com.mochyy.mochymusic.LocalDatabase.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val playerConnection = LocalPlayerConnection.current
    val friends by Social.friends.collectAsState()
    val board by Social.board.collectAsState()
    // follows the live list, so their song changes here while the sheet is open
    val friend = friends.firstOrNull { it.profile.id == friendId }
    if (friend == null) {
        LaunchedEffect(Unit) { onDismiss() }
        return
    }
    val status = friend.shownStatus
    val p = friend.presence?.takeIf { status != "offline" }
    val name = friend.profile.displayName.ifBlank { friend.profile.username }
    val first = name.substringBefore(' ')
    val week = board.firstOrNull { it.userId == friendId }
    var confirmRemove by remember { mutableStateOf(false) }
    val pictures by Social.avatars.collectAsState()
    val cards by Social.cards.collectAsState()
    val showcases by Social.showcases.collectAsState()
    val muted by remember(context) { Pings.mutedFriends(context) }.collectAsState(initial = emptySet())
    val inbox by remember(context) { Pings.inbox(context) }.collectAsState(initial = emptyList())
    val fromThem = inbox.filter { it.from == friendId }
    val myNow = playerConnection?.mediaMetadata?.collectAsState()?.value

    // their most played and yours, for the match, the artists you share and their on repeat
    var theirs by remember { mutableStateOf<List<com.mochyy.mochymusic.social.TasteSong>?>(null) }
    var mine by remember { mutableStateOf<List<com.mochyy.mochymusic.social.TasteSong>>(emptyList()) }
    LaunchedEffect(friendId) {
        mine = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { Social.localTaste(database) }.getOrDefault(emptyList())
        }
        theirs = Social.tasteOf(friendId).getOrNull().orEmpty()
    }
    val match = theirs?.takeIf { it.isNotEmpty() && mine.isNotEmpty() }?.let { com.mochyy.mochymusic.social.tasteMatch(mine, it) }
    val shared = remember(mine, theirs) {
        val t = theirs
        if (t.isNullOrEmpty() || mine.isEmpty()) emptyList() else com.mochyy.mochymusic.social.sharedArtists(
            listOf(com.mochyy.mochymusic.social.BlendMember("me", "You", mine), com.mochyy.mochymusic.social.BlendMember(friendId, first, t)),
        )
    }

    RisingSheet(onDismiss) {
        val listening = p?.songTitle != null
        val heroColors = if (listening) FriendsFx.Live.take(3) else when (status) {
            "online" -> FriendsFx.Blend
            "idle" -> FriendsFx.Guess
            else -> FriendsFx.Room
        }
        // their card floats in over a glow, in the finish they picked; plain graphite until their app has sent one
        val showcase = showcases[friend.profile.id]
        var cardFlipped by remember(friendId) { mutableStateOf(false) }
        ProfileHero(heroColors, p?.songArtwork?.takeIf { listening }, key = friendId) {
            LeaningIdCard(
                name = name,
                photo = pictures[friend.profile.id],
                number = friend.profile.friendCode,
                caption = "@${friend.profile.username}",
                owner = friend.profile.badge == "owner",
                flipped = cardFlipped,
                onClick = { cardFlipped = !cardFlipped },
                inset = 0.dp,
                back = { com.mochyy.mochymusic.ui.screens.profile.ShowcaseCardBack(showcase, first) },
                look = com.mochyy.mochymusic.ui.screens.profile.cardLookOf(cards[friend.profile.id])
                    ?: com.mochyy.mochymusic.ui.screens.profile.CardLook(
                        com.mochyy.mochymusic.ui.screens.profile.CardFinish.GRAPHITE,
                        com.mochyy.mochymusic.ui.screens.profile.CustomFinish.Default,
                    ),
            )
        }
        com.mochyy.mochymusic.ui.screens.profile.AnthemPlayer(showcase, key = friendId)
        Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.fillMaxWidth()) {
            Column(Modifier.weight(1f)) {
                ProfileName(
                    name = name,
                    handle = friend.profile.username,
                    statusText = when {
                        listening -> "Listening"
                        status == "online" -> "Online"
                        status == "idle" -> "Idle"
                        status == "dnd" -> "Do not disturb"
                        else -> friend.lastSeen() ?: "Offline"
                    },
                    statusColor = if (status == "offline") Faint else statusColor(status),
                    colors = heroColors,
                    nameStyle = com.mochyy.mochymusic.social.NameStyle.of(showcase?.nameStyle),
                )
                showcase?.pinned?.firstOrNull()?.let { com.mochyy.mochymusic.social.Achievements.byId(it) }?.let {
                    com.mochyy.mochymusic.ui.screens.profile.TitleChip(it, Modifier.padding(start = 8.dp, top = 6.dp))
                }
                showcase?.bio?.let { Text(it, style = Small.copy(color = Color.White.copy(alpha = 0.75f)), modifier = Modifier.padding(start = 8.dp, top = 6.dp)) }
                if (friend.profile.badge == "owner") com.mochyy.mochymusic.ui.screens.profile.OwnerTag(Modifier.padding(top = 6.dp))
            }
            // pings from just this friend on or off
            val isMuted = friendId in muted
            Box(
                Modifier
                    .padding(end = 4.dp, bottom = 2.dp)
                    .size(42.dp)
                    .clip(CircleShape)
                    .background(if (isMuted) SurfaceHi else Color.White.copy(alpha = 0.14f))
                    .clickable {
                        haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        scope.launch { com.mochyy.mochymusic.social.Pings.setMuted(context, friendId, !isMuted) }
                        TopToaster.show(
                            if (isMuted) "You'll get a ping when $first starts listening" else "Muted pings from $first",
                            iconRes = R.drawable.notification,
                        )
                    },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    painterResource(R.drawable.notification),
                    contentDescription = if (isMuted) "Pings muted" else "Pings on",
                    tint = if (isMuted) Faint else Color.White,
                    modifier = Modifier.size(19.dp),
                )
            }
        }

        if (listening) {
            Spacer(Modifier.height(14.dp))
            val jam = p?.jamCode
            ProfileLiveCard(
                title = p?.songTitle.orEmpty(),
                artist = p?.songArtist,
                artwork = p?.songArtwork,
                canJoin = jam != null,
                onPlayAlong = {
                    playAlong(playerConnection, friend)
                    onDismiss()
                },
                onJoin = {
                    if (jam != null) scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } }
                    onDismiss()
                },
            )
        }

        Spacer(Modifier.height(12.dp))
        ProfileMatch(match = match, week = week, sinceText = friendsSince(friend.since), sharedCount = shared.size, key = friendId)

        Spacer(Modifier.height(12.dp))
        BlendTile(name, onBlend)

        if (showcase != null) {
            com.mochyy.mochymusic.ui.screens.profile.ShowcaseSections(
                showcase = showcase,
                owner = first,
                onPlay = { songs, index ->
                    playTaste(playerConnection, "$first's favorites", songs.map { com.mochyy.mochymusic.social.TasteSong(it.id, it.title, it.artist, it.art) }, index)
                    onDismiss()
                },
            )
        }

        if (shared.isNotEmpty()) {
            Text("YOU BOTH LOVE", style = Mono, modifier = Modifier.padding(start = 14.dp, top = 18.dp, bottom = 8.dp))
            ArtistChips(shared)
        }

        val repeat = theirs.orEmpty()
        if (repeat.isNotEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = 14.dp, end = 6.dp, top = 18.dp, bottom = 8.dp)) {
                Text("${first.uppercase()} HAS ON REPEAT", style = Mono, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(
                    "Play all",
                    style = Small.copy(color = Color.White, fontWeight = FontWeight.SemiBold),
                    modifier = Modifier
                        .clip(CircleShape)
                        .clickable {
                            playTaste(playerConnection, "$first's on repeat", repeat)
                            TopToaster.show("Playing $first's on repeat", iconRes = R.drawable.play)
                            onDismiss()
                        }
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                )
            }
            OnRepeat(repeat) { index ->
                playTaste(playerConnection, "$first's on repeat", repeat, index)
                onDismiss()
            }
        }

        if (fromThem.isNotEmpty()) {
            Text("$first SENT YOU".uppercase(), style = Mono, modifier = Modifier.padding(start = 14.dp, top = 18.dp, bottom = 8.dp))
            SentToYou(fromThem) { song ->
                playSent(playerConnection, song)
                onDismiss()
            }
        }

        Text("SEND $first SOMETHING".uppercase(), style = Mono, modifier = Modifier.padding(start = 14.dp, top = 18.dp, bottom = 8.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        val canReact = status != "offline"
        Row(
            horizontalArrangement = Arrangement.SpaceBetween,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 6.dp).graphicsLayer { alpha = if (canReact) 1f else 0.4f },
        ) {
            Reactions.Emoji.forEach { emoji ->
                ReactionButton(emoji, enabled = canReact) {
                    val sent = Reactions.send(friend, emoji)
                    haptics.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                    sent
                }
            }
        }
        if (myNow != null && com.mochyy.mochymusic.social.Pings.canSend(myNow.id)) {
            Spacer(Modifier.height(10.dp))
            Box(Modifier.graphicsLayer { alpha = if (canReact) 1f else 0.4f }) {
                SendSongRow(myNow) {
                    if (!canReact) return@SendSongRow
                    val song = com.mochyy.mochymusic.social.TasteSong(
                        myNow.id,
                        myNow.title,
                        myNow.artists.joinToString(", ") { it.name },
                        myNow.thumbnailUrl,
                    )
                    val sent = com.mochyy.mochymusic.social.Pings.send(friend, song)
                    haptics.performHapticFeedback(if (sent) HapticFeedbackType.Confirm else HapticFeedbackType.Reject)
                    if (sent) TopToaster.show("Sent ${myNow.title} to $first", thumbnail = myNow.thumbnailUrl, iconRes = R.drawable.send_chat)
                }
            }
        }
        if (!canReact) {
            Text("Reactions and songs reach $first while their app is open", style = Small.copy(color = Faint, fontSize = 12.sp), modifier = Modifier.padding(start = 14.dp, top = 6.dp))
        }

        // removing takes two taps, so a slip of the thumb doesn't lose a friend
        Text(
            if (confirmRemove) "Tap again to remove $name" else "Remove friend",
            style = Body.copy(color = StatusDnd, fontWeight = FontWeight.SemiBold, fontSize = 14.sp),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier
                .padding(top = 14.dp)
                .fillMaxWidth()
                .clip(CircleShape)
                .clickable {
                    if (!confirmRemove) {
                        haptics.performHapticFeedback(HapticFeedbackType.Reject)
                        confirmRemove = true
                    } else {
                        scope.launch { Social.remove(friendId) }
                        TopToaster.show("Removed $name", iconRes = R.drawable.group)
                        onDismiss()
                    }
                }
                .padding(vertical = 12.dp),
        )
    }
}

/** a big emoji that squishes when pressed and throws a few copies of itself up when it's sent */
@Composable
internal fun ReactionButton(emoji: String, enabled: Boolean, size: Dp = 50.dp, onSend: () -> Boolean) {
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    val scope = rememberCoroutineScope()
    // each send adds a little burst that floats up and fades, then removes itself
    val bursts = remember { androidx.compose.runtime.mutableStateListOf<Long>() }
    Box(contentAlignment = Alignment.Center) {
        bursts.forEach { id ->
            key(id) { EmojiBurst(emoji) { bursts.remove(id) } }
        }
        Box(
            Modifier
                .pressBounce(interaction, pressedScale = 0.82f)
                .size(size)
                .clip(CircleShape)
                .background(SurfaceHi)
                .clickable(interactionSource = interaction, indication = null, enabled = enabled) {
                    if (onSend()) bursts.add(System.nanoTime())
                },
            contentAlignment = Alignment.Center,
        ) { Text(emoji, fontSize = (size.value * 0.48f).sp) }
    }
}

@Composable
private fun EmojiBurst(emoji: String, onDone: () -> Unit) {
    val rise = remember { Animatable(0f) }
    // a fixed spread, three copies leaving at different angles
    LaunchedEffect(Unit) {
        rise.animateTo(1f, tween(900, easing = androidx.compose.animation.core.LinearOutSlowInEasing))
        onDone()
    }
    listOf(-1f, 0f, 1f).forEachIndexed { i, side ->
        Text(
            emoji,
            fontSize = 20.sp,
            modifier = Modifier.graphicsLayer {
                val t = rise.value
                translationY = -t * (70f + i * 14f) * density
                translationX = side * t * 22f * density
                rotationZ = side * t * 25f
                alpha = (1f - t).coerceIn(0f, 1f)
                val pop = 0.6f + 0.8f * t
                scaleX = pop
                scaleY = pop
            },
        )
    }
}

/** a reaction a friend sends you while you're on this page floats up over it */
@Composable
private fun androidx.compose.foundation.layout.BoxScope.ReactionsRain() {
    val falling = remember { androidx.compose.runtime.mutableStateListOf<Pair<Long, String>>() }
    LaunchedEffect(Unit) { Reactions.incoming.collect { if (falling.size < 6) falling.add(System.nanoTime() to it.emoji) } }
    falling.forEach { drop ->
        key(drop.first) {
            Box(Modifier.align(Alignment.Center).graphicsLayer { scaleX = 2.6f; scaleY = 2.6f }) { EmojiBurst(drop.second) { falling.remove(drop) } }
        }
    }
}
