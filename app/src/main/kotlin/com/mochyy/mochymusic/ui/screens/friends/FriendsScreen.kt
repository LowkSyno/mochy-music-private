// the friends tab, in the profile page's look: your id card up top (it leans with your finger and the phone),
// then listen together, adding friends, requests and what everyone is playing right now

package com.mochyy.mochymusic.ui.screens.friends

import android.content.ClipData
import android.content.Intent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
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
import com.mochyy.mochymusic.social.SocialProfile
import com.mochyy.mochymusic.social.SocialShareListeningKey
import com.mochyy.mochymusic.social.SocialState
import com.mochyy.mochymusic.social.SocialStatus
import com.mochyy.mochymusic.social.SocialStatusKey
import com.mochyy.mochymusic.ui.component.AppSwitch
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.rememberDeviceTilt
import com.mochyy.mochymusic.ui.screens.setup.onboarding.IdCardAspect
import com.mochyy.mochymusic.ui.screens.setup.onboarding.ProfileIdCard
import com.mochyy.mochymusic.utils.rememberPreference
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

private fun SocialStatus.label(): String = when (this) {
    SocialStatus.ONLINE -> "Online"
    SocialStatus.IDLE -> "Idle"
    SocialStatus.DND -> "Do not disturb"
    SocialStatus.INVISIBLE -> "Appear offline"
}

private fun SocialStatus.hint(): String = when (this) {
    SocialStatus.ONLINE -> "Friends see you and your music"
    SocialStatus.IDLE -> "Shown as away"
    SocialStatus.DND -> "Shown as busy"
    SocialStatus.INVISIBLE -> "You look offline, your music is hidden"
}

// the same greys the id card uses, so everything under it reads as one set
private val Surface = Color(0xFF1C1C1E)
private val SurfaceHi = Color(0xFF2F2F2F)
private val Muted = Color(0xFFB5B5B5)
private val Faint = Color(0xFF7A7A7A)
private val Title = TextStyle(fontWeight = FontWeight.Bold, fontSize = 23.sp, letterSpacing = (-0.6).sp, color = Color.White)
private val Mono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = Muted, letterSpacing = 0.6.sp)
private val Body = TextStyle(fontSize = 15.sp, color = Color.White)
private val Small = TextStyle(fontSize = 13.sp, color = Muted)

@Composable
fun FriendsScreen(navController: NavController) {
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

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues(),
    ) {
        // once signed in, the top is a hero like home's; before that, a plain title
        if (state !is SocialState.Ready) item {
            Text(
                "Friends",
                style = Title,
                modifier = Modifier
                    .windowInsetsPadding(WindowInsets.statusBars)
                    .padding(start = HomeContentInset, end = HomeContentInset, top = 56.dp, bottom = 18.dp),
            )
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
            is SocialState.Ready -> {
                item(key = "hero") { FriendsHero(s.me) }
                item { Spacer(Modifier.height(8.dp)) }
                item { MyCard(s.me, localName, photo) }
                item { ListenTogetherSection() }
                item { AddFriendSection() }
                item { RequestsSection() }
                item { WeekBoard() }
                item { FriendsSection() }
            }
        }
    }
}

// ---- pieces in the profile page's style --------------------------------------------------------------------------

@Composable
private fun SectionLabel(text: String, trailing: String? = null) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.padding(start = HomeContentInset, end = HomeContentInset, top = 26.dp, bottom = 10.dp),
    ) {
        Text(text.uppercase(), style = Mono, modifier = Modifier.weight(1f))
        if (trailing != null) Text(trailing, style = Mono.copy(color = Faint))
    }
}

