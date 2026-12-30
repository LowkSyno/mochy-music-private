// MeltMenu.kt

package com.mochyy.mochymusic.ui.player.styles

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.media3.common.Player
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadRequest
import androidx.media3.exoplayer.offline.DownloadService
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalDownloadUtil
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.BestPartModeKey
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.modules.skin.SheetKind
import com.mochyy.mochymusic.playback.ExoDownloadService
import com.mochyy.mochymusic.podcasts.Podcasts
import com.mochyy.mochymusic.ui.component.AppSwitch
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.player.buildFallbackBlurredRequest
import com.mochyy.mochymusic.ui.player.menu.rememberSleepLabel
import com.mochyy.mochymusic.ui.screens.recap.replayStartMs
import com.mochyy.mochymusic.ui.screens.settings.MovingCoversRoute
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch

// ---- Melt's menu ---------------------------------------------------------------------------
//
// one frosted card by the ⋯: the everyday buttons on top, the song's own rows in short groups, and the player's switches
// a page further in. The card's look and its rows are ported from BitChord by TeamBitChord (GPL v3):
// https://github.com/TeamBitChord/BitChord

private val CardShape = RoundedCornerShape(30.dp)
private val CardFill = Color(0xFF1C1C1E)
private val Words = Color.White.copy(alpha = 0.88f)
private val QuietWords = Color.White.copy(alpha = 0.58f)
private val Pressed = Color.White.copy(alpha = 0.10f)

@Composable
internal fun BoxScope.MeltMenu(
    open: Boolean,
    onOpenChange: (Boolean) -> Unit,
    actions: StyleActions,
    insets: StyleInsets,
    artwork: String?,
    /** the player's own switches, on the card's second page */
    options: List<StyleMenuExtra>,
) {
    val reveal = remember { Animatable(0f) }
    LaunchedEffect(open) {
        if (open) reveal.animateTo(1f, spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = 600f))
        else reveal.animateTo(0f, tween(170, easing = FastOutSlowInEasing))
    }
    val there by remember(reveal) { derivedStateOf { reveal.value > 0.001f } }
    if (!open && !there) return
    var onOptions by remember { mutableStateOf(false) }
    if (open) BackHandler { if (onOptions) onOptions = false else onOpenChange(false) }
    BoxWithConstraints(
        Modifier
            .matchParentSize()
            .drawBehind { drawRect(Color.Black.copy(alpha = 0.34f * reveal.value.coerceIn(0f, 1f))) }
            .pointerInput(Unit) { detectTapGestures { onOpenChange(false) } }
            // a swipe over the open card stays here, instead of changing the song or pulling the player down behind it
            .pointerInput(Unit) { detectDragGestures { change, _ -> change.consume() } },
    ) {
        val room = maxHeight - insets.top - insets.bottom - 20.dp
        Box(
            Modifier
                .align(Alignment.BottomEnd)
                .padding(end = insets.end + 12.dp, bottom = insets.bottom + 10.dp)
                .width((maxWidth * 0.62f).coerceIn(256.dp, 300.dp))
                .heightIn(max = room)
                .graphicsLayer {
                    val p = reveal.value
                    alpha = p.coerceIn(0f, 1f)
                    scaleX = 0.4f + 0.6f * p
                    scaleY = 0.4f + 0.6f * p
                    transformOrigin = TransformOrigin(0.92f, 1f)
                }
                .clip(CardShape)
                .background(CardFill)
                .border(0.7.dp, Color.White.copy(alpha = 0.16f), CardShape)
                // between the rows a tap does nothing, instead of closing the card
                .pointerInput(Unit) { detectTapGestures { } },
        ) {
            // the cover's own blurred colours under a dark veil: frost that costs nothing, on any phone and over any video
            if (artwork != null) {
                val context = LocalContext.current
                val request = remember(context, artwork) { buildFallbackBlurredRequest(context, artwork, 9, 72) }
                AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, alpha = 0.8f, modifier = Modifier.matchParentSize())
                Box(Modifier.matchParentSize().background(CardFill.copy(alpha = 0.66f)))
            }
            AnimatedContent(
                targetState = onOptions,
                transitionSpec = { fadeIn(tween(200)) togetherWith fadeOut(tween(120)) },
                contentAlignment = Alignment.BottomEnd,
                label = "meltMenuPage",
            ) { second ->
                Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(vertical = 10.dp)) {
                    if (second) OptionRows(options, actions, onBack = { onOptions = false }, onClose = { onOpenChange(false) })
                    else SongRows(actions, onOptions = { onOptions = true }, onClose = { onOpenChange(false) })
                }
            }
        }
    }
}

