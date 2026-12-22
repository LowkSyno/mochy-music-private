// the pieces search is drawn with: the glow, the ring round the field, the big cards, the picture chips and the shimmer

package com.mochyy.mochymusic.ui.screens.search

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.module.catalog.AlbumItem
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.CatalogItem
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.ui.component.Bone
import com.mochyy.mochymusic.ui.component.BonesHost
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.PlayingIndicator
import com.mochyy.mochymusic.ui.component.coverTransitionKey
import com.mochyy.mochymusic.ui.component.lookCover
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.screens.asLight
import com.mochyy.mochymusic.ui.screens.leansAway
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.ui.theme.Paper
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.HotPick
import com.mochyy.mochymusic.viewmodels.HotShelf
import com.mochyy.mochymusic.viewmodels.PastSearch
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

internal val SearchGlow = listOf(Color(0xFF7A5CFF), Color(0xFFFF4F8B))

@Composable
private fun rememberSmooth(): Boolean {
    val (smooth) = rememberPreference(SmoothModeKey, defaultValue = false)
    return smooth
}

@Composable
private fun Words(
    text: String,
    size: TextUnit,
    weight: FontWeight,
    color: Color,
    modifier: Modifier = Modifier,
    tracking: TextUnit = (-0.3).sp,
    lines: Int = 1,
    align: TextAlign? = null,
) = Text(
    text,
    color = color,
    fontFamily = InterFontFamily,
    fontWeight = weight,
    fontSize = size,
    lineHeight = size * 1.15f,
    letterSpacing = tracking,
    maxLines = lines,
    overflow = TextOverflow.Ellipsis,
    textAlign = align,
    modifier = modifier,
)

// MARK: light

/** re:play's slow drifting glow behind the search title; holds still in smooth mode, and gone on looks without cover colours */
@Composable
internal fun SearchAura(modifier: Modifier = Modifier) {
    if (LookTheme.noCoverTint) return
    val smooth = rememberSmooth()
    val turn = if (smooth) null else rememberInfiniteTransition(label = "aura")
        .animateFloat(0f, (2 * PI).toFloat(), infiniteRepeatable(tween(24_000, easing = LinearEasing), RepeatMode.Restart), label = "auraTurn")
    Box(
        modifier.fillMaxWidth().height(300.dp).drawBehind {
            val t = turn?.value ?: 0.8f
            val one = Offset(size.width * 0.28f + cos(t) * 40.dp.toPx(), 30.dp.toPx() + sin(t * 2) * 18.dp.toPx())
            val two = Offset(size.width * 0.78f + sin(t) * 54.dp.toPx(), 10.dp.toPx() + cos(t * 2) * 18.dp.toPx())
            val reach = 210.dp.toPx()
            drawCircle(Brush.radialGradient(listOf(SearchGlow[0].copy(alpha = 0.3f), Color.Transparent), one, reach), reach, one)
            drawCircle(Brush.radialGradient(listOf(SearchGlow[1].copy(alpha = 0.22f), Color.Transparent), two, reach), reach, two)
        },
    )
}

/** the top result's own colour, falling down the page behind its results */
@Composable
internal fun SearchTint(cover: String?, modifier: Modifier = Modifier) {
    val found by rememberCoverThemeColor(cover?.resize(240, 240))
    val tint by animateColorAsState(found?.asLight()?.copy(alpha = 0.32f) ?: Color.Transparent, tween(500), label = "searchTint")
    Box(
        modifier.fillMaxWidth().height(520.dp).drawBehind {
            if (tint.alpha > 0f) drawRect(Brush.verticalGradient(listOf(tint, tint.copy(alpha = 0f))))
        },
    )
}