@Composable
private fun Panel(content: @Composable () -> Unit) {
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
private fun Pill(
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
private fun PillField(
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
private fun LeaningIdCard(
    name: String,
    photo: Any?,
    number: String,
    caption: String,
    onClick: (() -> Unit)? = null,
    owner: Boolean = false,
) {
    val tiltX = remember { Animatable(0f) }
    val tiltY = remember { Animatable(0f) }
    var target by remember { mutableStateOf(Offset.Zero) }
    var pressed by remember { mutableStateOf(false) }
    val device = rememberDeviceTilt()
    var sway by remember { mutableFloatStateOf(0f) }
    // the idle sway draws a frame every vsync, which also re-blurs the glass bars over it, so smooth mode keeps the card still
    val (smooth) = com.mochyy.mochymusic.utils.rememberPreference(com.mochyy.mochymusic.constants.SmoothModeKey, defaultValue = false)
    LaunchedEffect(smooth) {
        if (smooth) return@LaunchedEffect
        val start = withInfiniteAnimationFrameNanos { it } - (sway * 1_000_000_000f).toLong()
        while (true) withInfiniteAnimationFrameNanos { sway = (it - start) / 1_000_000_000f }
    }
    LaunchedEffect(Unit) {
        snapshotFlow { target }.collect { t ->
            val spec = if (t == Offset.Zero) spring<Float>(dampingRatio = 0.42f, stiffness = Spring.StiffnessLow) else spring(stiffness = Spring.StiffnessMediumLow)
            launch { tiltX.animateTo(t.y, spec) }
            launch { tiltY.animateTo(t.x, spec) }
        }
    }
    val pressScale = remember { Animatable(1f) }
    LaunchedEffect(pressed) { pressScale.animateTo(if (pressed) 0.965f else 1f, spring(dampingRatio = 0.72f, stiffness = 500f)) }

    Box(
        Modifier
            .padding(horizontal = HomeContentInset)
            .widthIn(max = 380.dp)
            .fillMaxWidth()
            .aspectRatio(IdCardAspect)
            .graphicsLayer {
                rotationX = tiltX.value + device.rotationX + cos(sway * 0.7f) * 2f
                rotationY = tiltY.value + device.rotationY + sin(sway * 0.9f) * 3f
                scaleX = pressScale.value
                scaleY = pressScale.value
                cameraDistance = 14f * density
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    pressed = true
                    var acc = Offset.Zero
                    var moved = false
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) break
                        acc += change.positionChange()
                        if (acc.getDistance() > 12f) moved = true
                        target = Offset((acc.x * 0.09f).coerceIn(-26f, 26f), (-acc.y * 0.07f).coerceIn(-18f, 18f))
                    }
                    pressed = false
                    target = Offset.Zero
                    if (!moved) onClick?.invoke()
                }
            },
    ) {
        ProfileIdCard(
            username = name,
            photo = photo,
            cardNumber = number,
            joinedText = caption,
            showIdCardOf = true,
            pressed = { pressed },
            owner = owner,
        )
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
private fun MyCard(me: SocialProfile, localName: String, photo: Any?) {
    val context = LocalContext.current
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    val (statusName, setStatus) = rememberPreference(SocialStatusKey, SocialStatus.ONLINE.name)
    val (share, setShare) = rememberPreference(SocialShareListeningKey, true)
    val status = SocialStatus.of(statusName)
    var menu by remember { mutableStateOf(false) }

    Box {
        LeaningIdCard(
            name = localName.ifBlank { me.displayName.ifBlank { me.username } },
            photo = photo,
            number = me.friendCode,
            caption = "@${me.username} · ${status.label().lowercase()}",
            onClick = { menu = true },
            owner = me.badge == "owner",
        )
    }
    // tap the card (or the status pill) to change your status, like the dot on discord
    if (menu) StatusPicker(status, onDismiss = { menu = false }) { option ->
        menu = false
        setStatus(option.name)
        Social.republish(context)
    }

    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.padding(start = HomeContentInset - 12.dp, end = HomeContentInset - 12.dp, top = 18.dp),
    ) {
        StatusPill(status) { menu = true }
        Pill("Copy code", icon = R.drawable.content_copy, modifier = Modifier.weight(1f)) {
            scope.launch { clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Re:Play code", me.friendCode))) }
            TopToaster.show("Code copied", iconRes = R.drawable.content_copy)
        }
        Pill("Invite", icon = R.drawable.share, primary = true) {
            context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Social.inviteText(me)), "Invite a friend"))
        }
    }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(start = HomeContentInset - 12.dp, end = HomeContentInset - 12.dp, top = 10.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Surface)
            .clickable { setShare(!share); Social.republish(context) }
            .padding(horizontal = 18.dp, vertical = 14.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text("Show what I'm listening to", style = Body)
            Text(if (status == SocialStatus.INVISIBLE) "Hidden while you appear offline" else "Friends see your song live", style = Small)
        }
        AppSwitch(checked = share, onCheckedChange = { setShare(it); Social.republish(context) })
    }
}

