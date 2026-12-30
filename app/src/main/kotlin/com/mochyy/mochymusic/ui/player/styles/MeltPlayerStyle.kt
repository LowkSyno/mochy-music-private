// MeltPlayerStyle.kt

package com.mochyy.mochymusic.ui.player.styles

import android.widget.Toast
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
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
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.request.allowRgb565
import coil3.request.crossfade
import coil3.request.transformations
import com.mochyy.mochymusic.LocalArtworkColor
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.InfiniteQueueKey
import com.mochyy.mochymusic.constants.MeltFriendKey
import com.mochyy.mochymusic.constants.MeltLyricLineKey
import com.mochyy.mochymusic.constants.MeltRestKey
import com.mochyy.mochymusic.constants.MeltVideoKey
import com.mochyy.mochymusic.constants.MeltVolumeKey
import com.mochyy.mochymusic.constants.PlayVideoBackgroundKey
import com.mochyy.mochymusic.modules.skin.SheetKind
import com.mochyy.mochymusic.playback.StreamFacts
import com.mochyy.mochymusic.social.Friend
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.player.CarouselCrossfade
import com.mochyy.mochymusic.ui.player.CarouselPictures
import com.mochyy.mochymusic.ui.player.PlayerProgressSlider
import com.mochyy.mochymusic.ui.player.SeekLine
import com.mochyy.mochymusic.ui.player.SongCarousel
import com.mochyy.mochymusic.ui.player.SongVideo
import com.mochyy.mochymusic.ui.player.VolumeRow
import com.mochyy.mochymusic.ui.player.VolumeRowInset
import com.mochyy.mochymusic.ui.player.YouTubeVideoBackground
import com.mochyy.mochymusic.ui.player.buildFallbackBlurredRequest
import com.mochyy.mochymusic.ui.player.drawSeekLine
import com.mochyy.mochymusic.ui.player.flagship.AnimatedPlayGlyph
import com.mochyy.mochymusic.ui.player.flagship.AnimatedSkipGlyph
import com.mochyy.mochymusic.ui.player.flagship.SkipCycleState
import com.mochyy.mochymusic.ui.player.output.OutputIcon
import com.mochyy.mochymusic.ui.player.output.OutputNow
import com.mochyy.mochymusic.ui.player.output.rememberOutputNow
import com.mochyy.mochymusic.ui.player.rememberSongVideoLookup
import com.mochyy.mochymusic.ui.screens.friends.Avatar
import com.mochyy.mochymusic.ui.theme.ArtworkPalette
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.utils.AppMotion
import com.mochyy.mochymusic.ui.utils.isTvLayout
import com.mochyy.mochymusic.ui.utils.sharpestCover
import com.mochyy.mochymusic.utils.onCostlyNetwork
import com.mochyy.mochymusic.utils.rememberDataSaverActive
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.abs
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// ---- Melt --------------------------------------------------------------------------------
//
// the cover from edge to edge, its foot melting into its own blurred colours, and on those the title, a tinted seek bar,
// three big buttons and one quiet row: lyrics, what you're listening on, the queue. where the melt ends follows the title,
// so a short phone, a big font or the extra lines only ever move it, they never lay words on a sharp picture

// where things sit, as parts of the page: the design this follows is laid out this way, so it looks the same on any phone
private const val SidePart = 0.063f
private const val HeadAt = 0.588f
private const val LineAt = 0.698f
private const val ButtonsAt = 0.812f
private const val FootAt = 0.927f
private const val NameAt = 0.97f
private const val SkipPart = 0.195f
private const val FootPart = 0.214f
private val FootButton = 46.dp
private val HeadButton = 38.dp
// the bar's own row is this tall with the line in its middle
private val LineRow = 28.dp
// what the gesture line at the bottom needs; the old three buttons need more, and then the page ends over them
private val GestureRoom = 24.dp

/** the blurred cover is drawn from this few pixels: it's only colour, and stays cheap on any phone */
private const val SoftPx = 72
private const val SoftRadius = 9

// a tall moving cover fills the page, so the colours over it let a little of it through
private const val OverVideo = 0.8f

/** white words, and the cover's colours for the quiet parts, running from [from] on the left to [to] on the right */
internal class MeltInk(val from: Color, val to: Color, val quiet: Color, glow: Float) {
    val ink = Color.White
    val soft = Color.White.copy(alpha = 0.52f)
    val line = SeekLine(
        height = 7.dp,
        held = 12.dp,
        played = listOf(from.copy(alpha = 0.94f), to.copy(alpha = 0.94f)),
        rest = listOf(from.copy(alpha = 0.4f * glow), to.copy(alpha = 0.5f * glow)),
        times = listOf(from.copy(alpha = 0.76f * glow), to.copy(alpha = 0.82f * glow)),
        timeStyle = TextStyle(fontFamily = InterFontFamily, fontSize = 10.5.sp, lineHeight = 14.sp, letterSpacing = (-0.01f).em, fontWeight = FontWeight.Medium),
        timesUp = 6.dp,
    )
}

