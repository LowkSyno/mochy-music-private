// HomeHot.kt
// home's glow-up, the same as the iphone's: your numbers under the greeting, What's hot (built from what you play), a little
// grid of things to do, and your artists in a lit-up row. what goes in What's hot is worked out in viewmodels/WhatsHot.kt
package com.mochyy.mochymusic.ui.screens

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.ColorUtils
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.ui.component.Bone
import com.mochyy.mochymusic.ui.component.BonesHost
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.HomeContentInset
import com.mochyy.mochymusic.ui.component.HomeSectionTitle
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.PlayingIndicator
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.Paper
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.HomeLikes
import com.mochyy.mochymusic.viewmodels.HomePulseNumbers
import com.mochyy.mochymusic.viewmodels.HotPick
import com.mochyy.mochymusic.viewmodels.HotShelf
import com.mochyy.mochymusic.viewmodels.HotStar
import kotlin.math.abs

internal val FlameColors = listOf(Color(0xFFFF4545), Color(0xFFFF9933))

/** a cover's own colour turned up until it reads as light on a dark card; the theme colour is pushed dark to sit behind things */
internal fun Color.asLight(): Color {
    val hsl = FloatArray(3)
    ColorUtils.colorToHSL(toArgb(), hsl)
    hsl[2] = hsl[2].coerceAtLeast(0.72f)
    return Color(ColorUtils.HSLToColor(hsl))
}

/** cards in a sideways row lean and shrink a little as they leave the screen */
internal fun Modifier.leansAway(state: LazyListState, index: Int): Modifier = graphicsLayer {
    val info = state.layoutInfo
    val card = info.visibleItemsInfo.firstOrNull { it.index == index } ?: return@graphicsLayer
    if (card.size == 0) return@graphicsLayer
    val before = (info.viewportStartOffset - card.offset).coerceAtLeast(0)
    val after = (card.offset + card.size - info.viewportEndOffset).coerceAtLeast(0)
    val gone = ((after - before).toFloat() / card.size).coerceIn(-1f, 1f)
    scaleX = 1f - abs(gone) * 0.1f
    scaleY = scaleX
    rotationY = gone * -14f
    cameraDistance = 14f * density
    alpha = 1f - abs(gone) * 0.3f
}

// MARK: your numbers

/** small pills under the greeting: how long you listened this week, songs this month, who's on repeat */
@Composable
internal fun HomePulse(numbers: HomePulseNumbers?, onRepeat: String?) {
    val now = numbers ?: return
    if (now.minutes <= 0 && now.songs <= 0) return
    Row(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = HomeContentInset)
            .padding(bottom = 16.dp),
    ) {
        if (now.minutes > 0) {
            PulsePill(
                icon = R.drawable.headset_applemusic,
                value = if (now.minutes >= 120) "${now.minutes / 60}h ${now.minutes % 60}m" else "${now.minutes} min",
                label = "this week",
                up = now.lastWeek in 1 until now.minutes,
            )
        }
        if (now.songs > 0) PulsePill(R.drawable.music_note, "${now.songs}", if (now.songs == 1) "song this month" else "songs this month")
        if (onRepeat != null) PulsePill(R.drawable.star, onRepeat, "on repeat")
    }
}

@Composable
private fun PulsePill(icon: Int, value: String, label: String, up: Boolean = false) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .clip(CircleShape)
            .background(Ink.copy(alpha = 0.07f))
            .border(1.dp, Ink.copy(alpha = 0.1f), CircleShape)
            .padding(horizontal = 12.dp, vertical = 7.dp)
            .semantics(mergeDescendants = true) {},
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = Ink.copy(alpha = 0.55f), modifier = Modifier.size(13.dp))
        Text(value, color = Ink, fontFamily = InterFontFamily, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1)
        Text(label, color = Ink.copy(alpha = 0.55f), fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 13.sp, maxLines = 1)
        if (up) {
            Icon(painterResource(R.drawable.trending_up), contentDescription = "more than last week", tint = Color(0xFF34C759), modifier = Modifier.size(15.dp))
        }
    }
}