@Composable
private fun RowScope.StatusPill(status: SocialStatus, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .height(44.dp)
            .clip(CircleShape)
            .background(SurfaceHi)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp),
    ) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(statusColor(status.wire)))
        Spacer(Modifier.width(8.dp))
        Text(status.label(), style = Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1)
    }
}

// ---- listen together ----------------------------------------------------------------------------------------------

@Composable
private fun ListenTogetherSection() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val session by ListenTogether.session.collectAsState()
    var code by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun join() {
        if (busy || code.isBlank()) return
        busy = true
        scope.launch { error = ListenTogether.join(context, code); busy = false }
    }

    val s = session
    SectionLabel("Listen together", trailing = s?.let { if (it.hosting) "HOSTING" else "IN A ROOM" })
    when {
        s == null -> Column(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
            Panel {
                Text("Same song, same second", style = Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 17.sp))
                Spacer(Modifier.height(4.dp))
                Text("Start a room and send the code. Everyone who joins hears what you play, synced.", style = Small)
                Spacer(Modifier.height(14.dp))
                Pill(if (busy) "Starting…" else "Start a room", primary = true, enabled = !busy, icon = R.drawable.group, modifier = Modifier.fillMaxWidth()) {
                    busy = true
                    scope.launch {
                        if (ListenTogether.host(context) == null) error = "Couldn't start a room, try again"
                        busy = false
                    }
                }
            }
            Spacer(Modifier.height(10.dp))
            PillField(
                value = code,
                onValueChange = { code = it.take(40).uppercase(); error = null },
                placeholder = "Got a room code?",
                action = "Join",
                busy = busy,
                onAction = ::join,
            )
            AnimatedVisibility(error != null) {
                Text(error.orEmpty(), style = Small.copy(color = StatusDnd), modifier = Modifier.padding(start = 20.dp, top = 8.dp))
            }
        }
        s.hosting -> HostingRoom(s)
        else -> GuestRoom(s)
    }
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

@Composable
private fun AddFriendSection() {
    val scope = rememberCoroutineScope()
    var input by remember { mutableStateOf("") }
    var result by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun send() {
        if (input.isBlank() || busy) return
        busy = true
        scope.launch {
            val error = Social.addFriend(input)
            result = if (error == null) true to "Request sent 🤝" else false to error
            if (error == null) input = ""
            busy = false
        }
    }
    SectionLabel("Add a friend")
    Column(Modifier.padding(horizontal = HomeContentInset - 12.dp)) {
        PillField(
            value = input,
            onValueChange = { input = it.take(80); result = null },
            placeholder = "Code, @username or invite link",
            action = "Add",
            busy = busy,
            onAction = ::send,
        )
        result?.let { (ok, text) ->
            Text(text, style = Small.copy(color = if (ok) StatusOnline else StatusDnd), modifier = Modifier.padding(start = 20.dp, top = 8.dp))
        }
    }
}

@Composable
private fun RequestsSection() {
    val requests by Social.requests.collectAsState()
    val scope = rememberCoroutineScope()
    if (requests.isEmpty()) return
    SectionLabel("Requests", trailing = requests.size.toString())
    Column(
        Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .clip(RoundedCornerShape(22.dp))
            .background(Surface),
    ) {
        requests.forEach { req ->
            RequestRow(req, onAccept = { scope.launch { Social.accept(req.profile.id) } }, onRemove = { scope.launch { Social.remove(req.profile.id) } })
        }
    }
}