/** the edge of the search field: lit while you type, light running round it while it's looking */
internal fun Modifier.searchRing(focused: Boolean, busy: Boolean): Modifier = composed {
    val smooth = rememberSmooth()
    val lit by animateFloatAsState(if (busy && !smooth) 0.2f else if (focused || busy) 0.95f else 0f, tween(200), label = "ring")
    val lap = if (busy && !smooth) {
        rememberInfiniteTransition(label = "lap").animateFloat(0f, 1f, infiniteRepeatable(tween(1200, easing = LinearEasing)), label = "lap")
    } else null
    val head = Ink
    drawWithContent {
        drawContent()
        if (lit <= 0.001f && lap == null) return@drawWithContent
        val line = 1.5.dp.toPx()
        val round = CornerRadius(size.height / 2)
        val at = Offset(line / 2, line / 2)
        val box = Size(size.width - line, size.height - line)
        if (lit > 0.001f) drawRoundRect(Brush.linearGradient(SearchGlow), at, box, round, alpha = lit, style = Stroke(line))
        lap?.let {
            // a comet with its tail behind it, stepped round by hand: a sweep can't be turned without moving the shape
            val p = it.value
            val stops = Array(13) { i ->
                val spot = i / 12f
                val behind = ((p - spot) % 1f + 1f) % 1f
                spot to if (behind < 0.4f) (if (behind < 0.08f) head else SearchGlow[1]).copy(alpha = 1f - behind / 0.4f) else Color.Transparent
            }
            drawRoundRect(Brush.sweepGradient(*stops), at, box, round, style = Stroke(line * 1.4f))
        }
    }
}

// MARK: headings

/** a section's name, with something to tap at the end when there's more behind it */
@Composable
internal fun SearchHeading(title: String, modifier: Modifier = Modifier, note: String? = null, action: String? = null, onAction: (() -> Unit)? = null) {
    Row(
        verticalAlignment = Alignment.Bottom,
        modifier = modifier.fillMaxWidth().padding(horizontal = SearchHorizontalPadding).padding(bottom = 14.dp),
    ) {
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }) {
            if (simpleSearchSides) Words(title, 20.sp, FontWeight.SemiBold, SearchColors.Primary, tracking = (-0.1).sp)
            else Words(title, 22.sp, FontWeight.Bold, SearchColors.Primary, tracking = (-0.9).sp)
            if (note != null) Words(note, 13.sp, FontWeight.Medium, SearchColors.Secondary, Modifier.padding(top = 2.dp))
        }
        if (onAction != null) {
            Words(
                action ?: stringResource(R.string.search_users_see_all), 13.sp, FontWeight.SemiBold, SearchColors.Secondary,
                Modifier.padding(start = 10.dp).clip(CircleShape).clickable(onClick = onAction).padding(horizontal = 6.dp, vertical = 4.dp),
            )
        }
    }
}

// MARK: nothing typed yet

/** your past searches, each with its picture when it's somebody or something you opened */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SearchPast(past: List<PastSearch>, onOpen: (String) -> Unit, onForget: (PastSearch) -> Unit, onClear: () -> Unit) {
    Column {
        SearchHeading(stringResource(R.string.search_recent), action = stringResource(R.string.recent_searches_clear), onAction = onClear)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(horizontal = SearchHorizontalPadding),
        ) {
            past.forEach { one ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .height(42.dp)
                        .clip(CircleShape)
                        .background(SearchColors.Tile)
                        .border(1.dp, Ink.copy(alpha = 0.08f), CircleShape)
                        .clickable { onOpen(one.entry.query) }
                        .padding(start = 5.dp),
                ) {
                    if (one.cover != null) {
                        SearchArtwork(one.cover, 32.dp, circle = true)
                    } else {
                        Box(Modifier.size(32.dp).clip(CircleShape).background(SearchColors.TileHigh), Alignment.Center) {
                            Icon(painterResource(R.drawable.history), null, tint = SearchColors.Secondary, modifier = Modifier.size(16.dp))
                        }
                    }
                    Words(one.entry.query, 14.sp, FontWeight.SemiBold, SearchColors.Primary, Modifier.padding(start = 9.dp).weight(1f, fill = false))
                    Box(
                        Modifier.size(width = 34.dp, height = 42.dp).clickable { onForget(one) }
                            .semantics { contentDescription = "Forget ${one.entry.query}" },
                        Alignment.Center,
                    ) {
                        Icon(painterResource(R.drawable.close), null, tint = SearchColors.Secondary, modifier = Modifier.size(13.dp))
                    }
                }
            }
        }
    }
}