@Composable
private fun rememberMeltInk(): MeltInk {
    val seed = LocalArtworkColor.current
    val accent = remember(seed) { ArtworkPalette.from(seed).accent }
    // a grey cover has no colour of its own, so nothing gets one it never had
    val colour = remember(seed) {
        val hsv = FloatArray(3)
        android.graphics.Color.colorToHSV(seed.toArgb(), hsv)
        ((hsv[1] - 0.08f) / 0.2f).coerceIn(0f, 1f)
    }
    val from by animateColorAsState(lerp(Color.White, accent, 0.42f * colour), tween(700), label = "meltFrom")
    val to by animateColorAsState(lerp(Color.White, accent, 0.72f * colour), tween(700), label = "meltTo")
    // on a dark cover the quiet parts step back, as far as they can still be read
    val glow by animateFloatAsState((0.72f + seed.luminance() * 2f).coerceAtMost(1f), tween(700), label = "meltGlow")
    return remember(from, to, glow) { MeltInk(from, to, lerp(from, to, 0.4f).copy(alpha = 0.74f * glow), glow) }
}

@Composable
internal fun MeltPlayerStyle(actions: StyleActions, modifier: Modifier, preview: Boolean) {
    val tones = rememberStyleTones()
    val ink = rememberMeltInk()
    val track = rememberStyleTrack()
    val carousel = rememberStyleCarousel(preview)
    val showing = rememberStyleShowing()
    val shown by remember(showing) { derivedStateOf { showing() } }
    val lookup = rememberCanvasLookup(preview, portrait = true)
    val (videoInstead, setVideoInstead) = rememberPreference(MeltVideoKey, defaultValue = true)
    val clip = rememberMeltVideo(preview, instead = videoInstead && lookup.none)
    // the music video goes first when it's switched on for every song, like in Re:Play's own player, and nothing flashes in before it
    val canvas = lookup.canvas.takeIf { clip.found == null && !clip.searching }
    val (stepAside, setStepAside) = rememberPreference(MeltRestKey, defaultValue = true)
    val (lyricLine, setLyricLine) = rememberPreference(MeltLyricLineKey, defaultValue = false)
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
        // whatever moves up there can fill the page on a tap; on its side the words stand next to it, so there it stays put
        val moving = if (landscape) null else canvas?.takeIf { it.ready }?.url ?: clip.found?.mediaId
        val rest = rememberMeltRest(moving = moving, whole = pageCanvas?.takeIf { it.pageSized && it.ready }?.url, on = stepAside, held = menuOpen || !shown)
        MeltPicture(carousel, track, canvas, pageCanvas, clip.found, landscape, rest) { wordsAt.floatValue }

        if (landscape) {
            Column(
                verticalArrangement = Arrangement.Center,
                modifier = Modifier
                    .align(Alignment.CenterEnd)
                    .fillMaxHeight()
                    .fillMaxWidth(0.5f)
                    .onGloballyPositioned { wordsAt.floatValue = it.positionInParent().x }
                    .padding(end = insets.end + 12.dp, bottom = insets.bottom + 6.dp, top = insets.top + 6.dp),
            ) {
                Head(carousel, track, ink, preview, onMore = { setMenuOpen(true) }, onOpenArtist = actions.onOpenArtist)
                if (lyricLine) LyricLine(preview, ink) { actions.onLyrics?.invoke() }
                Spacer(Modifier.height(10.dp))
                Seek(preview, shown, ink) { actions.onOpenSheet?.invoke(SheetKind.StreamInfo) }
                BigTransport(preview, ink)
                if (volume) MeltVolume(preview, shown, ink)
                Foot(preview, ink, friendsOn, actions)
                DeviceName(preview, ink)
            }
        } else MeltPage(
            bottom = insets.bottom,
            rest = { rest.away.value },
            gone = { rest.gone },
            onWords = { wordsAt.floatValue = it },
            modifier = Modifier.fillMaxSize().padding(start = insets.start, end = insets.end).then(rest.watch).then(if (rest.can && !preview) Modifier.restTaps(rest) { wordsAt.floatValue } else Modifier),
            head = { Head(carousel, track, ink, preview, onMore = { setMenuOpen(true) }, onOpenArtist = actions.onOpenArtist) },
            lyric = { if (lyricLine) LyricLine(preview, ink) { actions.onLyrics?.invoke() } },
            line = { Seek(preview, shown, ink) { actions.onOpenSheet?.invoke(SheetKind.StreamInfo) } },
            buttons = { BigTransport(preview, ink) },
            volume = { if (volume) MeltVolume(preview, shown, ink) },
            foot = { Foot(preview, ink, friendsOn, actions) },
            name = { DeviceName(preview, ink) },
        )

        TopBar(preview, ink, insets, landscape, actions)
        MeltMenu(
            open = menuOpen, onOpenChange = setMenuOpen, actions = actions, insets = insets, artwork = track.artwork,
            options = listOfNotNull(
                StyleMenuExtra(stringResource(R.string.melt_lyric_line), R.drawable.lyrics, active = lyricLine, keepsOpen = true) { setLyricLine(!lyricLine) },
                StyleMenuExtra(stringResource(R.string.melt_volume), R.drawable.volume_up, active = volume, keepsOpen = true) { setVolume(!volume) },
                StyleMenuExtra(stringResource(R.string.melt_friend), R.drawable.person, active = friendsOn, keepsOpen = true) { setFriendsOn(!friendsOn) },
                StyleMenuExtra(stringResource(R.string.melt_rest), R.drawable.fullscreen, active = stepAside, keepsOpen = true) { setStepAside(!stepAside) },
                StyleMenuExtra(stringResource(R.string.melt_video), R.drawable.slow_motion_video, active = videoInstead, keepsOpen = true) { setVideoInstead(!videoInstead) },
            ),
        )
    }
}

