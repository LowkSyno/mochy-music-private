/*
 * Re:Play Act 3 profile showcase screens: the editor, the friend profile sections, the card back
 * and the profile song. Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.ui.screens.profile

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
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
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.recap.RecapSnippetPlayer
import com.mochyy.mochymusic.ui.screens.setup.onboarding.OnbTextField
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext

private val Muted = Color.White.copy(alpha = 0.6f)

private val Tile = Color.White.copy(alpha = 0.07f)
private val Label = androidx.compose.ui.text.TextStyle(
    fontSize = 11.sp,
    fontWeight = FontWeight.Bold,
    letterSpacing = 1.4.sp,
    color = Color.White.copy(alpha = 0.55f),
)

/** your numbers for achievements, read from this phone's history; null until they're read */
@Composable
internal fun rememberProfileStats(curated: Boolean): ProfileStats? {
    val database = LocalDatabase.current
    val (badge) = rememberPreference(SocialBadgeKey, "")
    val friendList by Social.friends.collectAsState()
    val stats by produceState<ProfileStats?>(null, database, badge, friendList.size, curated) {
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

private enum class ShowcasePart(val label: String, val icon: Int) {
    Favorites("Favorites", R.drawable.heart),
    Song("Profile song", R.drawable.music_note),
    Trophies("Trophies", R.drawable.crown),
    Name("Name", R.drawable.sparks),
    Bio("Bio", R.drawable.edit),
}

/** the Showcase tab in edit profile: a live preview, then one part at a time instead of one long list */
@Composable
internal fun ShowcaseEditor(name: String = "You") {
    var wire by rememberPreference(SocialShowcaseKey, "")
    val showcase = remember(wire) { Showcase.decode(wire) ?: Showcase() }
    val curated = showcase.favorites.size >= 5 && showcase.anthem != null
    val stats = rememberProfileStats(curated)
    // until the numbers are in, what you had stands: starting from zero sent friends an empty case each time this opened
    val earned = remember(stats, showcase.badges) { stats?.let(Achievements::earned) ?: showcase.badges }
    fun save(next: Showcase) {
        wire = next.copy(badges = earned).encode()
    }
    // keep the earned badges current so friends see new ones without you touching anything
    LaunchedEffect(earned) { if (earned != showcase.badges) save(showcase) }

    var part by remember { mutableStateOf(ShowcasePart.Favorites) }
    val haptics = LocalMochyHaptics.current
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        ShowcasePreview(name, showcase)
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            ShowcasePart.entries.forEach { p ->
                val on = p == part
                Row(
                    Modifier
                        .height(42.dp)
                        .clip(CircleShape)
                        .background(if (on) Color.White else Tile)
                        .clickable {
                            haptics.play(HapticCue.TICK)
                            part = p
                        }
                        .padding(horizontal = 15.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val ink = if (on) Color.Black else Color.White
                    Icon(painterResource(p.icon), contentDescription = null, tint = ink, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(7.dp))
                    Text(p.label, color = ink, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                }
            }
        }
        when (part) {
            ShowcasePart.Favorites -> FavoritesPart(showcase, ::save)
            ShowcasePart.Song -> SongPart(showcase, ::save)
            ShowcasePart.Trophies -> TrophiesPart(showcase, earned, stats ?: ProfileStats(), ::save)
            ShowcasePart.Name -> NamePart(name, showcase, earned, ::save)
            ShowcasePart.Bio -> BioPart(showcase, ::save)
        }
    }
}

/** what friends get to see, changing as you change it */
@Composable
private fun ShowcasePreview(name: String, showcase: Showcase) {
    val style = NameStyle.of(showcase.nameStyle)
    val glow = if (style == NameStyle.CLASSIC) listOf(Color(0xFF6A5CFF), Color(0xFF00B8FF)) else style.colors
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(Color(0xFF101014))
            .background(Brush.linearGradient(listOf(glow[0].copy(alpha = 0.34f), glow[1].copy(alpha = 0.1f), Color.Transparent)))
            .border(1.dp, Color.White.copy(alpha = 0.1f), RoundedCornerShape(28.dp))
            .padding(18.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("HOW FRIENDS SEE IT", style = Label.copy(fontSize = 10.sp))
        if (showcase.favorites.isNotEmpty()) {
            Box(Modifier.fillMaxWidth().height(132.dp)) { CoverFan(showcase.favorites) }
        } else Spacer(Modifier.height(14.dp))
        StyledName(name, style, fontSize = 30.sp)
        showcase.pinned.firstOrNull()?.let { Achievements.byId(it) }?.let { TitleChip(it, Modifier.padding(top = 6.dp)) }
        showcase.bio?.let { Text(it, color = Color.White.copy(alpha = 0.75f), fontSize = 13.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp)) }
        showcase.anthem?.let {
            Row(
                Modifier.padding(top = 12.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.1f)).padding(start = 5.dp, end = 13.dp, top = 5.dp, bottom = 5.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                AsyncImage(it.art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.size(26.dp).clip(CircleShape).background(Tile))
                Spacer(Modifier.width(8.dp))
                Icon(painterResource(R.drawable.music_note), contentDescription = null, tint = Color.White, modifier = Modifier.size(13.dp))
                Spacer(Modifier.width(4.dp))
                Text(it.title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        val best = showcase.badges.mapNotNull { Achievements.byId(it) }.sortedByDescending { it.tier.ordinal }.take(6)
        if (best.isNotEmpty()) Row(Modifier.padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            best.forEach { Medallion(it, true, size = 34.dp) }
        }
    }
}

@Composable
private fun PartTitle(title: String, note: String) {
    Column(Modifier.padding(start = 4.dp)) {
        Text(title, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.5).sp)
        Text(note, color = Muted, fontSize = 13.sp)
    }
}

/** ten spots in your order: tap one to move it or take it out, and pick more below */
@Composable
private fun FavoritesPart(showcase: Showcase, save: (Showcase) -> Unit) {
    val songs = showcase.favorites
    val haptics = LocalMochyHaptics.current
    var picked by remember { mutableStateOf<String?>(null) }
    val at = songs.indexOfFirst { it.id == picked }
    fun move(by: Int) {
        val to = at + by
        if (at < 0 || to !in songs.indices) return
        haptics.play(HapticCue.TICK)
        save(showcase.copy(favorites = songs.toMutableList().apply { add(to, removeAt(at)) }))
    }
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        PartTitle("Favorites", "Your top ${Showcase.MAX_FAVORITES}, number one shows the biggest")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            (0 until Showcase.MAX_FAVORITES).chunked(5).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { i -> Spot(i, songs.getOrNull(i), i == at) { picked = if (it == picked) null else it } }
                }
            }
        }
        AnimatedVisibility(at >= 0) {
            val song = songs.getOrNull(at) ?: return@AnimatedVisibility
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Tile).padding(start = 14.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f)) {
                    Text("${at + 1}. ${song.title}", color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(song.artist, color = Muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                RoundTool(R.drawable.arrow_back, "Move up", at > 0) { move(-1) }
                RoundTool(R.drawable.arrow_forward, "Move down", at < songs.lastIndex) { move(1) }
                RoundTool(R.drawable.close, "Take out", true) {
                    haptics.play(HapticCue.TICK)
                    picked = null
                    save(showcase.copy(favorites = songs - song))
                }
            }
        }
        SongPicker(chosen = { id -> songs.any { it.id == id } }) { song ->
            when {
                songs.any { it.id == song.id } -> save(showcase.copy(favorites = songs.filterNot { it.id == song.id }))
                songs.size >= Showcase.MAX_FAVORITES -> TopToaster.show("That's all ${Showcase.MAX_FAVORITES}, take one out first", iconRes = R.drawable.heart)
                else -> save(showcase.copy(favorites = songs + song))
            }
        }
    }
}

