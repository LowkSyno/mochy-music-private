// MeltPlayerStyle.kt

package com.mochyy.mochymusic.ui.player.styles

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalArtworkColor
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.InfiniteQueueKey
import com.mochyy.mochymusic.constants.MeltFriendKey
import com.mochyy.mochymusic.constants.MeltLyricLineKey
import com.mochyy.mochymusic.constants.MeltVolumeKey
import com.mochyy.mochymusic.modules.skin.SheetKind
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.player.CarouselCrossfade
import com.mochyy.mochymusic.ui.player.CarouselPictures
import com.mochyy.mochymusic.ui.player.PlayerProgressSlider
import com.mochyy.mochymusic.ui.player.SongCarousel
import com.mochyy.mochymusic.ui.player.VolumeRow
import com.mochyy.mochymusic.ui.player.VolumeRowInset
import com.mochyy.mochymusic.ui.player.buildFallbackBlurredRequest
import com.mochyy.mochymusic.ui.player.flagship.AnimatedPlayGlyph
import com.mochyy.mochymusic.ui.player.flagship.AnimatedSkipGlyph
import com.mochyy.mochymusic.ui.player.flagship.SkipCycleState
import com.mochyy.mochymusic.ui.player.output.OutputIcon
import com.mochyy.mochymusic.ui.player.output.OutputNow
import com.mochyy.mochymusic.ui.player.output.rememberOutputNow
import com.mochyy.mochymusic.ui.screens.friends.Avatar
import com.mochyy.mochymusic.ui.theme.ArtworkPalette
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// ---- Melt --------------------------------------------------------------------------------
//
// the cover from edge to edge, its foot melting into its own blurred colours, and on those the title, a tinted seek bar,
// three big buttons and one quiet row: lyrics, what you're listening on, the queue. where the melt ends follows the title,
// so a short phone, a big font or the extra lines only ever move it, they never lay words on a sharp picture

private val Side = 26.dp
private val EdgeButton = 46.dp
// how far a small round button's icon sits inside it, so icons line up with the words' edges
private val EdgeInset = 12.dp

/** the blurred cover is drawn from this few pixels: it's only colour, and stays cheap on any phone */
private const val SoftPx = 72
private const val SoftRadius = 9

// a tall moving cover fills the page, so the colours over it let a little of it through
private const val OverVideo = 0.8f

/** the cover's colours, light enough to read on them: words, and the lit parts */
private class MeltInk(val ink: Color, val soft: Color, val lit: Color)

@Composable
private fun rememberMeltInk(): MeltInk {
    val seed = LocalArtworkColor.current
    val accent = remember(seed) { ArtworkPalette.from(seed).accent }
    val ink by animateColorAsState(lerp(Color.White, accent, 0.1f), tween(700), label = "meltInk")
    val lit by animateColorAsState(lerp(Color.White, accent, 0.42f), tween(700), label = "meltLit")
    return MeltInk(ink, ink.copy(alpha = 0.72f), lit)
}