/**
 * Every part on its own spot down the page. From the bottom up, each only moves when the one under it needs the room (a
 * short phone, a big font), and the title's top is where the melt ends.
 */
@Composable
private fun MeltPage(
    bottom: Dp,
    /** 1 with the buttons away: the title waits at the foot of the page and the rest is out of sight under it */
    rest: () -> Float,
    /** the buttons are fully away: they aren't on the page at all then, so nothing unseen can be pressed */
    gone: () -> Boolean,
    onWords: (Float) -> Unit,
    modifier: Modifier,
    head: @Composable () -> Unit,
    lyric: @Composable () -> Unit,
    line: @Composable () -> Unit,
    buttons: @Composable () -> Unit,
    volume: @Composable () -> Unit,
    foot: @Composable () -> Unit,
    name: @Composable () -> Unit,
) {
    Layout(contents = listOf(head, lyric, line, buttons, volume, foot, name), modifier = modifier) { parts, limits ->
        val loose = limits.copy(minWidth = 0, minHeight = 0)
        val laid = parts.map { part -> part.map { it.measure(loose) } }
        fun tall(i: Int) = laid[i].maxOfOrNull { it.height } ?: 0
        val page = limits.maxHeight - (bottom - GestureRoom).coerceAtLeast(0.dp).roundToPx()
        val top = IntArray(parts.size)
        // over the gesture line, whatever the font does
        var floor = page - 10.dp.roundToPx()
        fun put(i: Int, wanted: Float) {
            top[i] = minOf(wanted.toInt(), floor - tall(i))
            if (tall(i) > 0) floor = top[i]
        }
        put(6, page * NameAt - tall(6) / 2f)
        put(5, page * FootAt - tall(5) / 2f)
        put(4, page * (ButtonsAt + FootAt) / 2f - tall(4) / 2f)
        put(3, page * ButtonsAt - tall(3) / 2f)
        put(2, page * LineAt - LineRow.toPx() / 2f)
        put(1, page * (HeadAt + LineAt) / 2f - tall(1) / 2f)
        put(0, page * HeadAt - tall(0) / 2f)
        onWords(top[0].toFloat())
        layout(limits.maxWidth, limits.maxHeight) {
            val foot = page - 14.dp.roundToPx() - tall(0)
            val away = gone()
            laid.forEachIndexed { i, part ->
                if (away && i != 0) return@forEachIndexed
                part.forEach {
                    it.placeWithLayer((limits.maxWidth - it.width) / 2, top[i]) {
                        val part = rest()
                        if (i == 0) translationY = (foot - top[0]) * part
                        else {
                            alpha = 1f - part
                            translationY = (limits.maxHeight - top[1]) * 0.5f * part
                        }
                    }
                }
            }
        }
    }
}

