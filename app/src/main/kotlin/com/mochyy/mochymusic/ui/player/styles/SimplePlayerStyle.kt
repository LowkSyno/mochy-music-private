// SimplePlayerStyle.kt

package com.mochyy.mochymusic.ui.player.styles

import android.util.LruCache
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandHorizontally
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalAppContentObscured
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.CanvasThumbnailAnimationKey
import com.mochyy.mochymusic.modules.skin.SheetKind
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.player.CanvasArtworkPlayer
import com.mochyy.mochymusic.ui.player.CarouselPictures
import com.mochyy.mochymusic.ui.player.PlayerProgressSlider
import com.mochyy.mochymusic.ui.player.SongCarousel
import com.mochyy.mochymusic.ui.player.flagship.AnimatedPlayGlyph
import com.mochyy.mochymusic.ui.player.flagship.AnimatedSkipGlyph
import com.mochyy.mochymusic.ui.player.flagship.SkipCycleState
import com.mochyy.mochymusic.ui.player.output.OutputIcon
import com.mochyy.mochymusic.ui.player.output.OutputNow
import com.mochyy.mochymusic.ui.player.output.rememberOutputNow
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberDataSaverActive
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.abs
import kotlinx.coroutines.launch

// ---- Simple ------------------------------------------------------------------------------
//
// a plain player: one flat colour from the cover, the cover itself nearly as wide as the screen, the title with its heart,
// the five usual buttons with nothing behind them, the seek bar under those, and a last row for devices, lyrics, the queue
// and the menu. a song's animated cover plays too: a tall one fills the page with the still cover small beside the title,
// any other plays in the cover's place

private val Side = 24.dp
/** the cover keeps closer to the edges than the words do */
private val CoverSide = 14.dp
private val CoverShape = RoundedCornerShape(16.dp)
private val SmallCoverShape = RoundedCornerShape(8.dp)
private val SmallCover = 48.dp

// a video narrower than this is made for a whole phone screen, not for a square
private const val TallRatio = 0.7f
private const val CanvasFadeMs = 400

// the shape of each canvas seen this run, so one played before opens in the right place at once
private val knownTall = LruCache<String, Boolean>(64)

/** the playing song's animated cover: where it goes and how far it has faded in, 0 until its first frame is up */
internal class SimpleCanvas(val url: String, private val mediaId: String, /** another cut of the same clip, for when this one won't play */ val spare: String? = null) {
    /** one of spotify's, made to fill a whole phone */
    val pageSized = url.contains("canvaz", ignoreCase = true) || url.contains(".cnvs.", ignoreCase = true)

    // spotify's canvases are always tall, the others say so once their first frame is in
    var tall by mutableStateOf(knownTall[url] ?: pageSized)
        private set
    var ready by mutableStateOf(false)
    val fade = Animatable(0f)

    fun shaped(ratio: Float) {
        tall = ratio < TallRatio
        knownTall.put(url, tall)
    }

    /** how much of it shows while a finger drags its song away */
    fun shown(carousel: SongCarousel?): Float {
        if (carousel == null) return fade.value
        val offset = offset(carousel)
        return fade.value * (1f - abs(offset)).coerceIn(0f, 1f)
    }

    // a row that knows the playing song under another id (a stand-in upload) still has it in the middle
    fun offset(carousel: SongCarousel?): Float = if (carousel == null) 0f else carousel.offsetOfSong(mediaId) ?: carousel.playingOffset
}

// null while the player can't be seen, so nothing decodes under the mini player or the lyrics, and while animated covers are off
@Composable
internal fun rememberSimpleCanvas(preview: Boolean): SimpleCanvas? = rememberCanvasLookup(preview).canvas

/** [none] once the sources were asked and had nothing, not while covers are off or still being looked for */
@Immutable
internal class CanvasLookup(val canvas: SimpleCanvas?, val none: Boolean)

private val NoLookup = CanvasLookup(null, none = false)