@Composable
private fun RequestRow(req: FriendRequest, onAccept: () -> Unit, onRemove: () -> Unit) {
    val name = req.profile.displayName.ifBlank { req.profile.username }
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
        Avatar(name, null, 44.dp, userId = req.profile.id)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(name, style = Body.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(if (req.incoming) "@${req.profile.username} wants to be friends" else "Waiting on @${req.profile.username}", style = Small, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (req.incoming) {
            RoundIcon(R.drawable.check, "Accept", Color.White, Color.Black, onAccept)
            Spacer(Modifier.width(8.dp))
        }
        RoundIcon(R.drawable.close, if (req.incoming) "Decline" else "Cancel", SurfaceHi, Color.White, onRemove)
    }
}

@Composable
private fun RoundIcon(icon: Int, label: String, bg: Color, tint: Color, onClick: () -> Unit) {
    Box(
        Modifier.size(38.dp).clip(CircleShape).background(bg).clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), contentDescription = label, tint = tint, modifier = Modifier.size(18.dp)) }
}

// ---- friends ------------------------------------------------------------------------------------------------------

@Composable
private fun FriendsSection() {
    val friends by Social.friends.collectAsState()
    val online = friends.count { it.shownStatus != "offline" }
    SectionLabel("Friends", trailing = if (friends.isEmpty()) null else "$online ONLINE · ${friends.size}")
    if (friends.isEmpty()) {
        Notice("No friends yet 👀", "Send your code with Invite, or paste theirs above.")
        return
    }
    Column(
        Modifier
            .padding(horizontal = HomeContentInset - 12.dp)
            .clip(RoundedCornerShape(22.dp))
            .background(Surface),
    ) {
        friends.forEach { FriendRow(it) }
    }
}

@Composable
private fun FriendRow(friend: Friend) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val playerConnection = LocalPlayerConnection.current
    var menu by remember { mutableStateOf(false) }
    val status = friend.shownStatus
    val p = friend.presence?.takeIf { status != "offline" }
    val name = friend.profile.displayName.ifBlank { friend.profile.username }
    val listening = p?.songTitle != null

    Box {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    // tapping a friend who's listening plays the same song; anyone else opens their menu
                    val id = p?.songId
                    if (id != null && playerConnection != null) {
                        playerConnection.playQueue(
                            YouTubeQueue(
                                WatchEndpoint(videoId = id),
                                MediaMetadata(id, p.songTitle.orEmpty(), listOf(MediaMetadata.Artist(null, p.songArtist.orEmpty())), -1, p.songArtwork),
                            ),
                        )
                        TopToaster.show("Playing what $name's playing", thumbnail = p.songArtwork)
                    } else menu = true
                }
                .padding(horizontal = 14.dp, vertical = 10.dp)
                .graphicsLayer { alpha = if (status == "offline") 0.55f else 1f },
        ) {
            Avatar(name, status, 48.dp, Surface, userId = friend.profile.id)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(name, style = Body.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (friend.profile.badge == "owner") com.mochyy.mochymusic.ui.screens.profile.OwnerMark(16.dp, Modifier.padding(start = 5.dp))
                }
                if (listening) {
                    Text(p.songTitle.orEmpty(), style = Small.copy(color = Color.White.copy(alpha = 0.85f)), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (!p.songArtist.isNullOrBlank()) Text(p.songArtist, style = Small.copy(color = Faint, fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                } else {
                    Text(
                        when (status) { "online" -> "Online"; "idle" -> "Idle"; "dnd" -> "Do not disturb"; else -> friend.lastSeen() ?: "Offline" },
                        style = Small.copy(color = if (status == "offline") Faint else statusColor(status)),
                    )
                }
            }
            val jam = p?.jamCode
            if (jam != null) {
                Spacer(Modifier.width(8.dp))
                Pill("Join") { scope.launch { ListenTogether.join(context, jam)?.let { TopToaster.show(it) } } }
            } else if (listening) {
                Spacer(Modifier.width(8.dp))
                Box {
                    AsyncImage(
                        model = p.songArtwork, contentDescription = null, contentScale = ContentScale.Crop,
                        modifier = Modifier.size(46.dp).clip(RoundedCornerShape(10.dp)).background(SurfaceHi),
                    )
                }
            }
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, modifier = Modifier.background(SurfaceHi)) {
            DropdownMenuItem(text = { Text("@${friend.profile.username} · ${friend.profile.friendCode}", style = Small) }, onClick = { menu = false }, enabled = false)
            DropdownMenuItem(text = { Text("Remove friend", style = Body.copy(color = StatusDnd)) }, onClick = { menu = false; scope.launch { Social.remove(friend.profile.id) } })
        }
    }
}

