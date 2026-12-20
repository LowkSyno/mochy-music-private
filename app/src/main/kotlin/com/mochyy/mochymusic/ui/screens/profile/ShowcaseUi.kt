/*
 * Re:Play Act 3 profile showcase screens: the editor, the friend profile sections, the card back
 * and the profile song. Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.social.Achievements
import com.mochyy.mochymusic.social.Medallion
import com.mochyy.mochymusic.social.NameStyle
import com.mochyy.mochymusic.social.ProfileStats
import com.mochyy.mochymusic.social.Showcase
import com.mochyy.mochymusic.social.ShowcaseSong
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.social.SocialBadgeKey
import com.mochyy.mochymusic.social.SocialShowcaseKey
import com.mochyy.mochymusic.social.StyledName
import com.mochyy.mochymusic.ui.screens.recap.RecapSnippetPlayer
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbTextField
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext

private val Muted = Color.White.copy(alpha = 0.6f)

private fun Modifier.graphicsLayerAlpha(a: Float) = this.alpha(a)
private val Tile = Color.White.copy(alpha = 0.07f)
private val Label = androidx.compose.ui.text.TextStyle(
    fontSize = 11.sp,
    fontWeight = FontWeight.Bold,
    letterSpacing = 1.4.sp,
    color = Color.White.copy(alpha = 0.55f),
)

/** your numbers for achievements, read from this phone's history */
@Composable
internal fun rememberProfileStats(curated: Boolean): ProfileStats {
    val database = LocalDatabase.current
    val (badge) = rememberPreference(SocialBadgeKey, "")
    val friendList by Social.friends.collectAsState()
    val stats by produceState(ProfileStats(), database, badge, friendList.size, curated) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val now = System.currentTimeMillis()
                ProfileStats(
                    minutes = database.totalListeningTimeMs().first() / 60_000L,
                    songs = database.getUniqueSongCountInRange(0L, now).first(),
                    artists = database.getUniqueArtistCountInRange(0L, now).first(),
                    liked = database.likedSongsCount().first(),
                    friends = friendList.size,
                    owner = badge == "owner",
                    curated = curated,
                )
            }.getOrDefault(ProfileStats(friends = friendList.size, owner = badge == "owner", curated = curated))
        }
    }
    return stats
}


/** the small chip under a name: the achievement someone picked as their title */
@Composable
internal fun TitleChip(achievement: com.mochyy.mochymusic.social.Achievement, modifier: Modifier = Modifier) {
    val c = achievement.tier.colors
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .clip(CircleShape)
            .background(c[1].copy(alpha = 0.18f))
            .border(1.dp, c[1].copy(alpha = 0.4f), CircleShape)
            .padding(start = 4.dp, end = 10.dp, top = 3.dp, bottom = 3.dp),
    ) {
        Medallion(achievement, true, size = 16.dp)
        Spacer(Modifier.width(5.dp))
        Text(achievement.title.uppercase(), color = c[0], fontSize = 10.sp, fontWeight = FontWeight.Black, letterSpacing = 1.1.sp)
    }
}

// ---- the editor tab ------------------------------------------------------------------------------------------------