/** the first of what's hot as wide cards in their cover's colour, the cover melting into it */
@Composable
internal fun SearchSpotlights(shelf: HotShelf, currentId: String?, isPlaying: Boolean, onPlay: (List<SongItem>, Int) -> Unit, onMenu: (SongItem) -> Unit) {
    val picks = remember(shelf) { shelf.picks.take(6) }
    val state = rememberLazyListState()
    val smooth = rememberSmooth()
    Column {
        SearchHeading(
            stringResource(R.string.search_start_here),
            note = if (shelf.personal) "Hot right now, going by what you play" else "Hot right now",
        )
        BoxWithConstraints {
            val card = (maxWidth * 0.84f).coerceAtMost(370.dp)
            LazyRow(
                state = state,
                flingBehavior = rememberSnapFlingBehavior(state, SnapPosition.Start),
                contentPadding = PaddingValues(horizontal = SearchHorizontalPadding),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                itemsIndexed(picks, key = { _, pick -> pick.song.id }) { index, pick ->
                    Spotlight(
                        pick, currentId == pick.song.id && isPlaying,
                        onClick = { onPlay(picks.map { it.song }, index) },
                        onLongClick = { onMenu(pick.song) },
                        modifier = (if (smooth) Modifier else Modifier.leansAway(state, index)).width(card),
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Spotlight(pick: HotPick, playing: Boolean, onClick: () -> Unit, onLongClick: () -> Unit, modifier: Modifier) {
    val song = pick.song
    val found by rememberCoverThemeColor(song.thumbnail.resize(240, 240))
    val tint by animateColorAsState(found ?: Color(0xFF2B2B2F), tween(400), label = "spotlight")
    val press = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(26.dp)
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.97f)
            .height(184.dp)
            .clip(shape)
            .drawBehind {
                drawRect(tint)
                drawRect(Color.Black.copy(alpha = 0.3f))
            }
            .border(1.dp, Color.White.copy(alpha = 0.12f), shape)
            .combinedClickable(interactionSource = press, indication = null, onLongClick = onLongClick, onClick = onClick),
    ) {
        AsyncImage(
            model = song.thumbnail.resize(540, 540),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .fillMaxHeight()
                .aspectRatio(1f)
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    drawRect(Brush.horizontalGradient(0f to Color.Transparent, 0.2f to Color.Black.copy(alpha = 0.12f), 0.45f to Color.Black.copy(alpha = 0.55f), 0.75f to Color.Black), blendMode = BlendMode.DstIn)
                },
        )
        Column(Modifier.fillMaxSize().padding(16.dp).padding(end = 96.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Icon(
                    painterResource(
                        when (pick.kind) {
                            HotPick.Kind.Fresh -> R.drawable.sparks
                            HotPick.Kind.Chart -> R.drawable.trending_up
                            HotPick.Kind.Top -> R.drawable.flame
                        },
                    ),
                    null, tint = Color.White, modifier = Modifier.size(14.dp),
                )
                Words(pick.why, 12.sp, FontWeight.Bold, Color.White.copy(alpha = 0.9f), tracking = 0.sp)
            }
            Spacer(Modifier.weight(1f))
            Words(song.title, 23.sp, FontWeight.Black, Color.White, tracking = (-0.9).sp, lines = 2)
            Words(song.artists.joinToString(", ") { it.name }, 13.sp, FontWeight.Medium, Color.White.copy(alpha = 0.8f), Modifier.padding(top = 4.dp))
            Box(Modifier.padding(top = 10.dp).size(36.dp).clip(CircleShape).background(Color.White), Alignment.Center) {
                if (playing) PlayingIndicator(color = Color.Black, modifier = Modifier.height(14.dp), bars = 4)
                else Icon(painterResource(R.drawable.play_applemusic), null, tint = Color.Black, modifier = Modifier.size(21.dp))
            }
        }
    }
}

/** an artist in a ring of their own colour */
@Composable
internal fun SearchArtistBubble(artist: ArtistItem, size: Dp, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val found by rememberCoverThemeColor(artist.thumbnail?.resize(240, 240))
    val ring by animateColorAsState(found?.asLight() ?: Ink.copy(alpha = 0.15f), tween(400), label = "artistRing")
    val press = remember { MutableInteractionSource() }
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = modifier
            .pressBounce(press, pressedScale = 0.94f)
            .clickable(interactionSource = press, indication = null, onClick = onClick),
    ) {
        Box(Modifier.border(2.5.dp, Brush.linearGradient(listOf(ring, ring.copy(alpha = 0.25f))), CircleShape).padding(6.dp)) {
            SearchArtwork(artist.thumbnail, size, circle = true, sharedElementKey = coverTransitionKey(artist))
        }
        Words(artist.title, 13.sp, FontWeight.SemiBold, SearchColors.Primary, Modifier.padding(top = 8.dp).widthIn(max = size + 12.dp), align = TextAlign.Center)
    }
}

/** "Surprise me": any playlist out of any mood */
@Composable
internal fun SurpriseBar(busy: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val press = remember { MutableInteractionSource() }
    val haptics = LocalMochyHaptics.current
    val roll by animateFloatAsState(if (busy) 360f else 0f, tween(if (busy) 700 else 0), label = "dice")
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .pressBounce(press, pressedScale = 0.97f)
            .height(72.dp)
            .clip(RoundedCornerShape(22.dp))
            .background(Brush.horizontalGradient(listOf(Color(0xFF6B40D9), Color(0xFFCC4D80))))
            .clickable(interactionSource = press, indication = null, enabled = !busy) {
                haptics.play(HapticCue.CONFIRM)
                onClick()
            }
            .padding(start = 14.dp, end = 20.dp),
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.2f)), Alignment.Center) {
            Icon(painterResource(R.drawable.dice), null, tint = Color.White, modifier = Modifier.size(24.dp).graphicsLayer { rotationZ = roll })
        }
        Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
            Words(stringResource(R.string.search_surprise), 17.sp, FontWeight.Bold, Color.White, tracking = (-0.5).sp)
            Words(if (busy) "Finding something…" else "Plays a random playlist", 13.sp, FontWeight.Medium, Color.White.copy(alpha = 0.8f), Modifier.padding(top = 2.dp))
        }
        if (busy) CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp, modifier = Modifier.size(20.dp))
        else Icon(painterResource(R.drawable.play_applemusic), null, tint = Color.White, modifier = Modifier.size(24.dp))
    }
}