@Composable
internal fun MeltPlayerStyle(actions: StyleActions, modifier: Modifier, preview: Boolean) {
    val tones = rememberStyleTones()
    val ink = rememberMeltInk()
    val track = rememberStyleTrack()
    val r = rememberResponsive()
    val carousel = rememberStyleCarousel(preview)
    val showing = rememberStyleShowing()
    val shown by remember(showing) { derivedStateOf { showing() } }
    val canvas = rememberSimpleCanvas(preview)
    val connection = LocalPlayerConnection.current
    val haptics = LocalMochyHaptics.current
    val (lyricLine, setLyricLine) = rememberPreference(MeltLyricLineKey, defaultValue = true)
    val (volume, setVolume) = rememberPreference(MeltVolumeKey, defaultValue = false)
    val (friendsOn, setFriendsOn) = rememberPreference(MeltFriendKey, defaultValue = true)

    StyleFrame(
        preview = preview,
        modifier = modifier,
        tones = tones,
        background = { Box(Modifier.fillMaxSize().background(tones.remaining)) },
    ) { landscape, menuOpen, setMenuOpen ->
        val insets = styleInsets(landscape)
        val pageCanvas = canvas?.takeIf { it.tall && !landscape }
        // where the words start, in pixels from the top (from the left on its side); the melt ends there
        val wordsAt = remember(landscape) { mutableFloatStateOf(0f) }
        MeltPicture(carousel, track, canvas, pageCanvas, landscape) { wordsAt.floatValue }

        // its own touch: a hold opens the cover's sheet, a double tap plays or pauses as everywhere else on the page
        if (!preview) Box(
            Modifier
                .align(Alignment.TopStart)
                .then(if (landscape) Modifier.fillMaxHeight().fillMaxWidth(0.46f) else Modifier.fillMaxWidth().fillMaxHeight(0.46f))
                .pointerInput(actions, connection) {
                    detectTapGestures(
                        onDoubleTap = { connection?.togglePlayPause() },
                        onLongPress = {
                            haptics.play(HapticCue.TAP)
                            actions.onCover?.invoke()
                        },
                    )
                },
        )

        val controls = @Composable { controlsModifier: Modifier, side: Dp ->
            Column(controlsModifier) {
                Head(carousel, track, ink, r, preview, side, onMore = { setMenuOpen(true) }, onOpenArtist = actions.onOpenArtist)
                if (lyricLine) LyricLine(preview, ink, side) { actions.onLyrics?.invoke() }
                Spacer(Modifier.height(r.dp(0.03f, 8.dp, 16.dp)))
                Seek(preview, shown, ink, side) { actions.onOpenSheet?.invoke(SheetKind.StreamInfo) }
                Spacer(Modifier.height(r.dp(0.02f, 4.dp, 14.dp)))
                BigTransport(preview, ink, r)
                if (volume) Box(Modifier.padding(top = 8.dp).padding(horizontal = (side - VolumeRowInset).coerceAtLeast(0.dp))) {
                    if (preview) StillBar(ink, 0.6f) else VolumeRow(listening = shown, tint = ink.lit)
                }
                Spacer(Modifier.height(r.dp(0.03f, 8.dp, 18.dp)))
                Foot(preview, ink, friendsOn, side, actions)
            }
        }
        if (landscape) {
            Column(
                verticalArrangement = Arrangement.Center,
                modifier = Modifier
                    .align(Alignment.CenterEnd)
                    .fillMaxHeight()
                    .fillMaxWidth(0.5f)
                    .onGloballyPositioned { wordsAt.floatValue = it.positionInParent().x }
                    .padding(end = insets.end + 12.dp, bottom = insets.bottom + 6.dp, top = insets.top + 6.dp),
            ) { controls(Modifier, 18.dp) }
        } else {
            controls(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .onGloballyPositioned { wordsAt.floatValue = it.positionInParent().y }
                    .padding(start = insets.start, end = insets.end, bottom = insets.bottom + 8.dp),
                Side,
            )
        }

        TopBar(preview, ink, insets, landscape, actions)
        StyleMenu(
            open = menuOpen, onOpenChange = setMenuOpen,
            tones = tones, actions = actions,
            atBottom = true, end = insets.end + 20.dp, edge = insets.bottom + 8.dp,
            showButton = false,
            queue = true,
            extras = listOf(
                StyleMenuExtra(stringResource(R.string.melt_lyric_line), R.drawable.lyrics, active = lyricLine, keepsOpen = true) { setLyricLine(!lyricLine) },
                StyleMenuExtra(stringResource(R.string.melt_volume), R.drawable.volume_up, active = volume, keepsOpen = true) { setVolume(!volume) },
                StyleMenuExtra(stringResource(R.string.melt_friend), R.drawable.person, active = friendsOn, keepsOpen = true) { setFriendsOn(!friendsOn) },
            ),
        )
    }
}