/** the cover (still or moving), then its own blurred colours over it, clear at the top and solid where the words begin */
@Composable
private fun BoxScope.MeltPicture(
    carousel: SongCarousel?,
    track: StyleTrack,
    canvas: SimpleCanvas?,
    pageCanvas: SimpleCanvas?,
    video: MeltClip?,
    landscape: Boolean,
    rest: MeltRest,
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
            derivedStateOf { maxOf(end() * 1.04f, minOf(across, end() * 1.4f)).coerceAtMost(long) }
        }
        val reachDp = with(density) { reach.toDp() }
        val pictureSize = if (landscape) Modifier.fillMaxHeight().width(reachDp) else Modifier.fillMaxWidth().height(reachDp)
        CarouselPictures(carousel = carousel, fallbackUrl = track.artwork, modifier = pictureSize) { url, m ->
            SharpCover(url, m)
        }
        // on a tap it grows from the cover's spot to the whole page
        val movingSize = if (landscape) pictureSize else Modifier.fillMaxWidth().grows(reachDp) { rest.away.value }
        // how much of the moving picture is really there while a finger drags its song away
        val seen = { if (video != null) video.shown(carousel) else canvas?.shown(carousel) ?: 0f }
        if (video != null) MeltVideo(video, carousel, movingSize)
        else if (canvas != null) CanvasVideo(
            canvas,
            (if (pageCanvas != null) Modifier.fillMaxSize() else movingSize).graphicsLayer { alpha = canvas.shown(carousel) },
        )
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer {
                    compositingStrategy = CompositingStrategy.Offscreen
                    // a canvas made for the whole phone is seen whole, the others melt into their colours
                    alpha = (1f - (if (rest.whole) 1f else 1f - OverVideo) * (pageCanvas?.shown(carousel) ?: 0f)) * (1f - rest.away.value * seen())
                }
                .drawWithContent {
                    drawContent()
                    val to = end()
                    val stops = MeltStops
                    drawRect(
                        if (landscape) Brush.horizontalGradient(*stops, startX = to * 0.6f, endX = to)
                        else Brush.verticalGradient(*stops, startY = to * 0.68f, endY = to),
                        blendMode = BlendMode.DstIn,
                    )
                },
        ) {
            CarouselCrossfade(carousel, track.artwork, Modifier.fillMaxSize()) { url -> Colours(url, reachDp, if (landscape) this@BoxWithConstraints.maxHeight else this@BoxWithConstraints.maxWidth, landscape) }
            // enough shade for white words on a white cover, without greying a dark one
            Box(
                Modifier.fillMaxSize().drawBehind {
                    val at = (end() / long).coerceIn(0.1f, 0.9f)
                    val shade = arrayOf(
                        at * 0.7f to Color.Black.copy(alpha = 0.1f),
                        at to Color.Black.copy(alpha = 0.46f + glare),
                        1f to Color.Black.copy(alpha = 0.62f + glare),
                    )
                    drawRect(if (landscape) Brush.horizontalGradient(*shade) else Brush.verticalGradient(*shade))
                },
            )
        }
        if (rest.can) Box(
            Modifier.fillMaxSize().drawBehind {
                val whole = rest.whole && pageCanvas != null
                val there = seen()
                if (whole) drawRect(Color.Black.copy(alpha = 0.5f * (1f - rest.away.value) * there))
                // the title keeps a little shade of its own once that has gone
                drawRect(Brush.verticalGradient(0.78f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.55f * there * if (whole) 1f else rest.away.value)))
            },
        )
        // the clock and the grip stay readable on a bright cover
        Box(
            Modifier.fillMaxWidth().height(120.dp).drawBehind {
                drawRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.24f), Color.Transparent)))
            },
        )
    }
}

/** as tall as [from], and all the way down the page once [by] is 1; only measured again, so it can follow every frame */
private fun Modifier.grows(from: Dp, by: () -> Float) = layout { measurable, limits ->
    val start = from.roundToPx().coerceAtMost(limits.maxHeight)
    val tall = start + ((limits.maxHeight - start) * by()).toInt()
    val placed = measurable.measure(limits.copy(minHeight = tall, maxHeight = tall))
    layout(placed.width, tall) { placed.place(0, 0) }
}

/** the cover as sharp as it gets: the biggest one there is, drawn up to the screen's size when that's still too small */
@Composable
private fun SharpCover(url: String?, modifier: Modifier) {
    if (url == null) return
    val context = LocalContext.current
    val saving = rememberDataSaverActive()
    var sharp by remember(url) { mutableStateOf(false) }
    val request = remember(context, url, saving) {
        ImageRequest.Builder(context)
            .data(if (saving) url else url.sharpestCover(SharpCoverPx))
            .allowHardware(false)
            // two bytes a pixel drew bands into a sunset
            .allowRgb565(false)
            .crossfade(false)
            .transformations(TrimBorder, SharpUpscale)
            .build()
    }
    Box(modifier) {
        // the one already on the phone stands in, and stays when the big one can't be had
        if (!sharp) AsyncImage(url, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, onSuccess = { sharp = true }, modifier = Modifier.fillMaxSize())
    }
}

private const val SharpCoverPx = 1600

/** the song's music video, and the song it's for */
private class MeltClip(val video: SongVideo, val mediaId: String) {
    fun shown(carousel: SongCarousel?): Float =
        if (carousel == null) 1f else (1f - abs(carousel.offsetOfSong(mediaId) ?: carousel.playingOffset)).coerceIn(0f, 1f)
}

private class MeltClipLookup(val found: MeltClip?, val searching: Boolean)

// only while the player can be seen: for every song with the music video background on, or [instead] of a moving cover the song doesn't have
@Composable
private fun rememberMeltVideo(preview: Boolean, instead: Boolean): MeltClipLookup {
    val none = remember { MeltClipLookup(null, false) }
    val showing = rememberStyleShowing()
    val seen by remember(showing) { derivedStateOf { showing() } }
    val always by rememberPreference(PlayVideoBackgroundKey, defaultValue = false)
    val connection = LocalPlayerConnection.current
    val context = LocalContext.current
    // a video nobody asked for is never worth someone's mobile data
    val on = always || instead && remember(context, instead) { !context.onCostlyNetwork() }
    if (preview || !seen || !on || connection == null || rememberDataSaverActive()) return none
    val track by connection.uiState.trackInfo.collectAsState()
    val metadata by connection.mediaMetadata.collectAsState()
    val lookup = rememberSongVideoLookup(
        mediaId = track.mediaId,
        title = track.title,
        artist = track.artist,
        isVideoSong = metadata?.takeIf { it.id == track.mediaId }?.isVideoSong == true,
        enabled = true,
    )
    return remember(lookup, track.mediaId) { MeltClipLookup(lookup.video?.let { MeltClip(it, track.mediaId) }, lookup.searching) }
}