// MARK: what's hot

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun WhatsHotSection(
    shelf: HotShelf?,
    currentId: () -> String?,
    isPlaying: () -> Boolean,
    onPlay: (SongItem) -> Unit,
    onPlayAll: (List<SongItem>) -> Unit,
    onToggle: () -> Unit,
    onMenu: (SongItem) -> Unit,
) {
    val picks = shelf?.picks.orEmpty()
    val haptics = LocalMochyHaptics.current
    Column(Modifier.padding(top = 8.dp, bottom = 26.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset).padding(bottom = 14.dp),
        ) {
            Icon(
                painterResource(R.drawable.flame),
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier
                    .drawBehind {
                        drawCircle(Brush.radialGradient(listOf(FlameColors[1].copy(alpha = 0.4f), Color.Transparent), radius = size.width), radius = size.width)
                    }
                    .size(30.dp)
                    // painted top to bottom, and only where the flame is
                    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                    .drawWithContent {
                        drawContent()
                        drawRect(Brush.verticalGradient(FlameColors), blendMode = BlendMode.SrcIn)
                    },
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    stringResource(R.string.home_whats_hot),
                    color = Ink,
                    fontFamily = InterFontFamily,
                    fontWeight = FontWeight.Black,
                    fontSize = 24.sp,
                    letterSpacing = (-0.9).sp,
                    maxLines = 1,
                )
                Text(
                    if (shelf?.personal != false) "Around the artists you play" else "Today's charts, until it knows your taste",
                    color = Ink.copy(alpha = 0.55f),
                    fontFamily = InterFontFamily,
                    fontWeight = FontWeight.Medium,
                    fontSize = 13.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (picks.isNotEmpty()) {
                val press = remember { MutableInteractionSource() }
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .padding(start = 8.dp)
                        .pressBounce(press)
                        .size(46.dp)
                        .clip(CircleShape)
                        .background(Ink)
                        .clickable(interactionSource = press, indication = null) {
                            haptics.play(HapticCue.PLAY)
                            onPlayAll(picks.map { it.song })
                        },
                ) {
                    Icon(painterResource(R.drawable.play_applemusic), contentDescription = "Play everything that's hot", tint = Paper, modifier = Modifier.size(26.dp))
                }
            }
        }
        if (picks.isEmpty()) {
            BonesHost {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier.horizontalScroll(rememberScrollState(), enabled = false).padding(start = HomeContentInset - 4.dp),
                ) {
                    repeat(2) { Bone(HotWidth, HotHeight, shape = HotShape) }
                }
            }
            return@Column
        }
        val state = rememberLazyListState()
        val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
        LazyRow(
            state = state,
            flingBehavior = rememberSnapFlingBehavior(state, SnapPosition.Start),
            contentPadding = PaddingValues(horizontal = HomeContentInset - 4.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            itemsIndexed(picks, key = { _, pick -> pick.song.id }, contentType = { _, _ -> "hot" }) { index, pick ->
                val current = currentId() == pick.song.id
                HotCard(
                    rank = index + 1,
                    pick = pick,
                    current = current,
                    isPlaying = isPlaying,
                    onClick = {
                        haptics.play(HapticCue.TAP)
                        if (current) onToggle() else onPlay(pick.song)
                    },
                    onLongClick = { onMenu(pick.song) },
                    modifier = if (smooth) Modifier else Modifier.leansAway(state, index),
                )
            }
        }
    }
}

private val HotWidth = 236.dp
private val HotHeight = 306.dp
private val HotShape = RoundedCornerShape(30.dp)

private val HotScrim = Brush.verticalGradient(
    0f to Color.Black.copy(alpha = 0.35f),
    0.3f to Color.Transparent,
    0.55f to Color.Black.copy(alpha = 0.35f),
    1f to Color.Black.copy(alpha = 0.9f),
)

