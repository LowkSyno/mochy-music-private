// the friends tab: your card and status, listen together rooms, adding friends and seeing what they're playing right now

package com.mochyy.mochymusic.ui.screens.friends

import android.content.ClipData
import android.content.Intent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.social.Friend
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
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.launch

// discord's colours, so the dots read the same way people already know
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
    SocialStatus.INVISIBLE -> "You look offline and your music is hidden"
}

@Composable
fun FriendsScreen(navController: NavController) {
    val context = LocalContext.current
    val state by Social.state.collectAsState()
    LaunchedEffect(Unit) {
        Social.start(context)
        // while the tab is open, check every half minute so someone who closed the app turns offline here too
        while (true) {
            Social.refreshFriends()
            kotlinx.coroutines.delay(30_000)
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = LocalPlayerAwareWindowInsets.current.only(WindowInsetsSides.Bottom).asPaddingValues(),
    ) {
        item {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .windowInsetsPadding(WindowInsets.statusBars)
                    .padding(start = 20.dp, end = 8.dp, top = 12.dp, bottom = 8.dp),
            ) {
                Text("Friends", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            }
        }
        when (val s = state) {
            SocialState.NotSetUp -> item { Notice("Friends isn't set up in this build", "Re:Play needs its friends server address. Ask whoever gave you the app for a new build.") }
            SocialState.Connecting -> item {
                Box(Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            }
            is SocialState.Failed -> item {
                Notice("Couldn't connect", s.message) { TextButton(onClick = { Social.start(context) }) { Text("Try again") } }
            }
            SocialState.NeedsProfile -> item { PickUsername() }
            is SocialState.Ready -> readyContent(s.me)
        }
    }
}

private fun androidx.compose.foundation.lazy.LazyListScope.readyContent(me: SocialProfile) {
    item { MyCard(me) }
    item { ListenTogetherCard() }
    item { AddFriendCard() }
    item { RequestsSection() }
    item { SectionTitle("Friends") }
    item { FriendsList() }
}

@Composable
private fun Notice(title: String, body: String, action: (@Composable () -> Unit)? = null) {
    Card {
        Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        Text(body, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        action?.invoke()
    }
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .padding(horizontal = 16.dp, vertical = 6.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(MaterialTheme.colorScheme.surfaceContainer)
            .padding(16.dp)
            .animateContentSize(),
    ) { content() }
}

@Composable
private fun SectionTitle(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(start = 24.dp, top = 16.dp, bottom = 4.dp),
    )
}

@Composable
private fun PickUsername() {
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf("") }
    var display by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    Card {
        Text("Pick a username", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        Text("Friends find you by this. You also get a code to share.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.height(12.dp))
        OutlinedTextField(
            value = name, onValueChange = { name = it.filter { c -> c.isLetterOrDigit() || c == '_' || c == '.' }.take(24); error = null },
            label = { Text("Username") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
            isError = error != null, supportingText = error?.let { { Text(it) } },
        )
        OutlinedTextField(
            value = display, onValueChange = { display = it.take(40) },
            label = { Text("Display name (optional)") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
        )
        Spacer(Modifier.height(12.dp))
        Button(
            enabled = !busy && name.length >= 3,
            onClick = {
                busy = true
                scope.launch { error = Social.createProfile(name, display); busy = false }
            },
            modifier = Modifier.fillMaxWidth(),
        ) { Text(if (busy) "Saving…" else "Let's go") }
    }
}

@Composable
private fun Avatar(name: String, status: String?, size: Int = 44) {
    Box(Modifier.size(size.dp)) {
        Box(
            Modifier.size(size.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primaryContainer),
            contentAlignment = Alignment.Center,
        ) {
            Text(name.take(1).uppercase(), color = MaterialTheme.colorScheme.onPrimaryContainer, fontWeight = FontWeight.Bold, fontSize = (size / 2.4).sp)
        }
        if (status != null) {
            Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .size((size * 0.32f).dp)
                    .border(2.5.dp, MaterialTheme.colorScheme.surfaceContainer, CircleShape)
                    .padding(2.5.dp)
                    .clip(CircleShape)
                    .background(statusColor(status)),
            )
        }
    }
}

@Composable
private fun MyCard(me: SocialProfile) {
    val context = LocalContext.current
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    val (statusName, setStatus) = rememberPreference(SocialStatusKey, SocialStatus.ONLINE.name)
    val (share, setShare) = rememberPreference(SocialShareListeningKey, true)
    val status = SocialStatus.of(statusName)
    var menu by remember { mutableStateOf(false) }

    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Avatar(me.displayName.ifBlank { me.username }, status.wire, 52)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(me.displayName.ifBlank { me.username }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                Text("@${me.username}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Box {
                FilledTonalButton(onClick = { menu = true }) {
                    Box(Modifier.size(10.dp).clip(CircleShape).background(statusColor(status.wire)))
                    Spacer(Modifier.width(6.dp))
                    Text(status.label())
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    SocialStatus.entries.forEach { option ->
                        DropdownMenuItem(
                            leadingIcon = { Box(Modifier.size(12.dp).clip(CircleShape).background(statusColor(option.wire))) },
                            text = {
                                Column {
                                    Text(option.label())
                                    Text(option.hint(), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            },
                            onClick = {
                                menu = false
                                setStatus(option.name)
                                Social.republish(context)
                            },
                        )
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Your code", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(me.friendCode, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp)
            }
            IconButton(onClick = {
                scope.launch { clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("Re:Play code", me.friendCode))) }
                com.mochyy.mochymusic.ui.component.TopToaster.show("Code copied", iconRes = R.drawable.content_copy)
            }) {
                Icon(painterResource(R.drawable.content_copy), contentDescription = "Copy code")
            }
            IconButton(onClick = {
                context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, Social.inviteText(me)), "Invite a friend"))
            }) {
                Icon(painterResource(R.drawable.share), contentDescription = "Share invite")
            }
        }
        Spacer(Modifier.height(4.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Show what I'm listening to", style = MaterialTheme.typography.bodyLarge)
                Text(
                    if (status == SocialStatus.INVISIBLE) "Hidden while you appear offline" else "Friends see your song live",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            AppSwitch(checked = share, onCheckedChange = { setShare(it); Social.republish(context) })
        }
    }
}

@Composable
private fun ListenTogetherCard() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val session by ListenTogether.session.collectAsState()
    var code by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.group), contentDescription = null, tint = MaterialTheme.colorScheme.primary)
            Spacer(Modifier.width(8.dp))
            Text("Listen together", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        }
        Spacer(Modifier.height(8.dp))
        val s = session
        when {
            s == null -> {
                Text("Start a room and share the code. Everyone hears the same song at the same moment.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(10.dp))
                Button(
                    enabled = !busy,
                    onClick = {
                        busy = true
                        scope.launch {
                            if (ListenTogether.host(context) == null) error = "Couldn't start a room, try again"
                            busy = false
                        }
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) { Text("Start a room") }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = code, onValueChange = { code = it.take(40); error = null },
                        placeholder = { Text("Room code") }, singleLine = true, modifier = Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = {
                            busy = true
                            scope.launch { error = ListenTogether.join(context, code); busy = false }
                        }),
                    )
                    Spacer(Modifier.width(8.dp))
                    OutlinedButton(enabled = !busy && code.isNotBlank(), onClick = {
                        busy = true
                        scope.launch { error = ListenTogether.join(context, code); busy = false }
                    }) { Text("Join") }
                }
            }
            s.hosting -> HostingRoom(s)
            else -> GuestRoom(s)
        }
        AnimatedVisibility(error != null) {
            Text(error.orEmpty(), color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(top = 6.dp))
        }
    }
}