/** the cover (still or moving), then its own blurred colours over it, clear at the top and solid where the words begin */
@Composable
private fun BoxScope.MeltPicture(
    carousel: SongCarousel?,
    track: StyleTrack,
    canvas: SimpleCanvas?,
    pageCanvas: SimpleCanvas?,
    landscape: Boolean,
    wordsAt: () -> Float,
) {
    BoxWithConstraints(Modifier.matchParentSize()) {
        val density = LocalDensity.current
        // a white cover needs more shade under white words than a dark one
        val glare by animateFloatAsState(LocalArtworkColor.current.luminance() * 0.24f, tween(700), label = "meltGlare")
        val long = with(density) { (if (landscape) maxWidth else maxHeight).toPx() }
        val across = with(density) { (if (landscape) maxHeight else maxWidth).toPx() }
        // before anything is measured the words are taken to start a little past the middle
        val end = { wordsAt().let { if (it > 1f) it else long * 0.55f } }
        // sharp picture up to a bit under the first words; as wide as the page unless that would hang far below them
        val reach by remember(long, across, landscape) {
            derivedStateOf { maxOf(end() * 1.12f, minOf(across, end() * 1.4f)).coerceAtMost(long) }
        }
        val reachDp = with(density) { reach.toDp() }
        val pictureSize = if (landscape) Modifier.fillMaxHeight().width(reachDp) else Modifier.fillMaxWidth().height(reachDp)
        CarouselPictures(carousel = carousel, fallbackUrl = track.artwork, modifier = pictureSize) { url, m ->
            AsyncImage(url, contentDescription = null, contentScale = ContentScale.Crop, modifier = m)
        }
        if (canvas != null) CanvasVideo(
            canvas,
            (if (pageCanvas != null) Modifier.fillMaxSize() else pictureSize).graphicsLayer { alpha = canvas.shown(carousel) },
        )
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer {
                    compositingStrategy = CompositingStrategy.Offscreen
                    alpha = 1f - (1f - OverVideo) * (pageCanvas?.shown(carousel) ?: 0f)
                }
                .drawWithContent {
                    drawContent()
                    val to = end()
                    val stops = MeltStops
                    drawRect(
                        if (landscape) Brush.horizontalGradient(*stops, startX = to * 0.5f, endX = to * 1.02f)
                        else Brush.verticalGradient(*stops, startY = to * 0.52f, endY = to * 1.02f),
                        blendMode = BlendMode.DstIn,
                    )
                },
        ) {
            CarouselCrossfade(carousel, track.artwork, Modifier.fillMaxSize()) { url -> Colours(url, reachDp, landscape) }
            // enough shade for white words on a white cover, without greying a dark one
            Box(
                Modifier.fillMaxSize().drawBehind {
                    val at = (end() / long).coerceIn(0.1f, 0.9f)
                    val shade = arrayOf(
                        at * 0.7f to Color.Black.copy(alpha = 0.1f),
                        at to Color.Black.copy(alpha = 0.36f + glare),
                        1f to Color.Black.copy(alpha = 0.52f + glare),
                    )
                    drawRect(if (landscape) Brush.horizontalGradient(*shade) else Brush.verticalGradient(*shade))
                },
            )
        }
        // the clock and the grip stay readable on a bright cover
        Box(
            Modifier.fillMaxWidth().height(120.dp).drawBehind {
                drawRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.34f), Color.Transparent)))
            },
        )
    }
}

// eased, so there's no line where the melt starts or stops
private val MeltStops = arrayOf(
    0f to Color.Transparent,
    0.25f to Color.Black.copy(alpha = 0.09f),
    0.5f to Color.Black.copy(alpha = 0.38f),
    0.75f to Color.Black.copy(alpha = 0.78f),
    0.9f to Color.Black.copy(alpha = 0.96f),
    1f to Color.Black,
)

// the blurred cover where the sharp one lies, then the same mirrored after it: the colours carry on from the picture's own edge
@Composable
private fun Colours(url: String?, reach: Dp, landscape: Boolean) {
    if (url == null) return
    val context = LocalContext.current
    val request = remember(context, url) { buildFallbackBlurredRequest(context, url, SoftRadius, SoftPx) }
    val size = if (landscape) Modifier.fillMaxHeight().width(reach) else Modifier.fillMaxWidth().height(reach)
    Box(Modifier.fillMaxSize()) {
        AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, modifier = size)
        AsyncImage(
            request, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier
                .then(if (landscape) Modifier.offset(x = reach) else Modifier.offset(y = reach))
                .then(size)
                .graphicsLayer { if (landscape) scaleX = -1f else scaleY = -1f },
        )
    }
}