/** one hot song: the cover filling the card, its place as a huge number, and why it's there */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun HotCard(
    rank: Int,
    pick: HotPick,
    current: Boolean,
    isPlaying: () -> Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val song = pick.song
    val cover by rememberCoverThemeColor(song.thumbnail.resize(240, 240))
    val tint by animateColorAsState(cover?.asLight() ?: Color(0xFFB4B4B4), tween(400), label = "hotTint")
    val press = remember { MutableInteractionSource() }
    val artist = song.artists.joinToString(", ") { it.name }
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.96f)
            .size(HotWidth, HotHeight)
            .clip(HotShape)
            .background(Color(0xFF1C1C1E))
            .combinedClickable(interactionSource = press, indication = null, onLongClick = onLongClick, onClick = onClick)
            .clearAndSetSemantics { contentDescription = "Number $rank: ${song.title} by $artist. ${pick.why}" },
    ) {
        AsyncImage(
            model = song.thumbnail.resize(720, 720),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize(),
        )
        Box(
            Modifier
                .fillMaxSize()
                .drawBehind {
                    drawRect(HotScrim)
                    drawRect(
                        Brush.verticalGradient(listOf(Color.Transparent, tint.copy(alpha = 0.22f)), startY = size.height * 0.5f),
                        blendMode = BlendMode.Plus,
                    )
                }
                .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.35f), Color.White.copy(alpha = 0.04f))), HotShape),
        )
        Column(Modifier.fillMaxSize().padding(16.dp)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp),
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color.Black.copy(alpha = 0.55f))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), CircleShape)
                    .padding(horizontal = 10.dp, vertical = 6.dp),
            ) {
                Icon(
                    painterResource(
                        when (pick.kind) {
                            HotPick.Kind.Fresh -> R.drawable.sparks
                            HotPick.Kind.Chart -> R.drawable.trending_up
                            HotPick.Kind.Top -> R.drawable.ic_np_star_filled
                        },
                    ),
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(13.dp),
                )
                Text(
                    pick.why,
                    color = Color.White,
                    fontFamily = InterFontFamily,
                    fontWeight = FontWeight.Bold,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.weight(1f))
            Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.fillMaxWidth()) {
                // sized in dp: a big system font shouldn't push the number out of the card
                val numberSize = with(LocalDensity.current) { 84.dp.toSp() }
                Text(
                    "$rank",
                    style = TextStyle(
                        brush = Brush.verticalGradient(listOf(Color.White, tint)),
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.Black,
                        fontSize = numberSize,
                        lineHeight = numberSize,
                        letterSpacing = with(LocalDensity.current) { (-7).dp.toSp() },
                        shadow = Shadow(Color.Black.copy(alpha = 0.35f), Offset(0f, 8f), 22f),
                    ),
                    maxLines = 1,
                    softWrap = false,
                    modifier = Modifier.weight(1f),
                )
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.padding(bottom = 14.dp).size(42.dp).clip(CircleShape).background(Color.White),
                ) {
                    if (current && isPlaying()) {
                        PlayingIndicator(color = Color.Black, modifier = Modifier.height(16.dp), bars = 4)
                    } else {
                        Icon(painterResource(R.drawable.play_applemusic), contentDescription = null, tint = Color.Black, modifier = Modifier.size(24.dp))
                    }
                }
            }
            Text(
                song.title,
                color = Color.White,
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.ExtraBold,
                fontSize = 18.sp,
                letterSpacing = (-0.5).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                artist,
                color = Color.White.copy(alpha = 0.75f),
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.Medium,
                fontSize = 13.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

// MARK: your artists

/** the artists you play most, each in a ring; it's lit when they have something new out */
@Composable
internal fun HomeArtistsRow(stars: List<HotStar>, onOpen: (ArtistItem) -> Unit) {
    Column {
        HomeSectionTitle(title = stringResource(R.string.home_your_artists))
        LazyRow(
            contentPadding = PaddingValues(horizontal = HomeContentInset - 6.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            items(stars, key = { it.artist.id }) { star ->
                val press = remember { MutableInteractionSource() }
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier
                        .pressBounce(press, pressedScale = 0.94f)
                        .width(98.dp)
                        .clickable(interactionSource = press, indication = null) { onOpen(star.artist) },
                ) {
                    AsyncImage(
                        model = star.artist.thumbnail?.resize(240, 240),
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(94.dp)
                            .then(
                                if (star.fresh) Modifier.border(2.5.dp, Brush.linearGradient(FlameColors), CircleShape)
                                else Modifier.border(1.5.dp, Ink.copy(alpha = 0.12f), CircleShape),
                            )
                            .padding(6.dp)
                            .clip(CircleShape)
                            .background(Ink.copy(alpha = 0.08f)),
                    )
                    Text(
                        star.artist.title,
                        color = Ink,
                        fontFamily = InterFontFamily,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                    if (star.fresh) {
                        Text("New music", color = Ink.copy(alpha = 0.55f), fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 11.sp, maxLines = 1)
                    }
                }
            }
        }
    }
}

// MARK: things to do

/** your likes on a tall tile of your own covers, with the game and "what's playing" beside it */
@Composable
internal fun HomeQuickTiles(
    likes: HomeLikes?,
    hotCovers: List<String>,
    onShuffle: () -> Unit,
    onGuess: () -> Unit,
    onRecognize: () -> Unit,
) {
    val empty = (likes?.count ?: 0) == 0
    val covers = if (empty) hotCovers.take(6) else likes?.covers.orEmpty()
    val haptics = LocalMochyHaptics.current
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxWidth().padding(horizontal = HomeContentInset - 4.dp).padding(bottom = 26.dp).height(196.dp),
    ) {
        val press = remember { MutableInteractionSource() }
        Box(
            Modifier
                .weight(1f)
                .fillMaxHeight()
                .pressBounce(press, pressedScale = 0.97f)
                .clip(TileShape)
                .background(Color(0xFF1F1F1F))
                .clickable(interactionSource = press, indication = null) {
                    haptics.play(HapticCue.PLAY)
                    onShuffle()
                },
        ) {
            Column {
                covers.chunked(2).forEach { pair ->
                    Row {
                        pair.forEach { url ->
                            AsyncImage(
                                model = url.resize(240, 240),
                                contentDescription = null,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.weight(1f).height(98.dp),
                            )
                        }
                    }
                }
            }
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.1f), Color.Black.copy(alpha = 0.85f)))))
            Column(Modifier.align(Alignment.BottomStart).padding(14.dp)) {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.size(38.dp).clip(CircleShape).background(Color.White)) {
                    Icon(painterResource(R.drawable.shuffle), contentDescription = null, tint = Color.Black, modifier = Modifier.size(19.dp))
                }
                Spacer(Modifier.height(10.dp))
                TileText(
                    title = if (empty) "Surprise me" else "Shuffle your likes",
                    detail = if (empty) "What's hot, shuffled" else "${likes?.count} ${if (likes?.count == 1) "song" else "songs"}",
                )
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.weight(1f).fillMaxHeight()) {
            ColorTile("Guess the Song", "Solo or with friends", R.drawable.puzzle, listOf(Color(0xFF7A5CFF), Color(0xFFFF4D8C)), Modifier.weight(1f)) {
                haptics.play(HapticCue.TAP)
                onGuess()
            }
            ColorTile("What's playing?", "Name the song around you", R.drawable.mic, listOf(Color(0xFF0099E5), Color(0xFF00C799)), Modifier.weight(1f)) {
                haptics.play(HapticCue.TAP)
                onRecognize()
            }
        }
    }
}

private val TileShape = RoundedCornerShape(26.dp)

@Composable
private fun ColorTile(title: String, detail: String, icon: Int, colors: List<Color>, modifier: Modifier, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    Box(
        modifier
            .fillMaxWidth()
            .pressBounce(press, pressedScale = 0.96f)
            .clip(TileShape)
            .background(Brush.linearGradient(colors))
            .clickable(interactionSource = press, indication = null, onClick = onClick),
    ) {
        Icon(
            painterResource(icon),
            contentDescription = null,
            tint = Color.White.copy(alpha = 0.22f),
            modifier = Modifier.align(Alignment.TopEnd).offset(x = 12.dp, y = (-8).dp).graphicsLayer { rotationZ = -12f }.size(68.dp),
        )
        Box(Modifier.align(Alignment.BottomStart).padding(14.dp)) { TileText(title, detail) }
    }
}

@Composable
private fun TileText(title: String, detail: String) {
    Column {
        Text(title, color = Color.White, fontFamily = InterFontFamily, fontWeight = FontWeight.ExtraBold, fontSize = 16.sp, letterSpacing = (-0.4).sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(detail, color = Color.White.copy(alpha = 0.8f), fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
