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
import androidx.compose.ui.text.style.TextAlign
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
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.utils.rememberDataSaverActive
import com.mochyy.mochymusic.utils.rememberPreference
import kotlin.math.abs
import kotlinx.coroutines.launch

// ---- Simple ------------------------------------------------------------------------------
//
// a plain player: one colour from the cover sinking to near black, a square cover, the title with its heart, the seek bar,
// the five usual buttons, and a last row for lyrics, devices, share and the queue. a song's animated cover plays too: a tall
// one fills the page with the still cover small beside the title, any other plays in the cover's place

private val Side = 24.dp
private val PlainBottom = Color(0xFF121212)
private val CoverShape = RoundedCornerShape(8.dp)
private val SmallCover = 48.dp

// a video narrower than this is made for a whole phone screen, not for a square
private const val TallRatio = 0.7f
private const val CanvasFadeMs = 400

// the shape of each canvas seen this run, so one played before opens in the right place at once
private val knownTall = LruCache<String, Boolean>(64)

/** the playing song's animated cover: where it goes and how far it has faded in, 0 until its first frame is up */
private class SimpleCanvas(val url: String, private val mediaId: String) {
    // spotify's canvases are always tall, the others say so once their first frame is in
    var tall by mutableStateOf(knownTall[url] ?: url.contains("canvaz", ignoreCase = true))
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
        val offset = carousel.offsetOfSong(mediaId) ?: return 0f
        return fade.value * (1f - abs(offset)).coerceIn(0f, 1f)
    }

    fun offset(carousel: SongCarousel?): Float? = if (carousel == null) 0f else carousel.offsetOfSong(mediaId)
}

// null while the player can't be seen, so nothing decodes under the mini player or the lyrics, and while animated covers are off
@Composable
private fun rememberSimpleCanvas(preview: Boolean): SimpleCanvas? {
    val showing = rememberStyleShowing()
    val obscured = LocalAppContentObscured.current
    val seen by remember(showing, obscured) { derivedStateOf { showing() && !obscured.value } }
    val connection = LocalPlayerConnection.current
    if (preview || !seen || connection == null) return null
    val track by connection.uiState.trackInfo.collectAsState()
    val metadata by connection.mediaMetadata.collectAsState()
    val animatedCovers by rememberPreference(CanvasThumbnailAnimationKey, defaultValue = true)
    val found = rememberAnimatedCover(
        mediaId = track.mediaId,
        title = track.title,
        artist = track.artist,
        durationSec = metadata?.takeIf { it.id == track.mediaId }?.duration?.takeIf { it > 0 },
        enabled = animatedCovers && !rememberDataSaverActive(),
    )
    val url = found.url ?: return null
    val canvas = remember(url, track.mediaId) { SimpleCanvas(url, track.mediaId) }
    LaunchedEffect(canvas, canvas.ready) { canvas.fade.animateTo(if (canvas.ready) 1f else 0f, tween(CanvasFadeMs)) }
    return canvas
}

