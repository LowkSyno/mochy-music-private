// SimplePlayerStyle.kt

package com.mochyy.mochymusic.ui.player.styles

import androidx.annotation.DrawableRes
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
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
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.modules.skin.SheetKind
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.player.CarouselPictures
import com.mochyy.mochymusic.ui.player.PlayerProgressSlider
import com.mochyy.mochymusic.ui.player.SongCarousel
import com.mochyy.mochymusic.ui.player.flagship.AnimatedPlayGlyph
import com.mochyy.mochymusic.ui.player.flagship.AnimatedSkipGlyph
import com.mochyy.mochymusic.ui.player.flagship.SkipCycleState
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import kotlinx.coroutines.launch

// ---- Simple ------------------------------------------------------------------------------
//
// the player with nothing moving behind it: one plain colour from the cover sinking to near black, a square cover,
// the title with its heart, the seek bar, the five usual buttons, and a last row for lyrics, devices, share and the queue

private val Side = 24.dp
private val PlainBottom = Color(0xFF121212)
private val CoverShape = RoundedCornerShape(8.dp)

@Composable
internal fun SimplePlayerStyle(actions: StyleActions, modifier: Modifier, preview: Boolean) {
    val tones = rememberStyleTones()
    val track = rememberStyleTrack()
    val r = rememberResponsive()
    val carousel = rememberStyleCarousel(preview)
    val showing = rememberStyleShowing()
    val shown by remember(showing) { derivedStateOf { showing() } }
    val top by animateColorAsState(tones.remaining, tween(500), label = "simplePlayerTop")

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
                    Cover(carousel, track, Modifier.fillMaxHeight(0.92f).aspectRatio(1f))
                }
                Spacer(Modifier.width(32.dp))
                Column(Modifier.weight(1f)) {
                    Spacer(Modifier.height(button))
                    Spacer(Modifier.weight(1f))
                    TitleRow(carousel, track, tones, r, preview, Modifier)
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
                    Cover(carousel, track, Modifier.size(minOf(maxWidth, maxHeight, 520.dp)))
                }
                TitleRow(carousel, track, tones, r, preview, Modifier.padding(horizontal = Side))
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
private fun Cover(carousel: SongCarousel?, track: StyleTrack, modifier: Modifier) {
    CarouselPictures(
        carousel = carousel,
        fallbackUrl = track.artwork,
        modifier = modifier,
        parallax = 0f,
        cardShape = { CoverShape },
        cardGap = Side,
    ) { url, pictureModifier ->
        // still a square of its own while the cover loads, or when the song has none
        Box(pictureModifier.clip(CoverShape).background(Color.White.copy(alpha = 0.08f)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.music_note), null, tint = Color.White.copy(alpha = 0.3f), modifier = Modifier.fillMaxSize(0.28f))
            if (url != null) AsyncImage(url, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
    }
}

@Composable
private fun TitleRow(carousel: SongCarousel?, track: StyleTrack, tones: StyleTones, r: Responsive, preview: Boolean, modifier: Modifier) {
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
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
    content: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit,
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