@Composable
private fun MeltVideo(clip: MeltClip, carousel: SongCarousel?, modifier: Modifier) {
    val connection = LocalPlayerConnection.current ?: return
    val playing by connection.isPlaying.collectAsState()
    var up by remember(clip.mediaId) { mutableStateOf(false) }
    val fade by animateFloatAsState(if (up) 1f else 0f, tween(400), label = "meltVideo")
    YouTubeVideoBackground(
        video = clip.video,
        isPlaying = playing,
        glassState = null,
        onShowingChange = { up = it },
        modifier = modifier.graphicsLayer {
            alpha = fade * clip.shown(carousel)
        },
    )
}

// ---- a canvas that fills the phone ----

/**
 * A tap on a moving picture fills the page with it and leaves only the title at the foot, another brings the buttons back.
 * Over a canvas made for the whole page they also step aside on their own after a moment. Ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
 */
@Stable
internal class MeltRest(val away: Animatable<Float, AnimationVector1D>) {
    /** whether something moves up there that can fill the page */
    var can by mutableStateOf(false)
    /** whether it's a canvas made for the whole page */
    var whole by mutableStateOf(false)
    /** sent away by a tap: then they stay away, paused or with the menu open too */
    var asked by mutableStateOf(false)
    val gone by derivedStateOf { away.value >= 1f }
    var up by mutableStateOf(true)
    /** a finger on the bar or a button; the wait starts over once it lifts */
    var touched by mutableStateOf(false)

    fun tap() {
        asked = up
        up = !up
    }

    val watch: Modifier = Modifier.pointerInput(this) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            touched = true
            try {
                do { val event = awaitPointerEvent(PointerEventPass.Initial) } while (event.changes.any { it.pressed })
            } finally {
                touched = false
            }
        }
    }
}

@Composable
private fun rememberMeltRest(moving: String?, whole: String?, on: Boolean, held: Boolean): MeltRest {
    val rest = remember { MeltRest(Animatable(0f)) }
    val connection = LocalPlayerConnection.current
    val playing = connection?.isPlaying?.collectAsState()?.value == true
    val context = LocalContext.current
    val onTv = isTvLayout()
    // someone who can't see the buttons come and go, or has no finger to bring them back with, keeps them
    val stays = remember(context, whole) {
        onTv || context.getSystemService(android.view.accessibility.AccessibilityManager::class.java)?.isTouchExplorationEnabled == true
    }
    // a new canvas starts with everything there, so the song is always introduced
    LaunchedEffect(moving) {
        rest.can = moving != null
        rest.asked = false
        rest.up = true
    }
    LaunchedEffect(whole) { rest.whole = whole != null }
    val waits = whole != null && on && !stays && playing && !held
    LaunchedEffect(whole, waits, rest.up, rest.touched) {
        if (!waits || !rest.up || rest.touched) return@LaunchedEffect
        delay(MeltRestAfterMs)
        rest.up = false
    }
    val away = moving != null && !rest.up && (rest.asked || whole != null && !held && playing)
    LaunchedEffect(away) { rest.away.animateTo(if (away) 1f else 0f, tween(MeltRestMs, easing = FastOutSlowInEasing)) }
    // paused, or with the menu open, they're back for good and not only drawn again
    LaunchedEffect(held, playing) { if ((held || !playing) && !rest.asked) rest.up = true }
    return rest
}

private const val MeltRestAfterMs = 5_000L
private const val MeltRestMs = 420

/** the page's own touches: a tap on the picture, or anywhere but the title once the buttons are away. A button takes its own first */
@Composable
private fun Modifier.restTaps(rest: MeltRest, wordsAt: () -> Float): Modifier {
    val connection = LocalPlayerConnection.current
    val hold = LocalStyleHold.current
    val label = stringResource(if (rest.up) R.string.melt_full else R.string.melt_rest_show)
    return this
        .pointerInput(rest, connection, hold) {
            detectTapGestures(
                onTap = { at -> if (!rest.up || at.y < wordsAt()) rest.tap() },
                onDoubleTap = { connection?.togglePlayPause() },
                onLongPress = hold?.let { open -> { open() } },
            )
        }
        .semantics { onClick(label) { rest.tap(); true } }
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
private fun Colours(url: String?, reach: Dp, across: Dp, landscape: Boolean) {
    if (url == null) return
    val context = LocalContext.current
    val request = remember(context, url) { buildFallbackBlurredRequest(context, url, SoftRadius, SoftPx) }
    val size = if (landscape) Modifier.fillMaxHeight().width(reach) else Modifier.fillMaxWidth().height(reach)
    Box(Modifier.fillMaxSize()) {
        AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, modifier = size)
        // drawn out to more than twice its size, so what follows is the cover's foot and not its bright top again
        AsyncImage(
            request, contentDescription = null, contentScale = ContentScale.FillBounds,
            modifier = Modifier
                .wrapContentSize(Alignment.TopStart, unbounded = true)
                .then(if (landscape) Modifier.offset(x = reach) else Modifier.offset(y = reach))
                .then(if (landscape) Modifier.requiredHeight(across).width(reach * 2.4f) else Modifier.requiredWidth(across).height(reach * 2.4f))
                .graphicsLayer { if (landscape) scaleX = -1f else scaleY = -1f },
        )
    }
}