@Composable
private fun CanvasVideo(canvas: SimpleCanvas, modifier: Modifier) {
    key(canvas) {
        CanvasArtworkPlayer(
            primaryUrl = canvas.url,
            fallbackUrl = null,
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
                    drawRect(Brush.verticalGradient(0f to top, 0.78f to PlainBottom, 1f to PlainBottom))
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
        val button = 40.dp
        val headerTop = insets.top + if (landscape) 10.dp else 18.dp
        if (landscape) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(start = insets.start + Side, end = insets.end + Side, top = headerTop, bottom = insets.bottom + 14.dp),
            ) {
                Box(Modifier.fillMaxHeight(), contentAlignment = Alignment.Center) {
                    Cover(carousel, track, coverCanvas, Modifier.fillMaxHeight(0.92f).aspectRatio(1f))
                }
                Spacer(Modifier.width(32.dp))
                Column(Modifier.weight(1f)) {
                    Spacer(Modifier.height(button))
                    Spacer(Modifier.weight(1f))
                    TitleRow(carousel, track, tones, r, preview, smallCover = false, Modifier)
                    Controls(preview, shown, r, tones, actions, side = 0.dp)
                    Spacer(Modifier.weight(1f))
                }
            }
        } else {
            Column(
                Modifier
                    .fillMaxSize()
                    .padding(start = insets.start, end = insets.end, top = headerTop + button, bottom = insets.bottom + 14.dp),
            ) {
                BoxWithConstraints(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = Side, vertical = 16.dp),
                ) {
                    // as wide as the page, unless a short screen leaves less room than that
                    Cover(
                        carousel, track, coverCanvas,
                        Modifier.size(minOf(maxWidth, maxHeight, 520.dp)).graphicsLayer { alpha = 1f - (pageCanvas?.shown(carousel) ?: 0f) },
                    )
                }
                TitleRow(carousel, track, tones, r, preview, smallCover = overVideo, Modifier.padding(horizontal = Side))
                Controls(preview, shown, r, tones, actions, side = Side)
            }
        }

        // the way down, and what it's playing from
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = insets.start + 14.dp, end = insets.end + 14.dp, top = headerTop)
                .height(button),
        ) {
            PlainButton(R.drawable.expand_more, stringResource(R.string.close), button, 28.dp, tones.ink, enabled = !preview, onClick = actions.onClose)
            Text(
                text = track.album,
                color = tones.ink,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
            )
            // the menu's button lies over this end
            Spacer(Modifier.width(button))
        }
        StyleMenu(
            open = menuOpen, onOpenChange = setMenuOpen,
            // no filled circle behind it: it's one more plain button of the header
            tones = tones, buttonTones = tones.copy(chip = Color.Transparent), actions = actions,
            atBottom = false,
            end = 14.dp + insets.end, edge = headerTop,
            buttonSize = button,
            queue = true,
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
            cardGap = Side,
        ) { url, pictureModifier -> Still(url, pictureModifier) }
        // the animated cover lies over its own song's still one and slides along with it
        if (canvas != null) CanvasVideo(
            canvas,
            Modifier.fillMaxSize().graphicsLayer {
                val offset = canvas.offset(carousel)
                alpha = if (offset == null || abs(offset) >= 1f) 0f else canvas.fade.value
                translationX = (offset ?: 0f) * (size.width + Side.toPx())
                shape = CoverShape
                clip = true
            },
        )
    }
}

// still a square of its own while the cover loads, or when the song has none
@Composable
private fun Still(url: String?, modifier: Modifier) {
    Box(modifier.clip(CoverShape).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.music_note), null, tint = Color.White.copy(alpha = 0.3f), modifier = Modifier.fillMaxSize(0.28f))
        if (url != null) AsyncImage(url, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

@Composable
private fun TitleRow(carousel: SongCarousel?, track: StyleTrack, tones: StyleTones, r: Responsive, preview: Boolean, smallCover: Boolean, modifier: Modifier) {
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        AnimatedVisibility(smallCover, enter = fadeIn(tween(CanvasFadeMs)) + expandHorizontally(tween(CanvasFadeMs)), exit = fadeOut(tween(200)) + shrinkHorizontally(tween(200))) {
            Still(track.artwork, Modifier.padding(end = 12.dp).size(SmallCover))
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
            stringResource(R.string.action_like), 44.dp, 26.dp, tones.ink, enabled = !preview, on = liked,
        ) { connection?.toggleLike() }
    }
}