/** [portrait] takes the taller cut of a clip where the source has both */
@Composable
internal fun rememberCanvasLookup(preview: Boolean, portrait: Boolean = false): CanvasLookup {
    val showing = rememberStyleShowing()
    val obscured = LocalAppContentObscured.current
    val seen by remember(showing, obscured) { derivedStateOf { showing() && !obscured.value } }
    val connection = LocalPlayerConnection.current
    if (preview || !seen || connection == null) return NoLookup
    val track by connection.uiState.trackInfo.collectAsState()
    val metadata by connection.mediaMetadata.collectAsState()
    val animatedCovers by rememberPreference(CanvasThumbnailAnimationKey, defaultValue = true)
    val on = animatedCovers && !rememberDataSaverActive()
    val found = rememberAnimatedCover(
        mediaId = track.mediaId,
        title = track.title,
        artist = track.artist,
        durationSec = metadata?.takeIf { it.id == track.mediaId }?.duration?.takeIf { it > 0 },
        enabled = on,
    )
    val url = found.tall?.takeIf { portrait } ?: found.url ?: return remember(on, found) { CanvasLookup(null, none = on && !found.searching) }
    val canvas = remember(url, track.mediaId) { SimpleCanvas(url, track.mediaId, spare = found.url?.takeIf { it != url }) }
    LaunchedEffect(canvas, canvas.ready) { canvas.fade.animateTo(if (canvas.ready) 1f else 0f, tween(CanvasFadeMs)) }
    return remember(canvas) { CanvasLookup(canvas, none = false) }
}

@Composable
internal fun CanvasVideo(canvas: SimpleCanvas, modifier: Modifier) {
    key(canvas) {
        CanvasArtworkPlayer(
            primaryUrl = canvas.url,
            fallbackUrl = canvas.spare,
            isPlaying = true,
            onReadyChange = { canvas.ready = it },
            onAspectRatio = canvas::shaped,
            modifier = modifier,
        )
    }
}

// the whole page, dark enough at the top and behind the buttons for white words on any video
@Composable
private fun BoxScope.PageCanvas(canvas: SimpleCanvas, carousel: SongCarousel?) {
    Box(Modifier.matchParentSize().graphicsLayer { alpha = canvas.shown(carousel) }) {
        CanvasVideo(canvas, Modifier.fillMaxSize())
        Box(
            Modifier.fillMaxSize().drawBehind {
                drawRect(
                    Brush.verticalGradient(
                        0f to Color.Black.copy(alpha = 0.5f),
                        0.2f to Color.Black.copy(alpha = 0.08f),
                        0.5f to Color.Black.copy(alpha = 0.12f),
                        0.82f to Color.Black.copy(alpha = 0.78f),
                        1f to Color.Black.copy(alpha = 0.86f),
                    ),
                )
            },
        )
    }
}