/** nothing to see on the cover: a tap at the very top still closes the player, and a moon only shows while the sleep timer runs */
@Composable
private fun BoxScope.TopBar(preview: Boolean, ink: MeltInk, insets: StyleInsets, landscape: Boolean, actions: StyleActions) {
    if (preview) return
    val closeLabel = stringResource(R.string.close)
    val top = insets.top + if (landscape) 4.dp else 10.dp
    Box(
        Modifier
            .align(Alignment.TopCenter)
            .padding(top = (top - 8.dp).coerceAtLeast(0.dp))
            .size(width = 120.dp, height = 32.dp)
            .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = actions.onClose)
            .semantics { contentDescription = closeLabel },
    )
    if (LocalPlayerConnection.current?.service?.sleepTimer?.isActive != true) return
    Box(Modifier.align(Alignment.TopEnd).padding(top = top - 4.dp, end = insets.end + 14.dp)) {
        PlainButton(R.drawable.re_moon, stringResource(R.string.melt_sleep), FootButton, 21.dp, ink.ink, enabled = true, dot = true) {
            actions.onOpenSheet?.invoke(SheetKind.SleepTimer)
        }
    }
}

@Composable
private fun Head(
    carousel: SongCarousel?,
    track: StyleTrack,
    ink: MeltInk,
    preview: Boolean,
    onMore: () -> Unit,
    onOpenArtist: (String) -> Unit,
) = BoxWithConstraints {
    val connection = LocalPlayerConnection.current
    val liked = connection?.uiState?.trackInfo?.collectAsState()?.value?.liked == true
    val artistId = connection?.mediaMetadata?.collectAsState()?.value?.artists?.firstOrNull()?.id
    val size = (maxWidth.value * 0.0345f).coerceIn(14.5f, 20f)
    Row(
        Modifier.fillMaxWidth().padding(start = maxWidth * SidePart, end = (maxWidth * 0.098f - HeadButton / 2).coerceAtLeast(0.dp)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f)) {
            StyleSongs(carousel, track, StyleLyrics(null, emptyList())) { song, slotModifier ->
                Column(slotModifier.fillMaxWidth()) {
                    Text(
                        song.track.title, color = ink.ink, fontSize = size.sp, lineHeight = (size * 1.27f).sp, letterSpacing = (-0.025f).em,
                        fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        song.track.artist, color = ink.soft, fontSize = size.sp, lineHeight = (size * 1.27f).sp, letterSpacing = (-0.025f).em,
                        fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.clickable(interactionSource = null, indication = null, enabled = !preview && artistId != null) { artistId?.let(onOpenArtist) },
                    )
                }
            }
        }
        Spacer(Modifier.width(10.dp))
        PlainButton(
            if (liked) R.drawable.melt_star_filled else R.drawable.melt_star, stringResource(R.string.melt_like),
            HeadButton, 20.dp, ink.ink, enabled = !preview, on = liked,
        ) { connection?.toggleLike() }
        PlainButton(R.drawable.more_horiz, stringResource(R.string.melt_more), HeadButton, 24.dp, ink.ink, enabled = !preview, onClick = onMore)
    }
}

/** the line being sung, rolling up to the next; nothing at all for a song without timed words */
@Composable
private fun LyricLine(preview: Boolean, ink: MeltInk, onClick: () -> Unit) = BoxWithConstraints {
    val side = maxWidth * SidePart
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
                .padding(vertical = 4.dp),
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
                    color = if (index < 0) ink.soft else ink.from, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth(),
                )
            }
            Icon(painterResource(R.drawable.ic_chevron_right), stringResource(R.string.lyrics), tint = ink.soft, modifier = Modifier.padding(start = 8.dp).size(18.dp))
        }
    }
}

@Composable
private fun Seek(preview: Boolean, shown: Boolean, ink: MeltInk, onQuality: () -> Unit) = BoxWithConstraints {
    val side = maxWidth * SidePart
    if (preview) StillLine(ink, side)
    else PlayerProgressSlider(active = shown, horizontalPadding = side, middle = { TrueQuality(ink, onQuality) }, line = ink.line, modifier = Modifier.fillMaxWidth())
}