@Composable
private fun Controls(preview: Boolean, shown: Boolean, r: Responsive, tones: StyleTones, actions: StyleActions, side: Dp) {
    if (preview) {
        // a card shows the bar still
        Box(Modifier.padding(horizontal = side, vertical = 18.dp).fillMaxWidth().height(3.dp).background(tones.ink.copy(alpha = 0.3f), CircleShape)) {
            Box(Modifier.fillMaxWidth(0.35f).fillMaxHeight().background(tones.ink, CircleShape))
        }
    } else {
        Spacer(Modifier.height(6.dp))
        PlayerProgressSlider(active = shown, horizontalPadding = side, modifier = Modifier.fillMaxWidth())
    }
    val connection = LocalPlayerConnection.current
    val transport = connection?.uiState?.transportState?.collectAsState()?.value
    val scope = rememberCoroutineScope()
    val previous = remember { SkipCycleState() }
    val next = remember { SkipCycleState() }
    val live = !preview && connection != null
    val play = r.dp(0.165f, 56.dp, 72.dp)
    val skip = play * 0.42f
    Row(
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
        // the outer glyphs line up with the cover's edges, not their touch areas
        modifier = Modifier.fillMaxWidth().padding(horizontal = (side - 10.dp).coerceAtLeast(0.dp)),
    ) {
        PlainButton(R.drawable.shuffle, stringResource(R.string.shuffle), 44.dp, 22.dp, tones.ink, enabled = live, dim = transport?.shuffleModeEnabled != true, dot = transport?.shuffleModeEnabled == true) {
            connection?.toggleShuffle()
        }
        RoundPress(stringResource(R.string.previous), 52.dp, enabled = live && transport?.canSkipPrevious == true, onClick = {
            scope.launch { previous.step() }
            connection?.seekToPrevious()
        }) { AnimatedSkipGlyph(cycle = previous, backwards = true, color = tones.ink, width = skip) }
        RoundPress(
            stringResource(if (transport?.isPlaying == true) R.string.pause else R.string.play), play,
            enabled = live, filled = true,
            onClick = {
                if (transport?.playbackState == Player.STATE_ENDED) {
                    connection?.player?.seekTo(0, 0)
                    connection?.player?.playWhenReady = true
                } else connection?.togglePlayPause()
            },
        ) { AnimatedPlayGlyph(playing = transport?.isPlaying == true, color = Color(0xFF101010), height = play * 0.4f) }
        RoundPress(stringResource(R.string.next), 52.dp, enabled = live && transport?.canSkipNext == true, onClick = {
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
    Spacer(Modifier.height(10.dp))
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().padding(horizontal = (side - 10.dp).coerceAtLeast(0.dp)),
    ) {
        PlainButton(R.drawable.cast, stringResource(R.string.devices_title), 44.dp, 20.dp, tones.inkSoft, enabled = !preview) { actions.onOpenSheet?.invoke(SheetKind.Devices) }
        Spacer(Modifier.weight(1f))
        PlainButton(R.drawable.lyrics, stringResource(R.string.lyrics), 44.dp, 20.dp, tones.inkSoft, enabled = !preview) { actions.onLyrics?.invoke() }
        Spacer(Modifier.width(6.dp))
        PlainButton(R.drawable.share, stringResource(R.string.share), 44.dp, 20.dp, tones.inkSoft, enabled = !preview) { actions.onOpenSheet?.invoke(SheetKind.Share) }
        Spacer(Modifier.width(6.dp))
        PlainButton(R.drawable.queue_music, stringResource(R.string.queue), 44.dp, 22.dp, tones.inkSoft, enabled = !preview) { actions.onQueue?.invoke() }
    }
}

/** an icon with nothing behind it; [dim] while it's off, with a small dot under it while it's on */
@Composable
private fun PlainButton(
    @DrawableRes icon: Int,
    label: String,
    size: Dp,
    glyph: Dp,
    tint: Color,
    enabled: Boolean,
    on: Boolean = false,
    dim: Boolean = false,
    dot: Boolean = false,
    onClick: () -> Unit,
) {
    val pop by animateFloatAsState(if (on) 1.08f else 1f, spring(dampingRatio = 0.4f, stiffness = 600f), label = "plainPop")
    RoundPress(label, size, enabled, onClick = onClick) {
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
private fun RoundPress(
    label: String,
    size: Dp,
    enabled: Boolean,
    filled: Boolean = false,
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
            .then(if (filled) Modifier.background(Color.White) else Modifier)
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