@Composable
internal fun SimplePlayerStyle(actions: StyleActions, modifier: Modifier, preview: Boolean) {
    val tones = rememberStyleTones()
    val track = rememberStyleTrack()
    val r = rememberResponsive()
    val carousel = rememberStyleCarousel(preview)
    val showing = rememberStyleShowing()
    val shown by remember(showing) { derivedStateOf { showing() } }
    val top by animateColorAsState(tones.remaining, tween(500), label = "simplePlayerTop")
    val canvas = rememberSimpleCanvas(preview)

    StyleFrame(
        preview = preview,
        modifier = modifier,
        tones = tones,
        background = {
            Box(
                Modifier.fillMaxSize().drawBehind {
                    // flat, with only enough shade at the foot to rest the buttons on
                    drawRect(top)
                    drawRect(Brush.verticalGradient(0.45f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.16f)))
                },
            )
        },
    ) { landscape, menuOpen, setMenuOpen ->
        // a page on its side has no room for a tall video, so there it plays in the cover, cut square
        val pageCanvas = canvas?.takeIf { it.tall && !landscape }
        val coverCanvas = canvas.takeIf { pageCanvas == null }
        val overVideo = pageCanvas?.ready == true
        if (pageCanvas != null) PageCanvas(pageCanvas, carousel)
        val insets = styleInsets(landscape)
        val gripTop = insets.top + if (landscape) 4.dp else 10.dp
        val foot = insets.bottom + 10.dp
        val end = if (landscape) insets.end + Side else insets.end + Side - LastRowInset
        if (landscape) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(start = insets.start + Side, end = insets.end + Side, top = gripTop + 10.dp, bottom = foot),
            ) {
                Box(Modifier.fillMaxHeight(), contentAlignment = Alignment.Center) {
                    Cover(carousel, track, coverCanvas, Modifier.fillMaxHeight(0.92f).aspectRatio(1f))
                }
                Spacer(Modifier.width(32.dp))
                Column(Modifier.weight(1f)) {
                    Spacer(Modifier.weight(1f))
                    TitleRow(carousel, track, tones, r, preview, smallCover = false, Modifier)
                    Transport(preview, r, tones, side = 0.dp)
                    SeekRow(preview, shown, tones, side = 0.dp)
                    Spacer(Modifier.weight(1f))
                    LastRow(preview, tones, actions, side = 0.dp)
                }
            }
        } else {
            // the cover takes what the rest leaves it, up to the page's width, and a taller page shares its spare room out between them all
            Column(
                verticalArrangement = Arrangement.SpaceBetween,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(start = insets.start, end = insets.end, top = gripTop + 18.dp, bottom = foot),
            ) {
                Spacer(Modifier)
                BoxWithConstraints(
                    contentAlignment = Alignment.TopCenter,
                    modifier = Modifier.weight(1f, fill = false).fillMaxWidth().padding(horizontal = CoverSide),
                ) {
                    Cover(
                        carousel, track, coverCanvas,
                        Modifier.size(minOf(maxWidth, maxHeight, 520.dp)).graphicsLayer { alpha = 1f - (pageCanvas?.shown(carousel) ?: 0f) },
                    )
                }
                TitleRow(carousel, track, tones, r, preview, smallCover = overVideo, Modifier.padding(horizontal = Side).padding(top = 14.dp))
                Box(Modifier.padding(vertical = 8.dp)) { Transport(preview, r, tones, side = Side) }
                Column { SeekRow(preview, shown, tones, side = Side) }
                LastRow(preview, tones, actions, side = Side)
            }
        }

        // the way down: a small grip over the cover, for a tap or a screen reader; pulling the page down works too
        val closeLabel = stringResource(R.string.close)
        Box(
            contentAlignment = Alignment.TopCenter,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = (gripTop - 8.dp).coerceAtLeast(0.dp))
                .size(width = 96.dp, height = 26.dp)
                .clickable(interactionSource = null, indication = null, enabled = !preview, role = Role.Button, onClick = actions.onClose)
                .semantics { contentDescription = closeLabel },
        ) {
            Box(Modifier.padding(top = 8.dp).size(width = 36.dp, height = 4.dp).background(tones.ink.copy(alpha = 0.34f), CircleShape))
        }
        val more = remember(tones.inkSoft) { ChevronArt(R.drawable.more_horiz, R.drawable.close, LastButton, CircleShape, tones.inkSoft, 0.5f, turns = false, ring = null) }
        StyleMenu(
            open = menuOpen, onOpenChange = setMenuOpen,
            // no filled circle behind it: it's the last button of the last row
            tones = tones, buttonTones = tones.copy(chip = Color.Transparent), actions = actions,
            atBottom = true,
            end = end, edge = foot,
            buttonSize = LastButton,
            queue = true,
            chevron = more,
        )
    }
}

@Composable
private fun Cover(carousel: SongCarousel?, track: StyleTrack, canvas: SimpleCanvas?, modifier: Modifier) {
    Box(modifier) {
        CarouselPictures(
            carousel = carousel,
            fallbackUrl = track.artwork,
            modifier = Modifier.fillMaxSize(),
            parallax = 0f,
            cardShape = { CoverShape },
            cardGap = with(androidx.compose.ui.platform.LocalDensity.current) { CoverSide.toPx() }.let { gap -> { _: Float -> gap } },
        ) { url, pictureModifier -> Still(url, pictureModifier) }
        // the animated cover lies over its own song's still one and slides along with it
        if (canvas != null) CanvasVideo(
            canvas,
            Modifier.fillMaxSize().graphicsLayer {
                val offset = canvas.offset(carousel)
                alpha = if (abs(offset) >= 1f) 0f else canvas.fade.value
                translationX = (offset ?: 0f) * (size.width + CoverSide.toPx())
                shape = CoverShape
                clip = true
            },
        )
    }
}