/** the line and its times standing still, for the pictures of the players */
@Composable
private fun StillLine(ink: MeltInk, side: Dp) {
    Column(Modifier.fillMaxWidth().padding(horizontal = side)) {
        Canvas(Modifier.fillMaxWidth().height(LineRow)) { drawSeekLine(ink.line, 0.325f, 0f) }
        Row(Modifier.fillMaxWidth().offset(y = -ink.line.timesUp), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("0:52", style = ink.line.timeStyle, color = ink.line.times.first())
            Text("-1:49", style = ink.line.timeStyle, color = ink.line.times.last())
        }
    }
}

@Composable
private fun MeltVolume(preview: Boolean, shown: Boolean, ink: MeltInk) = BoxWithConstraints {
    val side = maxWidth * SidePart
    if (preview) Canvas(Modifier.fillMaxWidth().height(20.dp).padding(horizontal = side)) { drawSeekLine(ink.line, 0.6f, 0f) }
    else Box(Modifier.padding(horizontal = (side - VolumeRowInset).coerceAtLeast(0.dp))) { VolumeRow(listening = shown, tint = ink.from) }
}

/** what's really playing right now; a tap tells the format, the bits and the rate */
@Composable
private fun TrueQuality(ink: MeltInk, onClick: () -> Unit) {
    val connection = LocalPlayerConnection.current ?: return
    val track by connection.uiState.trackInfo.collectAsState()
    val facts by remember(track.mediaId) { connection.streamFacts(track.mediaId) }.collectAsState(initial = null)
    val format by connection.currentFormat.collectAsState(initial = null)
    val badge = facts?.let { MeltBadge.of(it, format?.takeIf { f -> f.id == track.mediaId }?.bitrate) }
    val last = remember { arrayOf(MeltBadge.Lossless) }
    if (badge != null) last[0] = badge
    AnimatedVisibility(badge != null, enter = fadeIn(tween(400)), exit = fadeOut(tween(200))) {
        QualityBadge(badge ?: last[0], ink, onClick)
    }
}

/** the sheen only runs over what's truly lossless or atmos; a good compressed stream says so quietly */
internal enum class MeltBadge(val words: Int, val shines: Boolean) {
    Atmos(R.string.melt_atmos, true),
    HiRes(R.string.melt_hires, true),
    Lossless(R.string.melt_lossless, true),
    High(R.string.melt_high, false);

    companion object {
        /** more than a cd's or a dvd's samples a second */
        private const val HiResAbove = 48_000
        // what the services call high: 256 kbps, give or take what a real file averages
        private const val HighBits = 240_000

        fun of(facts: StreamFacts, bitrate: Int?): MeltBadge? = when {
            facts.atmos -> Atmos
            facts.lossless -> if ((facts.sampleRate ?: 0) > HiResAbove) HiRes else Lossless
            // the record of the bitrate is youtube's, so it says nothing about another source's file
            !facts.fromModule && (bitrate ?: 0) >= HighBits -> High
            else -> null
        }
    }
}

// the wave, its sizes and the light running across are ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
@Composable
internal fun QualityBadge(badge: MeltBadge, ink: MeltInk, onClick: () -> Unit, at: Float? = null) {
    val quiet = Color.White.copy(alpha = 0.45f)
    val style = ink.line.timeStyle
    val shines = badge.shines
    val still = !shines || !AppMotion.enabled
    val run = if (still || at != null) null else rememberInfiniteTransition(label = "meltShine").animateFloat(
        0f, 1f, infiniteRepeatable(tween(3000, easing = LinearEasing)), label = "meltShineAt",
    )
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(CircleShape)
            .clickable(interactionSource = null, indication = RemoteFocus, role = Role.Button, onClick = onClick)
            .padding(horizontal = 9.dp),
    ) {
        if (shines) Icon(painterResource(R.drawable.melt_waves), null, tint = Color.White.copy(alpha = 0.7f), modifier = Modifier.size(width = 15.dp, height = 8.dp))
        else Icon(painterResource(R.drawable.re_headphones), null, tint = quiet, modifier = Modifier.size(13.dp))
        Text(
            stringResource(badge.words), color = if (!shines) quiet else if (still) Color.White.copy(alpha = 0.8f) else Color.White, style = style, maxLines = 1,
            modifier = Modifier.padding(start = 4.dp).then(
                if (still) Modifier else Modifier
                    .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                    .drawWithContent {
                        drawContent()
                        val band = size.width * 0.6f
                        val centre = -band + (at ?: run?.value ?: 0f) * (size.width + band * 2)
                        val base = Color.White.copy(alpha = 0.55f)
                        drawRect(
                            Brush.linearGradient(0f to base, 0.5f to Color.White, 1f to base, start = Offset(centre - band, 0f), end = Offset(centre + band, 0f)),
                            blendMode = BlendMode.SrcIn,
                        )
                    },
            ),
        )
    }
}

