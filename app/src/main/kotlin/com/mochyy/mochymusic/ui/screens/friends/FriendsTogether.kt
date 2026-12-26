// things to do together: rooms your friends have open, and starting or joining one

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.ListenTogether
import com.mochyy.mochymusic.ui.component.HomeLabelStyle
import com.mochyy.mochymusic.ui.component.HomeTitleStyle
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.utils.resize
import kotlinx.coroutines.launch

/** friends who have a room open right now, one tap from being in it */
@Composable
internal fun OpenRooms(friends: List<Friend>) {
    val open = remember(friends) { friends.filter { it.shownStatus != "offline" && it.presence?.jamCode != null } }
    if (open.isEmpty()) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(start = FriendsEdge, end = FriendsEdge, bottom = 12.dp)) {
        open.forEach { friend ->
            val p = friend.presence ?: return@forEach
            val code = p.jamCode ?: return@forEach
            Box(Modifier.fillMaxWidth().height(96.dp).clip(RoundedCornerShape(28.dp)).background(friendColor(friend.name()).copy(alpha = 0.5f))) {
                if (p.songArtwork != null) AsyncImage(p.songArtwork.resize(600, 600), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
                Box(Modifier.matchParentSize().background(Brush.horizontalGradient(listOf(Color.Black.copy(alpha = 0.85f), Color.Black.copy(alpha = 0.45f)))))
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.matchParentSize().padding(horizontal = 16.dp)) {
                    Box(Modifier.border(2.dp, Brush.sweepGradient(FriendsFx.Live), CircleShape).padding(4.dp)) { Avatar(friend.name(), null, 46.dp, userId = friend.profile.id) }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text("${friend.firstName()}'s room", style = HomeLabelStyle.copy(fontSize = 17.sp), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(p.songTitle ?: "Open now", style = LineText, color = Color.White.copy(alpha = 0.78f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Spacer(Modifier.width(10.dp))
                    BigPill("Join", null) { scope.launch { ListenTogether.join(context, code)?.let { TopToaster.show(it) } } }
                }
            }
        }
    }
}

/** starting a room or typing in someone's code, all on one card */
@Composable
internal fun RoomCard(friends: List<Friend>) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    fun join() {
        if (busy || code.isBlank()) return
        busy = true
        scope.launch {
            error = ListenTogether.join(context, code)
            busy = false
        }
    }
    fun start() {
        if (busy) return
        busy = true
        scope.launch {
            error = if (ListenTogether.host(context) == null) "Couldn't start a room, try again" else null
            busy = false
        }
    }
    val typing = NameText.copy(fontSize = 15.sp, lineHeight = 18.sp)
    Box(Modifier.padding(horizontal = FriendsEdge).fillMaxWidth().clip(RoundedCornerShape(32.dp))) {
        Box(Modifier.matchParentSize()) { AuroraBackdrop(listOf(Color(0xFF6A5CFF), Color(0xFF00B8FF), Color(0xFFFF5CC8)), key = Unit) }
        Column(Modifier.padding(22.dp)) {
            if (friends.isNotEmpty()) {
                FaceStack(friends, 44.dp, Color.Black.copy(alpha = 0.3f), max = 4)
                Spacer(Modifier.height(36.dp))
            }
            Text("Listen together", style = HomeTitleStyle.copy(fontSize = 30.sp, lineHeight = 34.sp), color = Color.White)
            Spacer(Modifier.height(4.dp))
            Text("Start a room and everyone in it hears what you play, at the same second.", style = LineText.copy(fontSize = 15.sp, lineHeight = 20.sp), color = Color.White.copy(alpha = 0.8f))
            Spacer(Modifier.height(18.dp))
            BigPill(if (busy) "One second" else "Start a room", R.drawable.group, Modifier.fillMaxWidth(), enabled = !busy, onClick = ::start)
            Spacer(Modifier.height(10.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().height(48.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f)).padding(start = 20.dp),
            ) {
                Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                    if (code.isEmpty()) Text("Got a room code?", style = typing.copy(color = Color.White.copy(alpha = 0.65f), fontWeight = FontWeight.Normal), maxLines = 1)
                    BasicTextField(
                        value = code,
                        onValueChange = {
                            code = it.take(40).uppercase()
                            error = null
                        },
                        singleLine = true,
                        textStyle = typing,
                        cursorBrush = SolidColor(Color.White),
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = { join() }),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                Text(
                    "Join",
                    style = typing.copy(color = Color.White.copy(alpha = if (code.isBlank() || busy) 0.4f else 1f)),
                    modifier = Modifier.clip(CircleShape).clickable(enabled = code.isNotBlank() && !busy) { join() }.padding(horizontal = 20.dp, vertical = 14.dp),
                )
            }
            AnimatedVisibility(error != null) {
                Text(error.orEmpty(), style = LineText, color = Color(0xFFFFB3B5), modifier = Modifier.padding(start = 6.dp, top = 10.dp))
            }
        }
    }
}