@Composable
private fun HostingRoom(s: JamSession) {
    val context = LocalContext.current
    Text("You're hosting", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Text(s.code, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, letterSpacing = 3.sp)
    Text(
        when (s.listeners) { 0 -> "Waiting for friends to join"; 1 -> "1 friend listening"; else -> "${s.listeners} friends listening" },
        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    s.nowPlaying?.let { NowPlayingRow(it.title, it.artist, it.artwork) }
    Spacer(Modifier.height(10.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = {
            val text = "Listen with me on Re:Play 🎧 room code ${s.code}\nreplay://jam/${s.code}"
            context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), "Share room"))
        }, modifier = Modifier.weight(1f)) { Text("Share") }
        OutlinedButton(onClick = { ListenTogether.leave() }, modifier = Modifier.weight(1f)) { Text("End room") }
    }
}

@Composable
private fun GuestRoom(s: JamSession) {
    Text(
        if (s.hostName.isNotBlank()) "Listening with ${s.hostName}" else "In room ${s.code}",
        style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium,
    )
    val np = s.nowPlaying
    if (np != null) NowPlayingRow(np.title, np.artist, np.artwork)
    else Text("Waiting for the host's music…", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Spacer(Modifier.height(10.dp))
    OutlinedButton(onClick = { ListenTogether.leave() }, modifier = Modifier.fillMaxWidth()) { Text("Leave room") }
}

@Composable
private fun NowPlayingRow(title: String, artist: String, artwork: String?) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 8.dp)) {
        AsyncImage(
            model = artwork, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(MaterialTheme.colorScheme.surfaceVariant),
        )
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodyLarge)
            Text(artist, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun AddFriendCard() {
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
    Card {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.group_add), contentDescription = null, tint = MaterialTheme.colorScheme.primary)
            Spacer(Modifier.width(8.dp))
            Text("Add a friend", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
        }
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = input, onValueChange = { input = it.take(80); result = null },
                placeholder = { Text("Code, username or invite link") }, singleLine = true, modifier = Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                keyboardActions = KeyboardActions(onSend = { send() }),
            )
            Spacer(Modifier.width(8.dp))
            Button(enabled = !busy && input.isNotBlank(), onClick = { send() }) { Text("Add") }
        }
        result?.let { (ok, text) ->
            Text(text, style = MaterialTheme.typography.bodySmall, color = if (ok) StatusOnline else MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 6.dp))
        }
    }
}