// MARK: while typing

/** what others typed from here: your letters grey, what it adds in bold, and an arrow that only fills the field */
@Composable
internal fun SearchSuggestionCard(query: String, suggestions: List<String>, onOpen: (String) -> Unit, onFill: (String) -> Unit) {
    val shape = RoundedCornerShape(24.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp)
            .clip(shape)
            .background(SearchColors.Tile)
            .border(1.dp, Ink.copy(alpha = 0.08f), shape)
            .padding(vertical = 4.dp),
    ) {
        suggestions.forEach { suggestion ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().heightIn(min = 46.dp).clickable { onOpen(suggestion) }.padding(start = 16.dp, end = 4.dp),
            ) {
                Icon(painterResource(R.drawable.search_outline), null, tint = SearchColors.Secondary, modifier = Modifier.size(17.dp))
                Spacer(Modifier.width(14.dp))
                val typed = query.trim()
                val known = if (suggestion.startsWith(typed, ignoreCase = true)) typed.length else 0
                val grey = SearchColors.Secondary
                Text(
                    buildAnnotatedString {
                        withStyle(SpanStyle(color = grey, fontWeight = FontWeight.Medium)) { append(suggestion.take(known)) }
                        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(suggestion.drop(known)) }
                    },
                    color = SearchColors.Primary,
                    fontFamily = InterFontFamily,
                    fontSize = 15.sp,
                    letterSpacing = (-0.3).sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Box(
                    Modifier.size(42.dp).clip(CircleShape).clickable { onFill("$suggestion ") }
                        .semantics { contentDescription = "Put $suggestion in the field" },
                    Alignment.Center,
                ) {
                    Icon(painterResource(R.drawable.arrow_top_left), null, tint = SearchColors.Secondary, modifier = Modifier.size(16.dp))
                }
            }
        }
    }
}

// MARK: the top result

/** what the big card says, whatever kind of thing came out on top */
internal data class SearchHero(val item: CatalogItem, val kind: String, val detail: String)