// still a square of its own while the cover loads, or when the song has none
@Composable
private fun Still(url: String?, modifier: Modifier, small: Boolean = false) {
    Box(modifier.clip(if (small) SmallCoverShape else CoverShape).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.music_note), null, tint = Color.White.copy(alpha = 0.3f), modifier = Modifier.fillMaxSize(0.28f))
        if (url != null) AsyncImage(url, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

@Composable
private fun TitleRow(carousel: SongCarousel?, track: StyleTrack, tones: StyleTones, r: Responsive, preview: Boolean, smallCover: Boolean, modifier: Modifier) {
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        AnimatedVisibility(smallCover, enter = fadeIn(tween(CanvasFadeMs)) + expandHorizontally(tween(CanvasFadeMs)), exit = fadeOut(tween(200)) + shrinkHorizontally(tween(200))) {
            Still(track.artwork, Modifier.padding(end = 12.dp).size(SmallCover), small = true)
        }
        Box(Modifier.weight(1f)) {
            StyleSongs(carousel, track, StyleLyrics(null, emptyList())) { song, slotModifier ->
                Column(slotModifier.fillMaxWidth()) {
                    Text(
                        song.track.title, color = tones.ink, fontSize = r.sp(0.056f, 18f, 26f), fontWeight = FontWeight.Bold,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(2.dp))
                    Text(
                        song.track.artist, color = tones.inkSoft, fontSize = r.sp(0.04f, 14f, 18f), fontWeight = FontWeight.Medium,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        val connection = LocalPlayerConnection.current
        val liked = connection?.uiState?.trackInfo?.collectAsState()?.value?.liked == true
        Spacer(Modifier.width(12.dp))
        PlainButton(
            if (liked) R.drawable.favorite else R.drawable.favorite_border,
            stringResource(R.string.action_like), 40.dp, 21.dp, tones.ink, enabled = !preview, on = liked, round = true,
        ) { connection?.toggleLike() }
    }
}

/** a last row button's touch area, and how far its icon sits inside it */
private val LastButton = 44.dp
private val LastRowInset = 11.dp

/** the five usual buttons, just their shapes */
@Composable
private fun Transport(preview: Boolean, r: Responsive, tones: StyleTones, side: Dp) {
    val connection = LocalPlayerConnection.current
    val transport = connection?.uiState?.transportState?.collectAsState()?.value
    val scope = rememberCoroutineScope()
    val previous = remember { SkipCycleState() }
    val next = remember { SkipCycleState() }
    val live = !preview && connection != null
    val play = r.dp(0.19f, 60.dp, 80.dp)
    val skip = play * 0.46f
    Row(
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
        // the outer icons line up with the words' edges, not their touch areas
        modifier = Modifier.fillMaxWidth().padding(horizontal = (side - 10.dp).coerceAtLeast(0.dp)),
    ) {
        PlainButton(R.drawable.shuffle, stringResource(R.string.shuffle), 44.dp, 22.dp, tones.ink, enabled = live, dim = transport?.shuffleModeEnabled != true, dot = transport?.shuffleModeEnabled == true) {
            connection?.toggleShuffle()
        }
        RoundPress(stringResource(R.string.previous), 60.dp, enabled = live && transport?.canSkipPrevious == true, onClick = {
            scope.launch { previous.step() }
            connection?.seekToPrevious()
        }) { AnimatedSkipGlyph(cycle = previous, backwards = true, color = tones.ink, width = skip) }
        RoundPress(
            stringResource(if (transport?.isPlaying == true) R.string.pause else R.string.play), play,
            enabled = live,
            onClick = {
                if (transport?.playbackState == Player.STATE_ENDED) {
                    connection?.player?.seekTo(0, 0)
                    connection?.player?.playWhenReady = true
                } else connection?.togglePlayPause()
            },
        ) { AnimatedPlayGlyph(playing = transport?.isPlaying == true, color = tones.ink, height = play * 0.54f) }
        RoundPress(stringResource(R.string.next), 60.dp, enabled = live && transport?.canSkipNext == true, onClick = {
            scope.launch { next.step() }
            connection?.seekToNext()
        }) { AnimatedSkipGlyph(cycle = next, backwards = false, color = tones.ink, width = skip) }
        val repeat = transport?.repeatMode ?: Player.REPEAT_MODE_OFF
        PlainButton(
            if (repeat == Player.REPEAT_MODE_ONE) R.drawable.repeat_one else R.drawable.repeat,
            stringResource(R.string.repeat), 44.dp, 22.dp, tones.ink, enabled = live,
            dim = repeat == Player.REPEAT_MODE_OFF, dot = repeat != Player.REPEAT_MODE_OFF,
        ) { connection?.toggleRepeat() }
    }
}

/** the times, and the bar under them */
@Composable
private fun SeekRow(preview: Boolean, shown: Boolean, tones: StyleTones, side: Dp) {
    if (preview) {
        // a card shows the bar still
        Box(Modifier.padding(horizontal = side, vertical = 18.dp).fillMaxWidth().height(3.dp).background(tones.ink.copy(alpha = 0.3f), CircleShape)) {
            Box(Modifier.fillMaxWidth(0.35f).fillMaxHeight().background(tones.ink, CircleShape))
        }
    } else {
        PlayerProgressSlider(active = shown, horizontalPadding = side, timesOnTop = true, modifier = Modifier.fillMaxWidth())
    }
}

/** devices at the left, then lyrics, the queue and room for the menu, whose button lies over this end */
@Composable
private fun LastRow(preview: Boolean, tones: StyleTones, actions: StyleActions, side: Dp) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().height(LastButton).padding(start = (side - LastRowInset).coerceAtLeast(0.dp), end = if (side > LastRowInset) side - LastRowInset else 0.dp),
    ) {
        // what it's playing on, with its name while that isn't the phone; a tap switches, casts and changes the volume
        val now = if (preview) OutputNow.Phone else rememberOutputNow()
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.weight(1f)) {
            RoundPress(
                stringResource(R.string.out_button, now.name.ifEmpty { stringResource(R.string.out_phone) }), LastButton, enabled = !preview,
                onClick = { actions.onOpenSheet?.invoke(SheetKind.Output) },
            ) { OutputIcon(now, tones.inkSoft, 22.dp) }
            if (!now.onPhone) Text(
                now.name, color = tones.inkSoft, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = 2.dp, end = 8.dp),
            )
        }
        PlainButton(R.drawable.lyrics, stringResource(R.string.lyrics), LastButton, 21.dp, tones.inkSoft, enabled = !preview) { actions.onLyrics?.invoke() }
        Spacer(Modifier.width(4.dp))
        PlainButton(R.drawable.queue_music, stringResource(R.string.queue), LastButton, 23.dp, tones.inkSoft, enabled = !preview) { actions.onQueue?.invoke() }
        Spacer(Modifier.width(4.dp + LastButton))
    }
}