@Composable
private fun SongRows(actions: StyleActions, onOptions: () -> Unit, onClose: () -> Unit) {
    val connection = LocalPlayerConnection.current ?: return
    val context = LocalContext.current
    val database = LocalDatabase.current
    val downloads = LocalDownloadUtil.current
    val scope = rememberCoroutineScope()
    val track by connection.uiState.trackInfo.collectAsState()
    val transport by connection.uiState.transportState.collectAsState()
    val song = connection.mediaMetadata.collectAsState().value
    val id = song?.id
    val onPhone = song?.localUri != null || id?.startsWith("LOCAL_") == true
    val episode = id != null && Podcasts.isEpisode(id)
    val download by remember(downloads, id) { if (id != null) downloads.getDownload(id) else flowOf(null) }.collectAsState(initial = null)
    val sheet = { kind: SheetKind ->
        onClose()
        actions.onOpenSheet?.invoke(kind)
        Unit
    }

    Tiles {
        Tile(if (track.liked) R.drawable.melt_star_filled else R.drawable.melt_star, stringResource(R.string.melt_like), on = track.liked) { connection.toggleLike() }
        // it never comes back on its own after this, and the next song starts; the note that says so has an undo
        Tile(
            R.drawable.melt_dislike, stringResource(R.string.melt_dislike),
            enabled = !onPhone && !episode && id != null && connection.player.currentMediaItem?.mediaId == id,
        ) {
            onClose()
            connection.stopRecommendingCurrent()
        }
        Tile(R.drawable.ios_share, stringResource(R.string.share), enabled = song != null) { sheet(SheetKind.Share) }
    }
    val one = transport.repeatMode == Player.REPEAT_MODE_ONE
    Tiles {
        Tile(R.drawable.shuffle, stringResource(R.string.shuffle), on = transport.shuffleModeEnabled) { connection.toggleShuffle() }
        Tile(
            if (one) R.drawable.repeat_one else R.drawable.repeat, stringResource(if (one) R.string.melt_repeat_one else R.string.repeat),
            on = transport.repeatMode != Player.REPEAT_MODE_OFF,
        ) { connection.toggleRepeat() }
        val none = stringResource(R.string.best_part_none)
        Tile(R.drawable.best_part, stringResource(R.string.best_part_jump), enabled = id != null) {
            onClose()
            val playing = connection.player.currentMediaItem?.mediaId ?: return@Tile
            scope.launch {
                val at = replayStartMs(context, playing)
                if (at != null && connection.player.currentMediaItem?.mediaId == playing) connection.player.seekTo(at)
                else Toast.makeText(context, none, Toast.LENGTH_SHORT).show()
            }
        }
    }
    Line()
    CardRow(R.drawable.playlist_add, stringResource(R.string.add_to_playlist), enabled = song != null) { sheet(SheetKind.AddToPlaylist) }
    Line()
    CardRow(R.drawable.radio, stringResource(R.string.start_radio), enabled = song != null && !onPhone && !episode) {
        onClose()
        connection.startRadioSeamlessly()
    }
    CardRow(R.drawable.playlist_play, stringResource(R.string.play_next), enabled = song != null) {
        onClose()
        song?.let { connection.playNext(it.toMediaItem()) }
    }
    CardRow(R.drawable.queue_music, stringResource(R.string.add_to_queue), enabled = song != null) {
        onClose()
        song?.let { connection.addToQueue(it.toMediaItem()) }
    }
    if (song != null && !onPhone) {
        val state = download?.state
        val busy = state == Download.STATE_QUEUED || state == Download.STATE_DOWNLOADING
        val saved = state == Download.STATE_COMPLETED
        CardRow(
            if (saved) R.drawable.offline else R.drawable.download,
            stringResource(if (saved) R.string.remove_download else if (busy) R.string.downloading else R.string.action_download),
        ) {
            if (saved || busy) DownloadService.sendRemoveDownload(context, ExoDownloadService::class.java, song.id, false)
            else {
                // the song has to be in the database for the download to be listed and played back from there
                database.transaction { insert(song) }
                val request = DownloadRequest.Builder(song.id, song.id.toUri()).setCustomCacheKey(song.id).setData(song.title.toByteArray()).build()
                DownloadService.sendAddDownload(context, ExoDownloadService::class.java, request, false)
            }
        }
    }
    Line()
    song?.album?.takeIf { it.id.isNotBlank() }?.let { album ->
        CardRow(R.drawable.album, stringResource(R.string.melt_open_album), note = album.title) {
            onClose()
            actions.onOpenAlbum(album.id)
        }
    }
    song?.artists?.firstOrNull { !it.id.isNullOrBlank() }?.let { artist ->
        CardRow(R.drawable.artist, stringResource(R.string.melt_open_artist), note = artist.name) {
            onClose()
            artist.id?.let(actions.onOpenArtist)
        }
    }
    CardRow(R.drawable.info, stringResource(R.string.remote_menu_song_details), enabled = song != null) { sheet(SheetKind.SongDetails) }
    Line()
    val (sleeping, sleep) = rememberSleepLabel()
    CardRow(R.drawable.re_moon, stringResource(R.string.melt_sleep), note = sleep.takeIf { sleeping }) { sheet(SheetKind.SleepTimer) }
    CardRow(R.drawable.fast_forward, stringResource(R.string.video_mode_lyrics_offset)) { sheet(SheetKind.LyricsOffset) }
    // turned sideways, the way back upright is right here and not a page away
    if (actions.turn?.isTurned?.invoke() == true) TurnRow(actions, onClose)
    CardRow(R.drawable.tune, stringResource(R.string.melt_options), note = stringResource(R.string.melt_options_note), trailing = {
        Icon(painterResource(R.drawable.ic_chevron_right), null, tint = QuietWords, modifier = Modifier.size(18.dp))
    }, onClick = onOptions)
    CardRow(R.drawable.more_horiz, stringResource(R.string.melt_everything)) {
        onClose()
        actions.onOtherMenu()
    }
}