/** the top result: its cover's light behind it, play buttons, and an artist's biggest songs right there in the card */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun SearchHeroCard(
    hero: SearchHero,
    songs: List<SongItem>,
    currentId: String?,
    isPlaying: Boolean,
    onOpen: () -> Unit,
    onMenu: () -> Unit,
    onPlay: () -> Unit,
    /** shuffle for an artist, play next for a song, open for a list */
    second: Pair<Int, String>,
    onSecond: () -> Unit,
    onPlaySong: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val item = hero.item
    val artist = item is ArtistItem
    val shape = RoundedCornerShape(30.dp)
    val press = remember { MutableInteractionSource() }
    val current = item is SongItem && item.id == currentId
    Box(
        modifier
            .padding(horizontal = 20.dp)
            .fillMaxWidth()
            .pressBounce(press, pressedScale = 0.98f)
            .clip(shape)
            .background(Color(0xFF17171A))
            .border(1.dp, Color.White.copy(alpha = 0.12f), shape)
            .combinedClickable(interactionSource = press, indication = null, onLongClick = onMenu, onClick = onOpen),
    ) {
        AsyncImage(
            model = item.thumbnail?.resize(256, 256),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .matchParentSize()
                .graphicsLayer {
                    scaleX = 1.5f
                    scaleY = 1.5f
                    alpha = 0.85f
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                        renderEffect = com.mochyy.mochymusic.ui.component.BlurEffectCache.get(90f, android.graphics.Shader.TileMode.CLAMP)
                        if (renderEffect == null) alpha = 0.3f
                    } else {
                        // no blur before android 12: the cover only colours the card
                        alpha = 0.3f
                    }
                },
        )
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.25f), Color.Black.copy(alpha = 0.65f)))))
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                SearchArtwork(item.thumbnail, 112.dp, circle = artist, corner = 20.dp, sharedElementKey = coverTransitionKey(item))
                Column(Modifier.weight(1f).padding(start = 16.dp)) {
                    Words(
                        hero.kind.uppercase(), 11.sp, FontWeight.Bold, Color.White,
                        Modifier.clip(CircleShape).background(Color.White.copy(alpha = 0.2f)).padding(horizontal = 9.dp, vertical = 4.dp),
                        tracking = 0.2.sp,
                    )
                    Words(
                        item.title, if (item.title.length > 22) 21.sp else 27.sp, FontWeight.Black, Color.White,
                        Modifier.padding(top = 7.dp), tracking = (-1.1).sp, lines = 2,
                    )
                    if (hero.detail.isNotEmpty()) {
                        Words(hero.detail, 13.sp, FontWeight.Medium, Color.White.copy(alpha = 0.8f), Modifier.padding(top = 6.dp))
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(top = 16.dp)) {
                HeroButton(
                    if (current && isPlaying) R.drawable.ic_untitled_pause else R.drawable.play_applemusic,
                    if (current && isPlaying) "Pause" else stringResource(R.string.play),
                    Color.White, Color.Black, onPlay,
                )
                HeroButton(second.first, second.second, Color.White.copy(alpha = 0.18f), Color.White, onSecond)
            }
            AnimatedVisibility(songs.isNotEmpty(), enter = expandVertically(tween(320)) + fadeIn(tween(320))) {
                Column(Modifier.padding(top = 14.dp).clip(RoundedCornerShape(20.dp)).background(Color.Black.copy(alpha = 0.28f)).padding(vertical = 4.dp)) {
                    songs.take(3).forEachIndexed { index, song ->
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.fillMaxWidth().height(52.dp).clickable { onPlaySong(index) }.padding(horizontal = 12.dp),
                        ) {
                            Words("${index + 1}", 13.sp, FontWeight.Bold, Color.White.copy(alpha = 0.55f), Modifier.width(18.dp))
                            SearchArtwork(song.thumbnail, 38.dp, corner = 8.dp)
                            Words(song.title, 14.sp, FontWeight.SemiBold, Color.White, Modifier.weight(1f).padding(horizontal = 12.dp))
                            if (song.id == currentId && isPlaying) {
                                PlayingIndicator(color = Color.White, modifier = Modifier.height(13.dp), bars = 3)
                            } else {
                                song.duration?.let { Words(clock(it), 12.sp, FontWeight.Medium, Color.White.copy(alpha = 0.6f)) }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RowScope.HeroButton(icon: Int, label: String, fill: Color, ink: Color, onClick: () -> Unit) {
    val press = remember { MutableInteractionSource() }
    val haptics = LocalMochyHaptics.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
        modifier = Modifier
            .weight(1f)
            .pressBounce(press, pressedScale = 0.95f)
            .height(46.dp)
            .clip(CircleShape)
            .background(fill)
            .clickable(interactionSource = press, indication = null) {
                haptics.play(HapticCue.PLAY)
                onClick()
            }
            .padding(horizontal = 10.dp),
    ) {
        Icon(painterResource(icon), null, tint = ink, modifier = Modifier.size(if (icon == R.drawable.ic_untitled_pause) 15.dp else 20.dp))
        Words(label, 15.sp, FontWeight.Bold, ink, Modifier.padding(start = 7.dp))
    }
}

/** play and shuffle over a list of songs */
@Composable
internal fun SearchPlayButtons(onPlay: () -> Unit, onShuffle: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = modifier.fillMaxWidth().padding(horizontal = SearchHorizontalPadding).padding(top = 4.dp, bottom = 12.dp),
    ) {
        HeroButton(R.drawable.play_applemusic, stringResource(R.string.play), Ink, Paper, onPlay)
        HeroButton(R.drawable.shuffle, stringResource(R.string.shuffle), Ink.copy(alpha = 0.1f), Ink, onShuffle)
    }
}

// MARK: cards

/** an album or a playlist: its cover with the name under it */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun SearchListCard(item: CatalogItem, onClick: () -> Unit, onLongClick: () -> Unit, modifier: Modifier = Modifier) {
    val press = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(18.dp)
    val under = when (item) {
        is AlbumItem -> listOfNotNull(item.artists?.joinToString { it.name }?.takeIf { it.isNotBlank() }, item.year?.toString()).joinToString(" • ")
        is PlaylistItem -> listOfNotNull(item.author?.name, item.songCountText).joinToString(" • ")
        else -> ""
    }
    Column(
        modifier
            .pressBounce(press, pressedScale = 0.96f)
            .combinedClickable(interactionSource = press, indication = null, onLongClick = onLongClick, onClick = onClick),
    ) {
        AsyncImage(
            model = item.thumbnail?.resize(480, 480),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier.lookCover().fillMaxWidth().aspectRatio(1f).clip(shape).background(SearchColors.TileHigh)
                .border(1.dp, Ink.copy(alpha = 0.06f), shape),
        )
        Words(item.title, 14.sp, FontWeight.SemiBold, SearchColors.Primary, Modifier.padding(top = 9.dp))
        if (under.isNotEmpty()) Words(under, 12.sp, FontWeight.Medium, SearchColors.Secondary, Modifier.padding(top = 2.dp))
    }
}

/** a music video, wide, with its length on it */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun SearchVideoCard(video: SongItem, playing: Boolean, onClick: () -> Unit, onLongClick: () -> Unit, modifier: Modifier = Modifier, big: Boolean = false) {
    val press = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(if (big) 24.dp else 18.dp)
    Column(
        modifier
            .pressBounce(press, pressedScale = 0.97f)
            .combinedClickable(interactionSource = press, indication = null, onLongClick = onLongClick, onClick = onClick),
    ) {
        Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).clip(shape).background(SearchColors.TileHigh)) {
            AsyncImage(
                model = video.thumbnail.resize(960, 540),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover().fillMaxSize(),
            )
            Box(Modifier.align(Alignment.BottomStart).padding(10.dp).size(32.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.55f)), Alignment.Center) {
                if (playing) PlayingIndicator(color = Color.White, modifier = Modifier.height(12.dp), bars = 3)
                else Icon(painterResource(R.drawable.play_applemusic), null, tint = Color.White, modifier = Modifier.size(18.dp))
            }
            video.duration?.let {
                Words(
                    clock(it), 11.sp, FontWeight.Bold, Color.White,
                    Modifier.align(Alignment.BottomEnd).padding(10.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.6f)).padding(horizontal = 7.dp, vertical = 4.dp),
                    tracking = 0.sp,
                )
            }
        }
        Words(video.title, if (big) 16.sp else 14.sp, if (big) FontWeight.Bold else FontWeight.SemiBold, SearchColors.Primary, Modifier.padding(top = 9.dp), lines = if (big) 2 else 1)
        Words(video.artists.joinToString { it.name }, if (big) 13.sp else 12.sp, FontWeight.Medium, SearchColors.Secondary, Modifier.padding(top = 2.dp))
    }
}