@Composable
private fun RequestsSection() {
    val requests by Social.requests.collectAsState()
    val scope = rememberCoroutineScope()
    if (requests.isEmpty()) return
    Column {
        SectionTitle("Requests")
        requests.forEach { req -> RequestRow(req, onAccept = { scope.launch { Social.accept(req.profile.id) } }, onRemove = { scope.launch { Social.remove(req.profile.id) } }) }
    }
}

@Composable
private fun RequestRow(req: FriendRequest, onAccept: () -> Unit, onRemove: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 6.dp)) {
        Avatar(req.profile.displayName.ifBlank { req.profile.username }, null, 40)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(req.profile.displayName.ifBlank { req.profile.username }, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
            Text(if (req.incoming) "Wants to be friends" else "Request sent", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (req.incoming) {
            IconButton(onClick = onAccept) { Icon(painterResource(R.drawable.check), contentDescription = "Accept", tint = StatusOnline) }
        }
        IconButton(onClick = onRemove) { Icon(painterResource(R.drawable.close), contentDescription = if (req.incoming) "Decline" else "Cancel") }
    }
}

@Composable
private fun FriendsList() {
    val friends by Social.friends.collectAsState()
    if (friends.isEmpty()) {
        Text(
            "No friends yet. Share your code or add theirs above 👀",
            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 24.dp, vertical = 12.dp),
        )
        return
    }
    Column { friends.forEach { FriendRow(it) } }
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

    Box {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable {
                    // tapping a friend who's listening plays the same song
                    val id = p?.songId
                    if (id != null && playerConnection != null) {
                        playerConnection.playQueue(
                            YouTubeQueue(
                                WatchEndpoint(videoId = id),
                                MediaMetadata(id, p.songTitle.orEmpty(), listOf(MediaMetadata.Artist(null, p.songArtist.orEmpty())), -1, p.songArtwork),
                            ),
                        )
                    } else menu = true
                }
                .padding(horizontal = 20.dp, vertical = 8.dp),
        ) {
            Avatar(name, status, 46)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(name, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                val line = when {
                    p?.songTitle != null -> "🎧 ${p.songTitle}" + (p.songArtist?.takeIf { it.isNotBlank() }?.let { " · $it" } ?: "")
                    status == "online" -> "Online"
                    status == "idle" -> "Idle"
                    status == "dnd" -> "Do not disturb"
                    else -> "Offline"
                }
                Text(line, style = MaterialTheme.typography.bodySmall, color = if (p?.songTitle != null) StatusOnline else MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            if (p?.songArtwork != null) {
                AsyncImage(
                    model = p.songArtwork, contentDescription = null, contentScale = ContentScale.Crop,
                    modifier = Modifier.size(40.dp).clip(RoundedCornerShape(8.dp)),
                )
            }
            val jam = p?.jamCode
            if (jam != null) {
                Spacer(Modifier.width(8.dp))
                FilledTonalButton(onClick = { scope.launch { ListenTogether.join(context, jam) } }) { Text("Join") }
            }
            IconButton(onClick = { menu = true }) { Icon(painterResource(R.drawable.more_vert), contentDescription = "More") }
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text("@${friend.profile.username} · ${friend.profile.friendCode}") }, onClick = { menu = false }, enabled = false)
            DropdownMenuItem(text = { Text("Remove friend") }, onClick = { menu = false; scope.launch { Social.remove(friend.profile.id) } })
        }
    }
}