/** the Showcase tab in edit profile: badges, name style, profile song, favorites and a bio */
@Composable
internal fun ShowcaseEditor() {
    val database = LocalDatabase.current
    var wire by rememberPreference(SocialShowcaseKey, "")
    val showcase = remember(wire) { Showcase.decode(wire) ?: Showcase() }
    val curated = showcase.favorites.size >= 5 && showcase.anthem != null
    val stats = rememberProfileStats(curated)
    val earned = remember(stats) { Achievements.earned(stats) }
    fun save(next: Showcase) {
        wire = next.copy(badges = earned).encode()
    }
    // keep the earned badges current so friends see new ones without you touching anything
    LaunchedEffect(earned) { if (earned != showcase.badges) save(showcase) }

    val top by produceState(emptyList<ShowcaseSong>(), database) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                database.mostPlayedSongs(fromTimeStamp = 0L, limit = 40).first().map {
                    ShowcaseSong(it.id, it.title, it.artists.joinToString(", ") { a -> a.name }, it.thumbnailUrl)
                }
            }.getOrDefault(emptyList())
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        // achievements
        Column {
            Text("ACHIEVEMENTS · ${earned.size}/${Achievements.all.size}", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            AchievementGrid(earned.toSet(), stats)
        }

        // title
        Column {
            Text("TITLE", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 4.dp))
            Text("Shows under your name. Pick any achievement you've earned", color = Muted, fontSize = 13.sp, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(rememberScrollState())) {
                Chip("None", showcase.pinned.isEmpty()) { save(showcase.copy(pinned = emptyList())) }
                earned.mapNotNull { Achievements.byId(it) }.forEach { a ->
                    val on = showcase.pinned.firstOrNull() == a.id
                    Box(Modifier.clip(CircleShape).clickable { save(showcase.copy(pinned = listOf(a.id))) }.graphicsLayerAlpha(if (on) 1f else 0.55f)) {
                        TitleChip(a)
                    }
                }
            }
        }

        // name style
        Column {
            Text("NAME STYLE", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            val picked = NameStyle.of(showcase.nameStyle)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                NameStyle.entries.forEach { style ->
                    val open = style.unlocked(earned)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(Tile)
                            .then(if (style == picked) Modifier.border(1.5.dp, Color.White.copy(alpha = 0.7f), RoundedCornerShape(16.dp)) else Modifier)
                            .clickable(enabled = open) { save(showcase.copy(nameStyle = style.name)) }
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                    ) {
                        Column(Modifier.weight(1f)) {
                            StyledName(style.label, if (open) style else NameStyle.CLASSIC, fontSize = 20.sp)
                            if (!open) {
                                val need = style.unlock?.let { Achievements.byId(it) }
                                Text("Unlock: ${need?.how ?: "?"}", color = Muted, fontSize = 12.sp)
                            }
                        }
                        Icon(
                            painterResource(if (!open) R.drawable.lock else if (style == picked) R.drawable.check else R.drawable.add),
                            contentDescription = null,
                            tint = if (open) Color.White else Muted,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            }
        }

        // profile song
        Column {
            Text("PROFILE SONG", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 4.dp))
            Text("Plays a short clip when friends open your profile", color = Muted, fontSize = 13.sp, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            val anthem = showcase.anthem
            if (anthem != null) {
                SongRow(anthem, trailing = R.drawable.close) { save(showcase.copy(anthem = null)) }
                Spacer(Modifier.height(10.dp))
                var start by remember(anthem.id) { mutableFloatStateOf(showcase.anthemStart.toFloat()) }
                Text("Starts at ${start.toInt() / 60}:${(start.toInt() % 60).toString().padStart(2, '0')}", color = Color.White, fontSize = 13.sp, modifier = Modifier.padding(start = 4.dp))
                Slider(
                    value = start,
                    onValueChange = { start = it },
                    onValueChangeFinished = { save(showcase.copy(anthemStart = start.toInt())) },
                    valueRange = 0f..240f,
                    colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = Color.White, inactiveTrackColor = Color.White.copy(alpha = 0.2f)),
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(10, 15, 20, 30).forEach { len ->
                        Chip("${len}s", showcase.anthemLength == len) { save(showcase.copy(anthemLength = len)) }
                    }
                }
                Spacer(Modifier.height(10.dp))
                AnthemPreview(showcase)
            } else {
                Text("Pick one from your top songs below 👇", color = Muted, fontSize = 13.sp, modifier = Modifier.padding(start = 4.dp))
            }
        }

        // favorites
        Column {
            Text("FAVORITES · ${showcase.favorites.size}/${Showcase.MAX_FAVORITES}", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                showcase.favorites.forEach { song ->
                    SongRow(song, trailing = R.drawable.close) { save(showcase.copy(favorites = showcase.favorites - song)) }
                }
            }
        }

        // bio
        Column {
            Text("BIO", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            var bio by remember { mutableStateOf(showcase.bio.orEmpty()) }
            LaunchedEffect(bio) {
                delay(800)
                if (bio.trim() != showcase.bio.orEmpty()) save(showcase.copy(bio = bio))
            }
            OnbTextField(value = bio, onValueChange = { bio = it.take(120) }, placeholder = "A line about you")
        }

        // picker
        if (top.isNotEmpty()) Column {
            Text("YOUR TOP SONGS", style = Label, modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                top.forEach { song ->
                    val isFav = showcase.favorites.any { it.id == song.id }
                    val isAnthem = showcase.anthem?.id == song.id
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.weight(1f)) {
                            SongRow(song, trailing = if (isFav) R.drawable.check else R.drawable.add) {
                                val next = if (isFav) showcase.favorites.filterNot { it.id == song.id }
                                else (showcase.favorites + song).take(Showcase.MAX_FAVORITES)
                                save(showcase.copy(favorites = next))
                            }
                        }
                        Spacer(Modifier.width(6.dp))
                        Box(
                            Modifier
                                .size(40.dp)
                                .clip(CircleShape)
                                .background(if (isAnthem) Color.White else Tile)
                                .clickable { save(showcase.copy(anthem = song)) },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(painterResource(R.drawable.music_note), contentDescription = "Set as profile song", tint = if (isAnthem) Color.Black else Color.White, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Chip(text: String, on: Boolean, onClick: () -> Unit) {
    Text(
        text,
        color = if (on) Color.Black else Color.White,
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (on) Color.White else Tile)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 7.dp),
    )
}

@Composable
private fun SongRow(song: ShowcaseSong, trailing: Int? = null, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Tile)
            .clickable(onClick = onClick)
            .padding(8.dp),
    ) {
        AsyncImage(
            model = song.art,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.size(42.dp).clip(RoundedCornerShape(9.dp)).background(Tile),
        )
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(song.title, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (song.artist.isNotBlank()) Text(song.artist, color = Muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (trailing != null) Icon(painterResource(trailing), contentDescription = null, tint = Color.White, modifier = Modifier.padding(horizontal = 6.dp).size(18.dp))
    }
}

/** every achievement as a medal, earned ones shining, the rest locked with a progress bar */
@Composable
internal fun AchievementGrid(earned: Set<String>, stats: ProfileStats?, only: List<String>? = null) {
    val list = only?.mapNotNull { Achievements.byId(it) } ?: Achievements.all
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        list.chunked(4).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                row.forEach { a ->
                    val got = a.id in earned
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                        Medallion(a, got, size = 58.dp)
                        Text(a.title, color = if (got) Color.White else Muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
                        if (!got && stats != null) {
                            Box(Modifier.padding(top = 4.dp).width(44.dp).height(3.dp).clip(CircleShape).background(Tile)) {
                                Box(Modifier.fillMaxWidth(a.progress(stats)).height(3.dp).background(a.tier.colors[1]))
                            }
                        } else {
                            Text(a.tier.label, color = a.tier.colors[1], fontSize = 10.sp)
                        }
                    }
                }
                repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

// ---- the friend profile --------------------------------------------------------------------------------------------

/** favorites and badges on a friend's profile */
@Composable
internal fun ShowcaseSections(showcase: Showcase, owner: String, onPlay: (List<ShowcaseSong>, Int) -> Unit) {
    if (showcase.badges.isNotEmpty()) {
        Text("${owner.uppercase()}'S ACHIEVEMENTS", style = Label, modifier = Modifier.padding(start = 14.dp, top = 18.dp, bottom = 10.dp))
        Box(Modifier.padding(horizontal = 8.dp)) { AchievementGrid(showcase.badges.toSet(), null, only = showcase.badges) }
    }
    if (showcase.favorites.isNotEmpty()) {
        Text("${owner.uppercase()}'S FAVORITES", style = Label, modifier = Modifier.padding(start = 14.dp, top = 18.dp, bottom = 10.dp))
        Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(horizontal = 6.dp)) {
            showcase.favorites.forEachIndexed { i, song ->
                SongRow(song, trailing = R.drawable.play) { onPlay(showcase.favorites, i) }
            }
        }
    }
}

/** the back of a friend's id card: their top badges and bio */
@Composable
internal fun ShowcaseCardBack(showcase: Showcase?, first: String) {
    Box(
        Modifier
            .fillMaxSize()
            .clip(RoundedCornerShape(22.dp))
            .background(androidx.compose.ui.graphics.Brush.linearGradient(listOf(Color(0xFF22222C), Color(0xFF0E0E14)))),
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(18.dp)) {
            val badges = showcase?.badges.orEmpty().mapNotNull { Achievements.byId(it) }.sortedByDescending { it.tier.ordinal }.take(4)
            if (badges.isEmpty()) {
                Text("$first hasn't earned badges yet", color = Muted, fontSize = 14.sp)
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                    badges.forEach { Medallion(it, true, size = 52.dp) }
                }
            }
            showcase?.bio?.let {
                Text(it, color = Color.White, fontSize = 13.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 14.dp), maxLines = 3)
            }
            Text("Tap to flip back", color = Muted, fontSize = 11.sp, modifier = Modifier.padding(top = 12.dp))
        }
    }
}

/** plays the profile song clip once when the profile opens; the main player rests and picks up after */
@Composable
internal fun AnthemPlayer(showcase: Showcase?, key: String) {
    val anthem = showcase?.anthem ?: return
    AnthemClip(anthem, showcase.anthemStart, showcase.anthemLength, key, autoPlay = true)
}

@Composable
private fun AnthemPreview(showcase: Showcase) {
    val anthem = showcase.anthem ?: return
    var playing by remember { mutableStateOf(false) }
    if (playing) {
        AnthemClip(anthem, showcase.anthemStart, showcase.anthemLength, "${anthem.id}${showcase.anthemStart}${showcase.anthemLength}", autoPlay = true, onDone = { playing = false })
    } else {
        Chip("Preview clip", false) { playing = true }
    }
}

@Composable
private fun AnthemClip(song: ShowcaseSong, startS: Int, lengthS: Int, key: String, autoPlay: Boolean, onDone: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val songSource = remember(playerConnection) { playerConnection?.service?.shareDataSourceFactory() }
    val clip = remember(key) { RecapSnippetPlayer(context, scope, database, songSource) }
    var muted by remember(key) { mutableStateOf(!autoPlay) }
    var done by remember(key) { mutableStateOf(false) }
    DisposableEffect(clip) { onDispose { clip.release() } }
    DisposableEffect(playerConnection, key, muted, done) {
        val player = playerConnection?.player
        val wasPlaying = !muted && !done && player?.isPlaying == true
        if (!muted && !done) player?.pause()
        onDispose { if (wasPlaying) player.play() }
    }
    LaunchedEffect(key, muted) {
        if (muted || done) {
            clip.stop()
            return@LaunchedEffect
        }
        clip.play(song.id, startMs = startS * 1000L, fadeInMs = 900L)
        delay(lengthS * 1000L)
        clip.stop(fadeOutMs = 1200L)
        delay(1200L)
        done = true
        onDone()
    }
    if (done) return
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .padding(top = 10.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.1f))
            .clickable { muted = !muted }
            .padding(start = 6.dp, end = 14.dp, top = 6.dp, bottom = 6.dp),
    ) {
        AsyncImage(model = song.art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(28.dp).clip(CircleShape))
        Spacer(Modifier.width(8.dp))
        Text("♪ ${song.title}", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
        Spacer(Modifier.width(8.dp))
        Icon(painterResource(if (muted) R.drawable.volume_off else R.drawable.volume_up), contentDescription = if (muted) "Play" else "Mute", tint = Color.White, modifier = Modifier.size(18.dp))
    }
}