internal fun clock(seconds: Int): String =
    if (seconds >= 3600) "%d:%02d:%02d".format(seconds / 3600, seconds / 60 % 60, seconds % 60) else "%d:%02d".format(seconds / 60, seconds % 60)

// MARK: waiting and nothing

/** grey shapes where the results will be, with light passing over them; [big] has the top card's shape first */
@Composable
internal fun SearchSkeleton(big: Boolean) {
    BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 20.dp)) {
        val full = maxWidth
        BonesHost {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (big) Bone(full, 206.dp, shape = RoundedCornerShape(30.dp))
                repeat(if (big) 5 else 8) { index ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Bone(50.dp, 50.dp, shape = RoundedCornerShape(10.dp))
                        Column(Modifier.padding(start = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Bone(if (index % 2 == 0) 190.dp else 150.dp, 11.dp, shape = CircleShape)
                            Bone(if (index % 2 == 0) 110.dp else 130.dp, 9.dp, shape = CircleShape)
                        }
                    }
                }
            }
        }
    }
}

/** nothing came back: what to try next */
@Composable
internal fun SearchNothing(title: String, hint: String?, icon: Int = R.drawable.search_off) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 32.dp).padding(top = 44.dp, bottom = 24.dp),
    ) {
        Box(Modifier.size(92.dp).clip(CircleShape).background(SearchColors.Tile).border(1.dp, Ink.copy(alpha = 0.08f), CircleShape), Alignment.Center) {
            Icon(painterResource(icon), null, tint = SearchColors.Primary, modifier = Modifier.size(36.dp))
        }
        Words(title, 20.sp, FontWeight.Bold, SearchColors.Primary, Modifier.padding(top = 14.dp), tracking = (-0.6).sp, lines = 3, align = TextAlign.Center)
        if (hint != null) {
            Text(
                hint, color = SearchColors.Secondary, fontFamily = InterFontFamily, fontWeight = FontWeight.Medium, fontSize = 14.sp,
                lineHeight = 20.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 10.dp),
            )
        }
    }
}