// ---- status picker ------------------------------------------------------------------------------------------------

/** the status chooser: a dark card rising from the bottom, one big row per status with its glowing dot */
@Composable
private fun StatusPicker(current: SocialStatus, onDismiss: () -> Unit, onPick: (SocialStatus) -> Unit) {
    val haptics = LocalHapticFeedback.current
    val rise = remember { Animatable(0f) }
    LaunchedEffect(Unit) { rise.animateTo(1f, spring(dampingRatio = 0.78f, stiffness = 420f)) }
    androidx.compose.ui.window.Dialog(
        onDismissRequest = onDismiss,
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .clickable(interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, indication = null, onClick = onDismiss),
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
                    .padding(10.dp),
            ) {
                Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 4.dp, bottom = 10.dp).size(36.dp, 4.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)))
                Text("SET STATUS", style = Mono, modifier = Modifier.padding(start = 14.dp, bottom = 8.dp))
                SocialStatus.entries.forEach { option ->
                    val picked = option == current
                    val color = statusColor(option.wire)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 2.dp)
                            .clip(RoundedCornerShape(22.dp))
                            .background(if (picked) SurfaceHi else Color.Transparent)
                            .clickable {
                                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                                onPick(option)
                            }
                            .padding(horizontal = 14.dp, vertical = 14.dp),
                    ) {
                        // a soft halo behind the dot, the colour you'll show up as
                        Box(Modifier.size(40.dp).clip(CircleShape).background(color.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
                            Box(Modifier.size(14.dp).clip(CircleShape).background(color))
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Text(option.label(), style = Body.copy(fontWeight = FontWeight.SemiBold, fontSize = 16.sp))
                            Text(option.hint(), style = Small)
                        }
                        if (picked) Icon(painterResource(R.drawable.check), contentDescription = "Current", tint = Color.White, modifier = Modifier.size(20.dp))
                    }
                }
            }
        }
    }
}

// ---- this week's leaderboard --------------------------------------------------------------------------------------

/** who listened the most this week, you and your friends, with arrows for who moved up or down since last week */
@Composable
fun WeekBoard(horizontalPadding: Dp = HomeContentInset - 12.dp, label: Boolean = true) {
    val state by Social.state.collectAsState()
    if (state !is SocialState.Ready) return
    val context = LocalContext.current
    val database = com.mochyy.mochymusic.LocalDatabase.current
    val board by Social.board.collectAsState()
    val friends by Social.friends.collectAsState()
    LaunchedEffect(friends.size) {
        Social.uploadWeeks(context, database)
        Social.refreshBoard()
    }
    if (board.isEmpty()) return
    val (photoPref) = rememberPreference(ProfilePicUriKey, "")
    val photo: Any? = photoPref.takeIf { it.isNotBlank() }?.let { if (it.contains("://")) it else "file://$it" }
    val mine = board.firstOrNull { it.isMe }

    if (label) SectionLabel("This week", trailing = "MON – SUN")
    Column(
        Modifier
            .padding(horizontal = horizontalPadding)
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Surface)
            .padding(horizontal = 18.dp, vertical = 18.dp),
    ) {
        if (mine != null) {
            Text(
                "You listened for ${mine.minutes} minutes this week.",
                style = Title.copy(fontSize = 22.sp, lineHeight = 26.sp),
            )
            Spacer(Modifier.height(16.dp))
            Box(Modifier.fillMaxWidth().height(1.dp).background(SurfaceHi))
            Spacer(Modifier.height(8.dp))
        }
        // the top three stand on a podium that rises in; everyone after is a row
        val podium = board.size >= 2
        if (podium) {
            Podium(board.take(3), photo)
            if (board.size > 3) {
                Spacer(Modifier.height(10.dp))
                Box(Modifier.fillMaxWidth().height(1.dp).background(SurfaceHi))
                Spacer(Modifier.height(4.dp))
            }
        }
        (if (podium) board.drop(3) else board).forEach { entry ->
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                Column(Modifier.width(26.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    val moved = entry.lastRank?.let { it - entry.rank } ?: 0
                    if (moved > 0) Text("▲", color = Color(0xFFB57BFF), fontSize = 11.sp)
                    Text(entry.rank.toString(), style = Body.copy(fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace))
                    if (moved < 0) Text("▼", color = StatusDnd, fontSize = 11.sp)
                }
                Spacer(Modifier.width(10.dp))
                if (entry.isMe && photo != null) {
                    AsyncImage(photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(44.dp).clip(CircleShape))
                } else {
                    Avatar(entry.name, null, 44.dp, userId = entry.userId)
                }
                Spacer(Modifier.width(12.dp))
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        if (entry.isMe) "You" else entry.name,
                        style = Body.copy(fontWeight = if (entry.isMe) FontWeight.Bold else FontWeight.Medium, color = if (entry.isMe) Color.White else Color.White.copy(alpha = 0.75f)),
                        maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false),
                    )
                    if (entry.owner) com.mochyy.mochymusic.ui.screens.profile.OwnerMark(16.dp, Modifier.padding(start = 5.dp))
                }
                Text(
                    "${entry.minutes} min",
                    style = Body.copy(fontWeight = FontWeight.SemiBold, color = if (entry.isMe) Color.White else Muted),
                )
            }
        }
    }
}