/** the way down in the middle, the sleep timer in the corner */
@Composable
private fun BoxScope.TopBar(preview: Boolean, ink: MeltInk, insets: StyleInsets, landscape: Boolean, actions: StyleActions) {
    val closeLabel = stringResource(R.string.close)
    val top = insets.top + if (landscape) 4.dp else 10.dp
    Box(
        contentAlignment = Alignment.TopCenter,
        modifier = Modifier
            .align(Alignment.TopCenter)
            .padding(top = (top - 8.dp).coerceAtLeast(0.dp))
            .size(width = 96.dp, height = 28.dp)
            .clickable(interactionSource = null, indication = null, enabled = !preview, role = Role.Button, onClick = actions.onClose)
            .semantics { contentDescription = closeLabel },
    ) {
        Box(Modifier.padding(top = 8.dp).size(width = 38.dp, height = 5.dp).background(Color.White.copy(alpha = 0.5f), CircleShape))
    }
    if (preview) return
    val sleeping = LocalPlayerConnection.current?.service?.sleepTimer?.isActive == true
    Box(Modifier.align(Alignment.TopEnd).padding(top = top - 4.dp, end = insets.end + Side - EdgeInset)) {
        PlainButton(R.drawable.re_moon, stringResource(R.string.melt_sleep), EdgeButton, 21.dp, if (sleeping) ink.lit else ink.ink, enabled = true, dim = !sleeping, dot = sleeping) {
            actions.onOpenSheet?.invoke(SheetKind.SleepTimer)
        }
    }
}

@Composable
private fun Head(
    carousel: SongCarousel?,
    track: StyleTrack,
    ink: MeltInk,
    r: Responsive,
    preview: Boolean,
    side: Dp,
    onMore: () -> Unit,
    onOpenArtist: (String) -> Unit,
) {
    val connection = LocalPlayerConnection.current
    val liked = connection?.uiState?.trackInfo?.collectAsState()?.value?.liked == true
    val artistId = connection?.mediaMetadata?.collectAsState()?.value?.artists?.firstOrNull()?.id
    Row(Modifier.fillMaxWidth().padding(start = side, end = (side - EdgeInset).coerceAtLeast(0.dp)), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            StyleSongs(carousel, track, StyleLyrics(null, emptyList())) { song, slotModifier ->
                Column(slotModifier.fillMaxWidth()) {
                    Text(
                        song.track.title, color = ink.ink, fontSize = r.sp(0.06f, 19f, 27f), fontWeight = FontWeight.Bold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        song.track.artist, color = ink.soft, fontSize = r.sp(0.046f, 15f, 20f), fontWeight = FontWeight.Medium,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.clickable(interactionSource = null, indication = null, enabled = !preview && artistId != null) { artistId?.let(onOpenArtist) },
                    )
                }
            }
        }
        Spacer(Modifier.width(10.dp))
        PlainButton(
            if (liked) R.drawable.ic_np_star_filled else R.drawable.ic_np_star, stringResource(R.string.melt_like),
            EdgeButton, 24.dp, if (liked) ink.lit else ink.ink, enabled = !preview, on = liked,
        ) { connection?.toggleLike() }
        PlainButton(R.drawable.more_horiz, stringResource(R.string.melt_more), EdgeButton, 24.dp, ink.ink, enabled = !preview, onClick = onMore)
    }
}