// MARK: moods and genres

/** a browse tile in youtube's colour for it, made deep enough for white writing, with two covers stacked in the corner */
@Composable
internal fun MoodTile(
    title: String,
    stripeColor: Long,
    covers: List<String?>,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    height: Dp = 98.dp,
    icon: Int? = null,
    /** the simple look's: one flat colour with a picture sunk into it, and the name at its foot */
    plain: Boolean = false,
) {
    if (plain) {
        PlainMoodTile(title, stripeColor, covers.firstOrNull { it != null }, onClick, modifier.height(height))
        return
    }
    val paint = remember(stripeColor) { tilePaint(stripeColor) }
    val press = remember { MutableInteractionSource() }
    val shape = RoundedCornerShape(22.dp)
    val art = height * 0.62f
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.96f)
            .height(height)
            .clip(shape)
            .background(Brush.linearGradient(paint))
            .border(1.dp, Color.White.copy(alpha = 0.1f), shape)
            .clickable(interactionSource = press, indication = null, onClick = onClick),
    ) {
        TileCover(covers.getOrNull(1), art * 0.9f, -10f, Modifier.align(Alignment.BottomEnd).offset(x = -(art * 0.3f), y = art * 0.28f))
        TileCover(covers.getOrNull(0), art, 14f, Modifier.align(Alignment.BottomEnd).offset(x = art * 0.16f, y = art * 0.2f))
        Column(Modifier.padding(14.dp).padding(end = art * 0.35f)) {
            if (icon != null) Icon(painterResource(icon), null, tint = Color.White, modifier = Modifier.padding(bottom = 6.dp).size(18.dp))
            Text(
                title,
                style = androidx.compose.ui.text.TextStyle(
                    color = Color.White,
                    fontFamily = InterFontFamily,
                    fontWeight = FontWeight.Bold,
                    fontSize = 16.sp,
                    lineHeight = 19.sp,
                    letterSpacing = (-0.5).sp,
                    shadow = androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.4f), Offset(0f, 2f), 10f),
                ),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** a picture in one colour: its dark parts stay dark and its light parts become [paint] */
private fun inOneColour(paint: Color): androidx.compose.ui.graphics.ColorFilter {
    // a little over full, so a mid-grey picture still reaches the colour
    val r = 0.299f * 1.6f; val g = 0.587f * 1.6f; val b = 0.114f * 1.6f
    return androidx.compose.ui.graphics.ColorFilter.colorMatrix(
        androidx.compose.ui.graphics.ColorMatrix(
            floatArrayOf(
                r * paint.red, g * paint.red, b * paint.red, 0f, 14f * paint.red,
                r * paint.green, g * paint.green, b * paint.green, 0f, 14f * paint.green,
                r * paint.blue, g * paint.blue, b * paint.blue, 0f, 14f * paint.blue,
                0f, 0f, 0f, 1f, 0f,
            ),
        ),
    )
}

@Composable
private fun PlainMoodTile(title: String, stripeColor: Long, cover: String?, onClick: () -> Unit, modifier: Modifier) {
    val paint = remember(stripeColor) { flatPaint(stripeColor) }
    val filter = remember(paint) { inOneColour(paint) }
    val press = remember { MutableInteractionSource() }
    Box(
        modifier
            .pressBounce(press, pressedScale = 0.97f)
            .clip(PlainTileShape)
            .background(paint)
            .clickable(interactionSource = press, indication = null, onClick = onClick),
    ) {
        if (cover != null) AsyncImage(
            model = cover.resize(400, 400),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            colorFilter = filter,
            modifier = Modifier.matchParentSize(),
        )
        // a shade for the name at the foot, and a hairline round it all
        Box(
            Modifier
                .matchParentSize()
                .drawBehind { drawRect(Brush.verticalGradient(0.5f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.32f))) }
                .border(1.dp, Color.White.copy(alpha = 0.16f), PlainTileShape),
        )
        Text(
            title,
            style = androidx.compose.ui.text.TextStyle(
                color = Color.White,
                fontFamily = InterFontFamily,
                fontWeight = FontWeight.SemiBold,
                fontSize = 15.sp,
                lineHeight = 18.sp,
                letterSpacing = 0.sp,
            ),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.BottomStart).padding(horizontal = 9.dp, vertical = 8.dp),
        )
    }
}

