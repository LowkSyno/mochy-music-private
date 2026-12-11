// Blend 2.0 on the friends page: the Blends row, the group picker and the Blend itself, made of what you and your
// friends play most, mixed fresh every day, and savable as a playlist that keeps mixing itself

package com.mochyy.mochymusic.ui.screens.friends

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.ProfilePicUriKey
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.social.BlendMember
import com.mochyy.mochymusic.social.BlendSong
import com.mochyy.mochymusic.social.BlendStore
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.blendKey
import com.mochyy.mochymusic.social.groupMatch
import com.mochyy.mochymusic.social.mixBlend
import com.mochyy.mochymusic.social.sharedArtists
import com.mochyy.mochymusic.social.tasteMatch
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val BlendSurface = Color(0xFF1C1C1E)
private val BlendSurfaceHi = Color(0xFF2F2F2F)
private val BlendMuted = Color(0xFFB5B5B5)
private val BlendFaint = Color(0xFF7A7A7A)
private val BlendPurple = Color(0xFF7B4DFF)
private val BlendTitle = TextStyle(fontWeight = FontWeight.Bold, fontSize = 22.sp, lineHeight = 26.sp, letterSpacing = (-0.6).sp, color = Color.White)
private val BlendBody = TextStyle(fontSize = 15.sp, color = Color.White)
private val BlendSmall = TextStyle(fontSize = 13.sp, color = BlendMuted)
private val BlendMono = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = BlendMuted, letterSpacing = 0.6.sp)

/** at most this many friends in one Blend, so each person still has room in it */
private const val MaxBlendFriends = 5

private val GroupBrush = Brush.linearGradient(listOf(Color(0xFF7B4DFF), Color(0xFF2F8CFF), Color(0xFF14C2A3)))

private fun Friend.firstName(): String = profile.displayName.ifBlank { profile.username }.substringBefore(' ')

/** "Alex", "Alex + Sam", and past two friends "4 friends" */
private fun blendTitle(friends: List<Friend>): String = when {
    friends.size <= 2 -> friends.joinToString(" + ") { it.firstName() }
    else -> "${friends.size} friends"
}

/** a Blend's own colours, picked from who's in it, so the same group always looks the same */
private fun blendBrush(key: String): Brush {
    val hue = ((key.hashCode() % 360) + 360) % 360
    fun c(h: Int, s: Float, v: Float) = Color.hsv(((h % 360) + 360) % 360f, s, v)
    return Brush.linearGradient(listOf(c(hue, 0.62f, 0.78f), c(hue + 55, 0.58f, 0.62f), c(hue + 130, 0.55f, 0.42f)))
}

@Composable
private fun rememberMyPhoto(): Any? {
    val (photoPref) = rememberPreference(ProfilePicUriKey, "")
    return photoPref.takeIf { it.isNotBlank() }?.let { if (it.contains("://")) it else "file://$it" }
}