/** the line being sung, rolling up to the next; nothing at all for a song without timed words */
@Composable
private fun LyricLine(preview: Boolean, ink: MeltInk, side: Dp, onClick: () -> Unit) {
    val lyrics = rememberStyleLyrics(readings = !preview)
    val position = rememberLivePosition(animated = false, preview = preview).withLyricsOffset()
    val at by remember(lyrics, position) { derivedStateOf { position.positionMs().let { now -> lyrics.lines.indexOfLast { it.time <= now } } } }
    AnimatedVisibility(lyrics.lines.isNotEmpty(), enter = fadeIn(tween(300)) + expandVertically(), exit = fadeOut(tween(200)) + shrinkVertically()) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(interactionSource = null, indication = RemoteFocus, enabled = !preview, role = Role.Button, onClick = onClick)
                .padding(horizontal = side)
                .padding(top = 12.dp),
        ) {
            AnimatedContent(
                targetState = at,
                transitionSpec = {
                    (slideInVertically(tween(320)) { it / 2 } + fadeIn(tween(320))) togetherWith (slideOutVertically(tween(260)) { -it / 2 } + fadeOut(tween(180)))
                },
                label = "meltLyric",
                modifier = Modifier.weight(1f),
            ) { index ->
                // before the first word it waits there, a little quieter
                Text(
                    lyrics.lines.getOrNull(index.coerceAtLeast(0))?.text.orEmpty(),
                    color = if (index < 0) ink.soft else ink.lit, fontSize = 16.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth(),
                )
            }
            Icon(painterResource(R.drawable.ic_chevron_right), stringResource(R.string.lyrics), tint = ink.soft, modifier = Modifier.padding(start = 8.dp).size(18.dp))
        }
    }
}

@Composable
private fun Seek(preview: Boolean, shown: Boolean, ink: MeltInk, side: Dp, onQuality: () -> Unit) {
    if (preview) Box(Modifier.padding(horizontal = side)) { StillBar(ink, 0.35f) }
    else PlayerProgressSlider(active = shown, horizontalPadding = side, tint = ink.lit, middle = { TrueQuality(ink, onQuality) }, modifier = Modifier.fillMaxWidth())
}

@Composable
private fun StillBar(ink: MeltInk, fraction: Float) {
    Box(Modifier.padding(vertical = 12.dp).fillMaxWidth().height(6.dp).background(ink.ink.copy(alpha = 0.26f), CircleShape)) {
        Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().background(ink.lit, CircleShape))
    }
}

/** only there when the song really is lossless or atmos right now; a tap tells the format, the bits and the rate */
@Composable
private fun TrueQuality(ink: MeltInk, onClick: () -> Unit) {
    val connection = LocalPlayerConnection.current ?: return
    val track by connection.uiState.trackInfo.collectAsState()
    val facts by remember(track.mediaId) { connection.streamFacts(track.mediaId) }.collectAsState(initial = null)
    val words = when {
        facts?.atmos == true -> "Dolby Atmos"
        facts?.lossless == true -> stringResource(R.string.melt_lossless)
        else -> null
    }
    val last = remember { arrayOf("") }
    if (words != null) last[0] = words
    AnimatedVisibility(words != null, enter = fadeIn(tween(400)), exit = fadeOut(tween(200))) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .clip(CircleShape)
                .background(ink.ink.copy(alpha = 0.14f))
                .clickable(interactionSource = null, indication = RemoteFocus, role = Role.Button, onClick = onClick)
                .padding(horizontal = 9.dp, vertical = 3.dp),
        ) {
            Icon(painterResource(R.drawable.true_lossless), null, tint = ink.lit, modifier = Modifier.size(12.dp))
            Text(words ?: last[0], color = ink.ink, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.padding(start = 5.dp))
        }
    }
}

@Composable
private fun BigTransport(preview: Boolean, ink: MeltInk, r: Responsive) {
    val connection = LocalPlayerConnection.current
    val transport = connection?.uiState?.transportState?.collectAsState()?.value
    val scope = rememberCoroutineScope()
    val previous = remember { SkipCycleState() }
    val next = remember { SkipCycleState() }
    val live = !preview && connection != null
    val play = r.dp(0.23f, 68.dp, 96.dp)
    Row(
        horizontalArrangement = Arrangement.SpaceEvenly,
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp),
    ) {
        RoundPress(stringResource(R.string.previous), play, enabled = live && transport?.canSkipPrevious == true, onClick = {
            scope.launch { previous.step() }
            connection?.seekToPrevious()
        }) { AnimatedSkipGlyph(cycle = previous, backwards = true, color = ink.ink, width = play * 0.5f) }
        RoundPress(
            stringResource(if (transport?.isPlaying == true) R.string.pause else R.string.play), play, enabled = live,
            onClick = {
                if (transport?.playbackState == Player.STATE_ENDED) {
                    connection?.player?.seekTo(0, 0)
                    connection?.player?.playWhenReady = true
                } else connection?.togglePlayPause()
            },
        ) { AnimatedPlayGlyph(playing = transport?.isPlaying == true, color = ink.ink, height = play * 0.56f) }
        RoundPress(stringResource(R.string.next), play, enabled = live && transport?.canSkipNext == true, onClick = {
            scope.launch { next.step() }
            connection?.seekToNext()
        }) { AnimatedSkipGlyph(cycle = next, backwards = false, color = ink.ink, width = play * 0.5f) }
    }
}