@Composable
private fun BigTransport(preview: Boolean, ink: MeltInk) = BoxWithConstraints {
    val connection = LocalPlayerConnection.current
    val transport = connection?.uiState?.transportState?.collectAsState()?.value
    val scope = rememberCoroutineScope()
    val previous = remember { SkipCycleState() }
    val next = remember { SkipCycleState() }
    val live = !preview && connection != null
    val shapes = rememberMeltShapes()
    val play = 72.dp
    val skip = (maxWidth * 0.096f).coerceIn(35.dp, 54.dp)
    Row(
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = (maxWidth * SkipPart - play / 2).coerceAtLeast(0.dp)),
    ) {
        RoundPress(stringResource(R.string.previous), play, enabled = live && transport?.canSkipPrevious == true, onClick = {
            scope.launch { previous.step() }
            connection?.seekToPrevious()
        }) { AnimatedSkipGlyph(cycle = previous, backwards = true, color = ink.ink, width = skip, shapes = shapes) }
        RoundPress(
            stringResource(if (transport?.isPlaying == true) R.string.pause else R.string.play), play, enabled = live,
            onClick = {
                if (transport?.playbackState == Player.STATE_ENDED) {
                    connection?.player?.seekTo(0, 0)
                    connection?.player?.playWhenReady = true
                } else connection?.togglePlayPause()
            },
        ) { AnimatedPlayGlyph(playing = transport?.isPlaying == true, color = ink.ink, height = skip * 0.82f, shapes = shapes) }
        RoundPress(stringResource(R.string.next), play, enabled = live && transport?.canSkipNext == true, onClick = {
            scope.launch { next.step() }
            connection?.seekToNext()
        }) { AnimatedSkipGlyph(cycle = next, backwards = false, color = ink.ink, width = skip, shapes = shapes) }
    }
}

/** lyrics, what it's playing on (with a friend's face when they're on the same song) and the queue */
@Composable
private fun Foot(preview: Boolean, ink: MeltInk, friendsOn: Boolean, actions: StyleActions) = BoxWithConstraints {
    val now = if (preview) OutputNow.Phone else rememberOutputNow()
    val friends = if (preview || !friendsOn) emptyList() else rememberFriendsHere()
    val context = LocalContext.current
    Box(Modifier.fillMaxWidth().padding(horizontal = (maxWidth * FootPart - FootButton / 2).coerceAtLeast(0.dp))) {
        Box(Modifier.align(Alignment.CenterStart)) {
            PlainButton(R.drawable.melt_lyrics, stringResource(R.string.lyrics), FootButton, 24.dp, ink.quiet, enabled = !preview) { actions.onLyrics?.invoke() }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.align(Alignment.Center).clip(CircleShape).background(ink.ink.copy(alpha = if (friends.isEmpty()) 0f else 0.14f)),
        ) {
            val label = stringResource(R.string.out_button, now.name.ifEmpty { stringResource(R.string.out_phone) })
            RoundPress(label, FootButton, enabled = !preview, onClick = { actions.onOpenSheet?.invoke(SheetKind.Output) }) {
                OutputIcon(now, tint = ink.quiet, size = 26.dp)
            }
            friends.take(2).forEach { friend ->
                val name = friend.profile.displayName.ifBlank { friend.profile.username }
                val here = stringResource(R.string.melt_friend_listening, name)
                Box(
                    Modifier.padding(end = 8.dp).clickable(interactionSource = null, indication = RemoteFocus, onClickLabel = here) {
                        Toast.makeText(context, here, Toast.LENGTH_SHORT).show()
                    },
                ) { Avatar(name, null, 28.dp, userId = friend.profile.id) }
            }
        }
        Box(Modifier.align(Alignment.CenterEnd)) { QueueButton(preview, ink) { actions.onQueue?.invoke() } }
    }
}

/** the connected device's name; its room is always there, so nothing jumps when something connects */
@Composable
private fun DeviceName(preview: Boolean, ink: MeltInk) {
    val now = if (preview) OutputNow.Phone else rememberOutputNow()
    AnimatedContent(now.name, transitionSpec = { fadeIn(tween(300)) togetherWith fadeOut(tween(200)) }, label = "meltDevice") { words ->
        Text(
            words, color = ink.soft, fontSize = 9.5.sp, lineHeight = 14.sp, letterSpacing = (-0.01f).em, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center,
            maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth().padding(horizontal = 40.dp),
        )
    }
}

/** the queue, with a small endless sign while more songs keep coming after it */
@Composable
private fun QueueButton(preview: Boolean, ink: MeltInk, onClick: () -> Unit) {
    val endless by rememberPreference(InfiniteQueueKey, defaultValue = true)
    Box {
        PlainButton(R.drawable.melt_queue, stringResource(R.string.queue), FootButton, 24.dp, ink.quiet, enabled = !preview, onClick = onClick)
        if (endless) Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier.align(Alignment.BottomEnd).padding(end = 5.dp, bottom = 6.dp).size(16.dp).background(Color(0xFF38343A), CircleShape),
        ) { Icon(painterResource(R.drawable.queue_endless), null, tint = Color.White.copy(alpha = 0.85f), modifier = Modifier.size(12.dp)) }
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