/** your round picture, or a Y when you haven't set one */
@Composable
private fun MyFace(photo: Any?, size: Dp) {
    Box(Modifier.size(size).clip(CircleShape).background(BlendSurfaceHi), contentAlignment = Alignment.Center) {
        Text("Y", color = Color.White, fontWeight = FontWeight.Bold, fontSize = (size.value / 2.4f).sp)
        if (photo != null) AsyncImage(photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
    }
}

/** the Blend's cover: its colours, and your face with up to two of theirs overlapping in the middle */
@Composable
private fun BlendCover(key: String, friends: List<Friend>, myPhoto: Any?, size: Dp, brush: Brush = blendBrush(key)) {
    Box(
        Modifier.size(size).clip(RoundedCornerShape(size * 0.2f)).background(brush),
        contentAlignment = Alignment.Center,
    ) {
        val face = size * 0.4f
        val shown = friends.take(2)
        val step = face * 0.62f
        val total = step * shown.size + face
        Box(Modifier.size(width = total, height = face)) {
            Box(Modifier.border(2.dp, Color.Black.copy(alpha = 0.25f), CircleShape)) { MyFace(myPhoto, face) }
            shown.forEachIndexed { index, f ->
                Box(Modifier.offset(x = step * (index + 1)).border(2.dp, Color.Black.copy(alpha = 0.25f), CircleShape)) {
                    Avatar(f.profile.displayName.ifBlank { f.profile.username }, null, face, Color.Transparent, userId = f.profile.id)
                }
            }
        }
        if (friends.size > 2) {
            Text(
                "+${friends.size - 2}",
                style = BlendSmall.copy(color = Color.White, fontWeight = FontWeight.Bold, fontSize = 11.sp),
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .padding(size * 0.07f)
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.35f))
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
    }
}

/** the way into a Blend from a friend's sheet */
@Composable
internal fun BlendTile(name: String, onClick: () -> Unit) {
    val first = name.substringBefore(' ')
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .pressBounce(interaction, pressedScale = 0.97f)
            .clip(RoundedCornerShape(22.dp))
            .background(GroupBrush)
            .clickable(interactionSource = interaction, indication = androidx.compose.material3.ripple(), onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
    ) {
        Box(Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_mix_it), contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text("Blend with $first", style = BlendBody.copy(fontWeight = FontWeight.Bold))
            Text("One mix of what you both play most, new every day", style = BlendSmall.copy(color = Color.White.copy(alpha = 0.75f)))
        }
        Icon(painterResource(R.drawable.play), contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
    }
}

// ---- the Blends row on the friends page ----

/** a row of Blends: a group one first, then one with each friend, best match first */
@Composable
internal fun BlendsSection(friends: List<Friend>, onOpen: (List<String>) -> Unit, onGroup: () -> Unit) {
    val context = LocalContext.current
    val database = LocalDatabase.current
    val myPhoto = rememberMyPhoto()
    val saved by remember(context) { BlendStore.saved(context) }.collectAsState(initial = emptyList())
    var matches by remember { mutableStateOf<Map<String, Int>>(emptyMap()) }
    val ids = friends.map { it.profile.id }

    LaunchedEffect(ids.sorted().joinToString()) {
        val mine = withContext(Dispatchers.IO) { runCatching { Social.localTaste(database) }.getOrDefault(emptyList()) }
        val tastes = Social.tastesOf(ids).getOrNull().orEmpty()
        if (mine.isNotEmpty()) matches = tastes.mapValues { tasteMatch(mine, it.value) }
        // saved Blends get today's mix while you're here too, not only while music plays
        BlendStore.refreshSaved(context, database)
    }

    val me = Social.myId()
    SectionLabel("Blends", trailing = "NEW MIX DAILY")
    LazyRow(
        contentPadding = PaddingValues(horizontal = HomeContentInset - 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item(key = "group") {
            BlendCard(
                title = "Group Blend",
                line = "Up to ${MaxBlendFriends + 1} of you",
                saved = false,
                onClick = onGroup,
            ) {
                Box(Modifier.size(132.dp).clip(RoundedCornerShape(26.dp)).background(GroupBrush), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.group_add), contentDescription = null, tint = Color.White, modifier = Modifier.size(44.dp))
                }
            }
        }
        items(friends.sortedByDescending { matches[it.profile.id] ?: -1 }, key = { it.profile.id }) { f ->
            val key = blendKey(listOfNotNull(me, f.profile.id))
            BlendCard(
                title = "You + ${f.firstName()}",
                line = matches[f.profile.id]?.let { "$it% match" } ?: "Mix it",
                saved = me != null && saved.any { it.key == key },
                onClick = { onOpen(listOf(f.profile.id)) },
                modifier = Modifier.animateItem(),
            ) {
                BlendCover(key, listOf(f), myPhoto, 132.dp)
            }
        }
    }
}