/** an icon with nothing behind it; [dim] while it's off, with a small dot under it while it's on */
@Composable
internal fun PlainButton(
    @DrawableRes icon: Int,
    label: String,
    size: Dp,
    glyph: Dp,
    tint: Color,
    enabled: Boolean,
    on: Boolean = false,
    dim: Boolean = false,
    dot: Boolean = false,
    /** on a quiet circle of its own */
    round: Boolean = false,
    onClick: () -> Unit,
) {
    val pop by animateFloatAsState(if (on) 1.08f else 1f, spring(dampingRatio = 0.4f, stiffness = 600f), label = "plainPop")
    RoundPress(label, size, enabled, fill = if (round) tint.copy(alpha = 0.13f) else null, onClick = onClick) {
        Icon(
            painterResource(icon), contentDescription = null, tint = tint,
            modifier = Modifier.size(glyph).graphicsLayer {
                scaleX = pop
                scaleY = pop
                alpha = if (dim) 0.6f else 1f
            },
        )
        if (dot) Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 4.dp).size(4.dp).background(tint, CircleShape))
    }
}

@Composable
internal fun RoundPress(
    label: String,
    size: Dp,
    enabled: Boolean,
    fill: Color? = null,
    onClick: () -> Unit,
    content: @Composable BoxScope.() -> Unit,
) {
    val press = remember { MutableInteractionSource() }
    val haptics = LocalMochyHaptics.current
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(size)
            .pressBounce(press, pressedScale = 0.9f)
            .clip(CircleShape)
            .then(if (fill != null) Modifier.background(fill) else Modifier)
            .clickable(interactionSource = press, indication = RemoteFocus, enabled = enabled, role = Role.Button) {
                haptics.play(HapticCue.TAP)
                onClick()
            }
            .semantics {
                contentDescription = label
                role = Role.Button
            },
        content = content,
    )
}