/** lyrics, what it's playing on (with a friend's face when they're on the same song), the queue, and the device's name under them */
@Composable
private fun Foot(preview: Boolean, ink: MeltInk, friendsOn: Boolean, side: Dp, actions: StyleActions) {
    val now = if (preview) OutputNow.Phone else rememberOutputNow()
    val friends = if (preview || !friendsOn) emptyList() else rememberFriendsHere()
    // a tap on a face says whose it is, in the device's place for a moment
    var named by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(named) {
        if (named == null) return@LaunchedEffect
        delay(2_600)
        named = null
    }
    Row(
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = side + 12.dp),
    ) {
        PlainButton(R.drawable.lyrics, stringResource(R.string.lyrics), EdgeButton, 24.dp, ink.soft, enabled = !preview) { actions.onLyrics?.invoke() }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.clip(CircleShape).background(ink.ink.copy(alpha = if (friends.isEmpty()) 0f else 0.14f)),
        ) {
            val label = stringResource(R.string.out_button, now.name.ifEmpty { stringResource(R.string.out_phone) })
            RoundPress(label, EdgeButton, enabled = !preview, onClick = { actions.onOpenSheet?.invoke(SheetKind.Output) }) {
                OutputIcon(now, tint = if (now.onPhone) ink.soft else ink.lit, size = 25.dp)
            }
            friends.take(2).forEach { friend ->
                val name = friend.profile.displayName.ifBlank { friend.profile.username }
                val here = stringResource(R.string.melt_friend_listening, name)
                Box(Modifier.padding(end = 8.dp).clickable(interactionSource = null, indication = RemoteFocus, onClickLabel = here) { named = here }) {
                    Avatar(name, null, 28.dp, userId = friend.profile.id)
                }
            }
        }
        QueueButton(preview, ink) { actions.onQueue?.invoke() }
    }
    val under = named ?: when {
        now.onPhone -> ""
        now.battery != null -> stringResource(R.string.out_battery, now.name, now.battery)
        else -> now.name
    }
    // its room is always there, so nothing jumps when something connects
    AnimatedContent(under, transitionSpec = { fadeIn(tween(300)) togetherWith fadeOut(tween(200)) }, label = "meltDevice") { words ->
        Text(
            words, color = ink.soft, fontSize = 12.sp, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth().padding(horizontal = side),
        )
    }
}

/** the queue, with a small endless sign while more songs keep coming after it */
@Composable
private fun QueueButton(preview: Boolean, ink: MeltInk, onClick: () -> Unit) {
    val endless by rememberPreference(InfiniteQueueKey, defaultValue = true)
    Box {
        PlainButton(R.drawable.queue_music, stringResource(R.string.queue), EdgeButton, 26.dp, ink.soft, enabled = !preview, onClick = onClick)
        if (endless) Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.align(Alignment.TopEnd).padding(top = 5.dp).size(width = 20.dp, height = 14.dp).background(ink.lit, CircleShape),
        ) { Icon(painterResource(R.drawable.queue_endless), null, tint = Color.Black.copy(alpha = 0.8f), modifier = Modifier.size(14.dp)) }
    }
}

@Composable
private fun rememberFriendsHere(): List<Friend> {
    val connection = LocalPlayerConnection.current ?: return emptyList()
    val track by connection.uiState.trackInfo.collectAsState()
    val all by Social.friends.collectAsState()
    return remember(all, track.mediaId) {
        if (track.mediaId.isNullOrEmpty()) emptyList()
        else all.filter { it.presence?.songId == track.mediaId && it.shownStatus != "offline" }
    }
}