private val PlainTileShape = RoundedCornerShape(10.dp)

/** youtube's colour for a tile, turned up until it's bright and plainly itself */
private fun flatPaint(stripe: Long): Color {
    val hsv = FloatArray(3)
    android.graphics.Color.colorToHSV(stripe.toInt() or 0xFF000000.toInt(), hsv)
    val strong = if (hsv[1] < 0.08f) hsv[1] else hsv[1].coerceIn(0.74f, 0.94f)
    // yellow and green look lighter than the rest at the same strength
    val light = if (strong < 0.2f) 0.5f else if (hsv[0] in 40f..170f) 0.68f else 0.8f
    return Color(android.graphics.Color.HSVToColor(floatArrayOf(hsv[0], strong, light)))
}

@Composable
private fun TileCover(url: String?, size: Dp, turn: Float, modifier: Modifier) {
    if (url == null) return
    AsyncImage(
        model = url.resize(192, 192),
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = modifier
            .size(size)
            .graphicsLayer {
                rotationZ = turn
                shadowElevation = 6.dp.toPx()
                shape = TileCoverShape
                clip = true
            }
            .lookCover(),
    )
}

private val TileCoverShape = RoundedCornerShape(10.dp)

/** the tile's two colours, light corner first: a grey stays grey, a colour comes out stronger than youtube's washed one */
private fun tilePaint(stripe: Long): List<Color> {
    val hsv = FloatArray(3)
    android.graphics.Color.colorToHSV(stripe.toInt() or 0xFF000000.toInt(), hsv)
    val strong = if (hsv[1] < 0.08f) hsv[1] else (hsv[1] * 0.95f).coerceIn(0.45f, 0.78f)
    return listOf(0.66f, 0.32f).map { Color(android.graphics.Color.HSVToColor(floatArrayOf(hsv[0], strong, it))) }
}