@Composable
private fun OptionRows(options: List<StyleMenuExtra>, actions: StyleActions, onBack: () -> Unit, onClose: () -> Unit) {
    val (bestPart, setBestPart) = rememberPreference(BestPartModeKey, defaultValue = false)
    CardRow(R.drawable.arrow_back, stringResource(R.string.melt_options), strong = true, onClick = onBack)
    Line()
    options.forEach { SwitchRow(it.icon, it.label, it.active, it.onClick) }
    SwitchRow(R.drawable.best_part, stringResource(R.string.best_part_mode), bestPart) { setBestPart(!bestPart) }
    Line()
    CardRow(R.drawable.sparks, stringResource(R.string.moving_covers)) {
        onClose()
        actions.onOpenRoute(MovingCoversRoute)
    }
    actions.onCover?.let { cover ->
        CardRow(R.drawable.save_cover, stringResource(R.string.melt_cover_options)) {
            onClose()
            cover()
        }
    }
    TurnRow(actions, onClose)
    CardRow(R.drawable.edit, stringResource(R.string.menu_edit_player)) {
        onClose()
        actions.onEditPlayer()
    }
}

@Composable
private fun TurnRow(actions: StyleActions, onClose: () -> Unit) {
    val turn = actions.turn ?: return
    CardRow(R.drawable.screen_rotation, stringResource(if (turn.isTurned()) R.string.player_turn_upright else R.string.player_rotate)) {
        onClose()
        turn.toggle()
    }
}

/** the break between two groups */
@Composable
private fun Line() = Box(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 8.dp).height(1.dp).background(Color.White.copy(alpha = 0.10f)))

@Composable
private fun Tiles(content: @Composable RowScope.() -> Unit) =
    Row(Modifier.fillMaxWidth().height(70.dp).padding(horizontal = 10.dp, vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), content = content)

@Composable
private fun RowScope.Tile(@DrawableRes icon: Int, label: String, on: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val ink = if (on) Color.White else Words
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .weight(1f)
            .fillMaxHeight()
            .clip(RoundedCornerShape(16.dp))
            .background(if (down) Pressed else if (on) Color.White.copy(alpha = 0.14f) else Color.Transparent)
            .clickable(interactionSource = touch, indication = RemoteFocus, enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { selected = on }
            .graphicsLayer { alpha = if (enabled) 1f else 0.4f }
            .padding(horizontal = 2.dp),
    ) {
        Icon(painterResource(icon), null, tint = ink, modifier = Modifier.size(23.dp))
        Spacer(Modifier.height(5.dp))
        Text(label, color = ink, fontSize = 12.sp, lineHeight = 15.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun SwitchRow(@DrawableRes icon: Int, label: String, on: Boolean, onClick: () -> Unit) =
    CardRow(icon, label, trailing = { AppSwitch(checked = on, onCheckedChange = { onClick() }) }, onClick = onClick)

@Composable
private fun CardRow(
    @DrawableRes icon: Int,
    label: String,
    note: String? = null,
    enabled: Boolean = true,
    strong: Boolean = false,
    trailing: (@Composable () -> Unit)? = null,
    onClick: () -> Unit,
) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (down) Pressed else Color.Transparent)
            .clickable(interactionSource = touch, indication = RemoteFocus, enabled = enabled, role = Role.Button, onClick = onClick)
            .graphicsLayer { alpha = if (enabled) 1f else 0.4f }
            .heightIn(min = 44.dp)
            .padding(start = 12.dp, end = 12.dp, top = 9.dp, bottom = 9.dp),
    ) {
        Box(Modifier.width(28.dp), contentAlignment = Alignment.Center) { Icon(painterResource(icon), null, tint = Words, modifier = Modifier.size(21.dp)) }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(
                label, color = Words, fontSize = 16.sp, lineHeight = 20.sp, letterSpacing = (-0.3).sp,
                fontWeight = if (strong) FontWeight.SemiBold else FontWeight.Normal, maxLines = 2, overflow = TextOverflow.Ellipsis,
            )
            if (!note.isNullOrBlank()) Text(note, color = QuietWords, fontSize = 13.sp, lineHeight = 17.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (trailing != null) {
            Spacer(Modifier.width(8.dp))
            trailing()
        }
    }
}