@Composable
private fun BlendCard(
    title: String,
    line: String,
    saved: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    cover: @Composable () -> Unit,
) {
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    Column(
        modifier
            .width(132.dp)
            .pressBounce(interaction, pressedScale = 0.95f)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick),
    ) {
        Box {
            cover()
            if (saved) {
                Box(
                    Modifier.align(Alignment.TopEnd).padding(8.dp).size(26.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.4f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(painterResource(R.drawable.library_add_check), contentDescription = "In your library", tint = Color.White, modifier = Modifier.size(15.dp))
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(title, style = BlendBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(line, style = BlendSmall.copy(fontSize = 12.sp), maxLines = 1)
    }
}

// ---- picking friends for a group Blend ----

@Composable
internal fun BlendPicker(friends: List<Friend>, onDismiss: () -> Unit, onPick: (List<String>) -> Unit) {
    val haptics = LocalHapticFeedback.current
    val picked = remember { mutableStateListOf<String>() }
    RisingSheet(onDismiss) {
        Column(Modifier.padding(horizontal = 14.dp, vertical = 6.dp)) {
            Text("Group Blend", style = BlendTitle)
            Text("Pick up to $MaxBlendFriends friends. Everyone's most played, one mix, new every day.", style = BlendSmall)
        }
        Spacer(Modifier.height(10.dp))
        Column(
            Modifier
                .fillMaxWidth()
                .heightIn(max = 380.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(BlendSurfaceHi)
                .verticalScroll(rememberScrollState())
                .padding(vertical = 6.dp),
        ) {
            friends.forEach { f ->
                val on = f.profile.id in picked
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            when {
                                on -> picked.remove(f.profile.id)
                                picked.size >= MaxBlendFriends -> {
                                    haptics.performHapticFeedback(HapticFeedbackType.Reject)
                                    TopToaster.show("$MaxBlendFriends friends max, so everyone still gets a say", iconRes = R.drawable.group)
                                }
                                else -> {
                                    haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                                    picked.add(f.profile.id)
                                }
                            }
                        }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                ) {
                    Avatar(f.profile.displayName.ifBlank { f.profile.username }, null, 40.dp, BlendSurfaceHi, userId = f.profile.id)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(f.profile.displayName.ifBlank { f.profile.username }, style = BlendBody.copy(fontWeight = FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("@${f.profile.username}", style = BlendSmall.copy(fontSize = 12.sp), maxLines = 1)
                    }
                    Box(
                        Modifier
                            .size(26.dp)
                            .clip(CircleShape)
                            .background(if (on) Color.White else Color.Transparent)
                            .border(2.dp, if (on) Color.White else BlendFaint, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (on) Icon(painterResource(R.drawable.check), contentDescription = "Picked", tint = Color.Black, modifier = Modifier.size(16.dp))
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Pill(
            when (picked.size) {
                0 -> "Pick at least one friend"
                1 -> "Blend with 1 friend"
                else -> "Blend with ${picked.size} friends"
            },
            primary = true,
            enabled = picked.isNotEmpty(),
            icon = R.drawable.ic_mix_it,
            modifier = Modifier.fillMaxWidth(),
        ) { onPick(picked.toList()) }
    }
}

// ---- the Blend ----

private sealed interface BlendLoad {
    data object Loading : BlendLoad
    data class Note(val title: String, val body: String) : BlendLoad
    data class Ready(
        val songs: List<BlendSong>,
        val match: Int,
        val artists: List<String>,
        /** first names of friends whose side isn't there yet */
        val missing: List<String>,
        val memberCount: Int,
    ) : BlendLoad
}

@Composable
internal fun BlendSheet(friends: List<Friend>, onOpenPlaylist: (String) -> Unit, onDismiss: () -> Unit) {
    if (friends.isEmpty()) {
        LaunchedEffect(Unit) { onDismiss() }
        return
    }
    val context = LocalContext.current
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val myPhoto = rememberMyPhoto()
    val me = Social.myId()
    val ids = friends.map { it.profile.id }
    val key = blendKey(listOfNotNull(me) + ids)
    val names = friends.associate { it.profile.id to it.firstName() }
    val title = blendTitle(friends)
    val saved by remember(context) { BlendStore.saved(context) }.collectAsState(initial = emptyList())
    val savedHere = saved.firstOrNull { it.key == key }
    var saving by remember { mutableStateOf(false) }
    var load by remember { mutableStateOf<BlendLoad>(BlendLoad.Loading) }

    LaunchedEffect(key) {
        load = BlendLoad.Loading
        val mine = withContext(Dispatchers.IO) { runCatching { Social.localTaste(database) }.getOrDefault(emptyList()) }
        // yours goes up as well, so their side of the Blend is just as fresh
        launch(Dispatchers.IO) { Social.uploadTaste(context, database, force = true) }
        val result = Social.tastesOf(ids)
        val tastes = result.getOrNull().orEmpty()
        val problem = result.exceptionOrNull()?.message.orEmpty()
        load = when {
            result.isFailure && ("tastes" in problem || "does not exist" in problem || "schema cache" in problem) ->
                BlendLoad.Note("Blend isn't switched on yet", "Re:Play's server needs its Blend update first: the newest part of schema.sql, run once in Supabase.")
            result.isFailure -> BlendLoad.Note("Couldn't load the mix", "Check your internet and try again.")
            mine.isEmpty() -> BlendLoad.Note("Play a few songs first", "Blend mixes what you all play most, so it needs a bit of your listening.")
            tastes.isEmpty() -> BlendLoad.Note(
                if (friends.size == 1) "${friends.first().firstName()}'s side isn't here yet" else "Nobody's side is here yet",
                "It fills in once they open the new Re:Play and play some music.",
            )
            else -> {
                val members = listOf(BlendMember(me ?: "me", "You", mine)) +
                    friends.mapNotNull { f -> tastes[f.profile.id]?.let { BlendMember(f.profile.id, f.firstName(), it) } }
                BlendLoad.Ready(
                    songs = mixBlend(members),
                    match = groupMatch(members),
                    artists = sharedArtists(members),
                    missing = friends.filter { it.profile.id !in tastes }.map { it.firstName() },
                    memberCount = members.size,
                )
            }
        }
    }

    fun play(songs: List<BlendSong>, shuffle: Boolean, start: Int = 0) {
        val connection = playerConnection ?: return
        val ordered = if (shuffle) songs.shuffled() else songs
        val items = ordered.map { b ->
            val artists = b.song.artist.split(", ").filter { it.isNotBlank() }.map { MediaMetadata.Artist(null, it) }
            MediaMetadata(b.song.id, b.song.title, artists, -1, b.song.art).toMediaItem()
        }
        if (items.isEmpty()) return
        connection.playQueue(ListQueue(title = "Blend · You + $title", items = items, startIndex = if (shuffle) 0 else start.coerceIn(0, items.lastIndex)))
        TopToaster.show("Playing your Blend with $title", iconRes = R.drawable.ic_mix_it)
        onDismiss()
    }

    RisingSheet(onDismiss) {
        val ready = load as? BlendLoad.Ready
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp)) {
            BlendCover(key, friends, myPhoto, 84.dp)
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text("You + $title", style = BlendTitle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(
                    if (ready != null) "${ready.songs.size} songs · ${ready.match}% match" else "Your Blend",
                    style = BlendSmall,
                )
                Text("Today's mix · a new one tomorrow", style = BlendSmall.copy(color = BlendFaint, fontSize = 12.sp))
            }
        }

        when (val l = load) {
            BlendLoad.Loading -> Box(Modifier.fillMaxWidth().height(180.dp), contentAlignment = Alignment.Center) {
                Text("Mixing…", style = BlendSmall)
            }
            is BlendLoad.Note -> Column(
                Modifier
                    .padding(top = 14.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(22.dp))
                    .background(BlendSurfaceHi)
                    .padding(16.dp),
            ) {
                Text(l.title, style = BlendBody.copy(fontWeight = FontWeight.SemiBold))
                Spacer(Modifier.height(4.dp))
                Text(l.body, style = BlendSmall)
            }
            is BlendLoad.Ready -> {
                if (l.artists.isNotEmpty()) {
                    Text(
                        if (l.memberCount == 2) "YOU BOTH LOVE" else "YOU ALL LOVE",
                        style = BlendMono,
                        modifier = Modifier.padding(start = 10.dp, top = 16.dp, bottom = 8.dp),
                    )
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 6.dp),
                    ) {
                        l.artists.forEach { artist ->
                            Text(
                                artist,
                                style = BlendSmall.copy(color = Color.White, fontWeight = FontWeight.SemiBold),
                                maxLines = 1,
                                modifier = Modifier.clip(CircleShape).background(blendBrush(key)).padding(horizontal = 12.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
                if (l.missing.isNotEmpty()) {
                    Text(
                        "${l.missing.joinToString(", ")} ${if (l.missing.size == 1) "isn't" else "aren't"} in today's mix yet: their side fills in once they open the new Re:Play",
                        style = BlendSmall.copy(color = BlendFaint, fontSize = 12.sp),
                        modifier = Modifier.padding(start = 10.dp, end = 10.dp, top = 10.dp),
                    )
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.padding(top = 14.dp),
                ) {
                    Pill("Play Blend", primary = true, icon = R.drawable.play, modifier = Modifier.weight(1f)) { play(l.songs, shuffle = false) }
                    RoundAction(R.drawable.shuffle, "Shuffle") { play(l.songs, shuffle = true) }
                    RoundAction(
                        icon = if (savedHere != null) R.drawable.library_add_check else R.drawable.library_add,
                        label = if (savedHere != null) "Open the saved playlist" else "Save as a playlist",
                        lit = savedHere != null,
                    ) {
                        val existing = savedHere
                        if (existing != null) {
                            onOpenPlaylist(existing.playlistId)
                        } else if (!saving && me != null) {
                            saving = true
                            scope.launch {
                                runCatching {
                                    val names = friends.map { it.firstName() }
                                    BlendStore.save(context, database, key, BlendStore.playlistName(names), l.songs)
                                }.onSuccess {
                                    haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                                    TopToaster.show("Saved to your library. It mixes itself again every day", iconRes = R.drawable.library_add_check)
                                }.onFailure {
                                    TopToaster.show("Couldn't save the Blend", iconRes = R.drawable.ic_mix_it)
                                }
                                saving = false
                            }
                        }
                    }
                }
                Spacer(Modifier.height(10.dp))
                Column(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(max = 420.dp)
                        .clip(RoundedCornerShape(22.dp))
                        .background(BlendSurfaceHi)
                        .verticalScroll(rememberScrollState())
                        .padding(vertical = 6.dp),
                ) {
                    l.songs.forEachIndexed { index, b ->
                        val (label, shared) = when {
                            b.from.size >= 2 && b.from.size == l.memberCount -> (if (l.memberCount == 2) "Both" else "Everyone") to true
                            b.from.size >= 2 -> "${b.from.size} of you" to true
                            b.from.firstOrNull() == (me ?: "me") -> "You" to false
                            else -> (names[b.from.firstOrNull()] ?: "Friend") to false
                        }
                        BlendRow(b, label, shared) { play(l.songs, shuffle = false, start = index) }
                    }
                }
            }
        }
    }
}

@Composable
private fun RoundAction(icon: Int, label: String, lit: Boolean = false, onClick: () -> Unit) {
    val haptics = LocalHapticFeedback.current
    val interaction = remember { androidx.compose.foundation.interaction.MutableInteractionSource() }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .pressBounce(interaction, pressedScale = 0.9f)
            .size(44.dp)
            .clip(CircleShape)
            .background(if (lit) BlendPurple else BlendSurfaceHi)
            .clickable(interactionSource = interaction, indication = androidx.compose.material3.ripple()) {
                haptics.performHapticFeedback(HapticFeedbackType.ContextClick)
                onClick()
            },
    ) {
        Icon(painterResource(icon), contentDescription = label, tint = Color.White, modifier = Modifier.size(20.dp))
    }
}

/** one song of a Blend, with whose taste it came from */
@Composable
private fun BlendRow(b: BlendSong, label: String, shared: Boolean, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
    ) {
        AsyncImage(
            model = b.song.art,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(44.dp).clip(RoundedCornerShape(10.dp)).background(BlendSurface),
        )
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(b.song.title, style = BlendBody.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (b.song.artist.isNotBlank()) Text(b.song.artist, style = BlendSmall.copy(fontSize = 12.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        Text(
            label,
            style = BlendSmall.copy(color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.SemiBold),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .widthIn(max = 84.dp)
                .clip(CircleShape)
                .background(if (shared) BlendPurple else Color.White.copy(alpha = 0.12f))
                .padding(horizontal = 8.dp, vertical = 3.dp),
        )
    }
}