@Composable
private fun RowScope.Spot(index: Int, song: ShowcaseSong?, on: Boolean, onPick: (String) -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Box(
        Modifier
            .weight(1f)
            .aspectRatio(1f)
            .clip(shape)
            .background(Tile)
            .then(if (on) Modifier.border(2.5.dp, Color.White, shape) else Modifier)
            .clickable(enabled = song != null) { song?.let { onPick(it.id) } },
        contentAlignment = Alignment.Center,
    ) {
        if (song == null) {
            Text("${index + 1}", color = Color.White.copy(alpha = 0.25f), fontSize = 20.sp, fontWeight = FontWeight.Black)
        } else {
            AsyncImage(song.art, contentDescription = song.title, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.65f)))))
            Text("${index + 1}", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Black, modifier = Modifier.align(Alignment.BottomStart).padding(start = 7.dp, bottom = 3.dp))
        }
    }
}

@Composable
private fun RoundTool(icon: Int, label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.size(44.dp).clip(CircleShape).clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), contentDescription = label, tint = Color.White.copy(alpha = if (enabled) 1f else 0.25f), modifier = Modifier.size(19.dp)) }
}

/** your top songs as covers, or anything in your library that matches what you type */
@Composable
private fun SongPicker(chosen: (String) -> Boolean, onPick: (ShowcaseSong) -> Unit) {
    val database = LocalDatabase.current
    val haptics = LocalMochyHaptics.current
    var query by remember { mutableStateOf("") }
    val found by produceState<List<ShowcaseSong>?>(null, database, query.trim()) {
        val text = query.trim()
        if (text.isNotEmpty()) delay(200)
        value = withContext(Dispatchers.IO) {
            runCatching {
                (if (text.isEmpty()) database.mostPlayedSongs(fromTimeStamp = 0L, limit = 30) else database.searchSongs(text, 30)).first().map {
                    ShowcaseSong(it.id, it.title, it.artists.joinToString(", ") { a -> a.name }, it.thumbnailUrl)
                }
            }.getOrDefault(emptyList())
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        OnbTextField(value = query, onValueChange = { query = it }, placeholder = "Search your library")
        Text(if (query.isBlank()) "YOUR TOP SONGS" else "IN YOUR LIBRARY", style = Label, modifier = Modifier.padding(start = 4.dp))
        val songs = found ?: return@Column
        if (songs.isEmpty()) Text(if (query.isBlank()) "Play some songs first and they'll show up here" else "Nothing in your library matches that", color = Muted, fontSize = 14.sp, modifier = Modifier.padding(start = 4.dp))
        songs.chunked(3).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                row.forEach { song ->
                    val on = chosen(song.id)
                    val press = remember { MutableInteractionSource() }
                    Column(
                        Modifier.weight(1f).pressBounce(press, pressedScale = 0.95f).selectable(on, interactionSource = press, indication = RemoteFocus) {
                            haptics.play(if (on) HapticCue.TICK else HapticCue.CONFIRM)
                            onPick(song)
                        },
                    ) {
                        val shape = RoundedCornerShape(18.dp)
                        Box(Modifier.fillMaxWidth().aspectRatio(1f).clip(shape).background(Tile).then(if (on) Modifier.border(2.5.dp, Color.White, shape) else Modifier)) {
                            AsyncImage(song.art, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize().alpha(if (on) 0.55f else 1f))
                            if (on) Box(Modifier.align(Alignment.Center).size(34.dp).clip(CircleShape).background(Color.White), contentAlignment = Alignment.Center) {
                                Icon(painterResource(R.drawable.check), contentDescription = null, tint = Color.Black, modifier = Modifier.size(19.dp))
                            }
                        }
                        Text(song.title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp, start = 2.dp))
                        Text(song.artist, color = Muted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 2.dp))
                    }
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun SongPart(showcase: Showcase, save: (Showcase) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        PartTitle("Profile song", "Plays a short clip when friends open your profile")
        val anthem = showcase.anthem
        if (anthem != null) {
            AnthemClip(anthem, showcase.anthemStart, showcase.anthemLength, "${anthem.id}${showcase.anthemStart}/${showcase.anthemLength}", autoPlay = false, note = "Tap to hear the clip")
            var start by remember(anthem.id, showcase.anthemStart) { mutableIntStateOf(showcase.anthemStart) }
            ClipRuler(start, showcase.anthemLength, max = 240, onMove = { start = it }, onDone = { if (start != showcase.anthemStart) save(showcase.copy(anthemStart = start)) })
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState())) {
                listOf(10, 15, 20, 30).forEach { len ->
                    Chip("${len}s", showcase.anthemLength == len) { save(showcase.copy(anthemLength = len)) }
                }
                Chip("Take it off", false) { save(showcase.copy(anthem = null)) }
            }
        }
        SongPicker(chosen = { it == anthem?.id }) { song -> if (song.id != anthem?.id) save(showcase.copy(anthem = song)) }
    }
}