// ---- podium -----------------------------------------------------------------------------------------------------

private val PodiumHeights = listOf(92.dp, 64.dp, 46.dp)
private val PodiumGold = Brush.verticalGradient(listOf(Color(0xFFB57BFF), Color(0xFF7FD4FF).copy(alpha = 0.55f)))

/** first in the middle and tallest, second on the left, third on the right; the pillars rise one after another */
@Composable
private fun Podium(top: List<com.mochyy.mochymusic.social.BoardEntry>, myPhoto: Any?) {
    // left to right: 2nd, 1st, 3rd
    val order = listOf(1, 0, 2).filter { it < top.size }
    Row(
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
    ) {
        order.forEach { place ->
            val entry = top[place]
            val rise = remember(entry.userId) { Animatable(0f) }
            LaunchedEffect(entry.userId) {
                kotlinx.coroutines.delay(140L * (2 - place))
                rise.animateTo(1f, spring(dampingRatio = 0.62f, stiffness = 260f))
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                val size = if (place == 0) 64.dp else 50.dp
                Box(contentAlignment = Alignment.TopCenter) {
                    if (entry.isMe && myPhoto != null) {
                        AsyncImage(myPhoto, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.padding(top = 10.dp).size(size).clip(CircleShape))
                    } else {
                        Box(Modifier.padding(top = 10.dp)) { Avatar(entry.name, null, size, userId = entry.userId) }
                    }
                    if (place == 0) Text("👑", fontSize = 18.sp, modifier = Modifier.graphicsLayer { translationY = -6.dp.toPx() * (1f - rise.value) })
                }
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        if (entry.isMe) "You" else entry.name,
                        style = Body.copy(fontWeight = FontWeight.Bold, fontSize = 13.sp),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (entry.owner) com.mochyy.mochymusic.ui.screens.profile.OwnerMark(13.dp, Modifier.padding(start = 3.dp))
                }
                Text("${entry.minutes} min", style = Small.copy(fontSize = 12.sp))
                Spacer(Modifier.height(8.dp))
                Box(
                    contentAlignment = Alignment.TopCenter,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(PodiumHeights[place])
                        .graphicsLayer {
                            transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f)
                            scaleY = rise.value
                        }
                        .clip(RoundedCornerShape(topStart = 14.dp, topEnd = 14.dp))
                        .then(if (place == 0) Modifier.background(PodiumGold) else Modifier.background(SurfaceHi)),
                ) {
                    Text(
                        "${entry.rank}",
                        style = Body.copy(fontWeight = FontWeight.Black, fontFamily = FontFamily.Monospace, fontSize = 20.sp, color = if (place == 0) Color.Black.copy(alpha = 0.7f) else Color.White.copy(alpha = 0.6f)),
                        modifier = Modifier.padding(top = 8.dp),
                    )
                }
            }
        }
    }
}