@Composable
private fun TrophiesPart(showcase: Showcase, earned: List<String>, stats: ProfileStats, save: (Showcase) -> Unit) {
    val haptics = LocalMochyHaptics.current
    val title = showcase.pinned.firstOrNull()
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        PartTitle("Trophies", "${earned.size} of ${Achievements.all.size} earned. Wear one as the title under your name")
        TrophyCase(earned.toSet(), stats, start = title) { a ->
            val on = a.id == title
            Chip(if (on) "Wearing it" else "Wear as title", on) {
                haptics.play(HapticCue.CONFIRM)
                save(showcase.copy(pinned = if (on) emptyList() else listOf(a.id)))
            }
        }
    }
}

/** your own name in every style, two to a row */
@Composable
private fun NamePart(name: String, showcase: Showcase, earned: List<String>, save: (Showcase) -> Unit) {
    val haptics = LocalMochyHaptics.current
    val picked = NameStyle.of(showcase.nameStyle)
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        PartTitle("Name style", "Each one comes with a trophy")
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            NameStyle.entries.chunked(2).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { style ->
                        val open = style.unlocked(earned)
                        val on = style == picked
                        val shape = RoundedCornerShape(20.dp)
                        Column(
                            Modifier
                                .weight(1f)
                                .height(98.dp)
                                .clip(shape)
                                .background(Tile)
                                .then(if (on) Modifier.border(2.dp, Color.White, shape) else Modifier)
                                .selectable(on, enabled = open) {
                                    haptics.play(HapticCue.CONFIRM)
                                    save(showcase.copy(nameStyle = style.name))
                                }
                                .padding(13.dp),
                        ) {
                            StyledName(name, style, fontSize = 21.sp, modifier = Modifier.alpha(if (open) 1f else 0.4f))
                            Spacer(Modifier.weight(1f))
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (!open || on) {
                                    Icon(painterResource(if (on) R.drawable.check else R.drawable.lock), contentDescription = null, tint = if (on) Color.White else Muted, modifier = Modifier.size(13.dp))
                                    Spacer(Modifier.width(5.dp))
                                }
                                Text(
                                    if (open) style.label else style.unlock?.let { Achievements.byId(it) }?.how ?: style.label,
                                    color = if (open) Color.White else Muted, fontSize = 12.sp, lineHeight = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun BioPart(showcase: Showcase, save: (Showcase) -> Unit) {
    var bio by remember { mutableStateOf(showcase.bio.orEmpty()) }
    val now by rememberUpdatedState(showcase)
    val keep by rememberUpdatedState(save)
    fun store() {
        if (bio.trim() != now.bio.orEmpty()) keep(now.copy(bio = bio))
    }
    LaunchedEffect(bio) {
        delay(800)
        store()
    }
    // leaving before the wait is over still keeps what you typed
    DisposableEffect(Unit) { onDispose { store() } }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        PartTitle("Bio", "A line under your name")
        OnbTextField(value = bio, onValueChange = { bio = it.take(120) }, placeholder = "A line about you")
        Text("${bio.length}/120", color = Muted, fontSize = 12.sp, modifier = Modifier.padding(start = 4.dp))
    }
}

@Composable
private fun Chip(text: String, on: Boolean, onClick: () -> Unit) {
    Text(
        text,
        color = if (on) Color.Black else Color.White,
        fontSize = 13.sp,
        fontWeight = FontWeight.Bold,
        maxLines = 1,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (on) Color.White else Color.White.copy(alpha = 0.12f))
            .clickable(onClick = onClick)
            .padding(horizontal = 15.dp, vertical = 9.dp),
    )
}

// ---- the friend profile --------------------------------------------------------------------------------------------

/** favorites and trophies on a friend's profile */
@Composable
internal fun ShowcaseSections(showcase: Showcase, owner: String, onPlay: (List<ShowcaseSong>, Int) -> Unit) {
    val songs = showcase.favorites
    if (songs.isNotEmpty()) {
        Row(Modifier.fillMaxWidth().padding(start = 10.dp, top = 24.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("$owner's favorites", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.5).sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(if (songs.size == 1) "The one song" else "${songs.size} songs, in order", color = Muted, fontSize = 13.sp)
            }
            Spacer(Modifier.width(10.dp))
            Chip("Play all", true) { onPlay(songs, 0) }
        }
        FavoritesWall(songs) { onPlay(songs, it) }
    }
    val earned = showcase.badges.filter { Achievements.byId(it) != null }.toSet()
    if (earned.isNotEmpty()) {
        Column(Modifier.padding(start = 10.dp, top = 24.dp, bottom = 12.dp)) {
            Text("$owner's trophies", color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Black, letterSpacing = (-0.5).sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text("${earned.size} of ${Achievements.all.size} earned", color = Muted, fontSize = 13.sp)
        }
        TrophyCase(earned, stats = null, start = showcase.pinned.firstOrNull())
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

/** the clip on its record: tap to stop it or to hear it again */
@Composable
private fun AnthemClip(song: ShowcaseSong, startS: Int, lengthS: Int, key: String, autoPlay: Boolean, note: String = "Profile song") {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val songSource = remember(playerConnection) { playerConnection?.service?.shareDataSourceFactory() }
    val clip = remember(key) { RecapSnippetPlayer(context, scope, database, songSource) }
    var playing by remember(key) { mutableStateOf(autoPlay) }
    val progress = remember(key) { mutableFloatStateOf(0f) }
    DisposableEffect(clip) { onDispose { clip.release() } }
    DisposableEffect(playerConnection, key, playing) {
        val player = playerConnection?.player
        val wasPlaying = playing && player?.isPlaying == true
        if (playing) player?.pause()
        onDispose { if (wasPlaying) player.play() }
    }
    LaunchedEffect(key, playing) {
        progress.floatValue = 0f
        if (!playing) {
            clip.stop()
            return@LaunchedEffect
        }
        clip.play(song.id, startMs = startS * 1000L, fadeInMs = 900L)
        repeat(100) {
            delay(lengthS * 10L)
            progress.floatValue = (it + 1) / 100f
        }
        clip.stop(fadeOutMs = 1200L)
        delay(1200L)
        playing = false
    }
    RecordCard(song, note, playing, { progress.floatValue }, { playing = !playing }, Modifier.padding(top = if (autoPlay) 12.dp else 0.dp))
}
