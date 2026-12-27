// ReEditorStage.kt
// the live copy of the album's page in the middle of the ReEditor. it's the page's own pieces at the phone's real size,
// shrunk to fit, so what you see is what you get; fingers move the artwork, the title and stickers right on it
package com.mochyy.mochymusic.ui.screens.album

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateRotation
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.detail.CreatorUi
import com.mochyy.mochymusic.ui.component.detail.DetailPageLight
import com.mochyy.mochymusic.ui.component.detail.FullPageBackdrop
import com.mochyy.mochymusic.ui.component.detail.HeaderChip
import com.mochyy.mochymusic.ui.component.detail.LocalDetailFont
import com.mochyy.mochymusic.ui.component.detail.LocalDetailInk
import com.mochyy.mochymusic.ui.component.detail.LocalDetailLook
import com.mochyy.mochymusic.ui.component.detail.LocalDetailMuted
import com.mochyy.mochymusic.ui.component.detail.LocalDetailPlayTint
import com.mochyy.mochymusic.ui.component.detail.PlaylistCoverBackdrop
import com.mochyy.mochymusic.ui.component.detail.PlaylistHeader
import com.mochyy.mochymusic.ui.component.detail.PlaylistInset
import com.mochyy.mochymusic.ui.component.detail.PlaylistTrackRow
import com.mochyy.mochymusic.ui.component.detail.playlistCoverHeight
import com.mochyy.mochymusic.ui.screens.artist.ArtistActions
import com.mochyy.mochymusic.ui.screens.artist.ArtistAvatar
import com.mochyy.mochymusic.ui.screens.artist.ArtistAvatarAt
import com.mochyy.mochymusic.ui.screens.artist.ArtistHeader
import com.mochyy.mochymusic.ui.screens.artist.ArtistShelfTitle
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/** what the album itself brings, whatever it's dressed in */
internal class ReAlbum(
    val id: String,
    val title: String,
    val artist: String,
    val cover: String?,
    val tracks: List<ReTrack>,
    val motion: String?,
    val creators: List<CreatorUi>,
    val chips: List<HeaderChip>,
    val kind: RePageKind = RePageKind.ALBUM,
    /** where the page opens, for My pages */
    val route: String = "album/$id",
    // what only an artist's page has
    val avatar: String? = null,
    val logo: String? = null,
    val logoAspect: Float? = null,
    val stats: String = "",
    val verified: Boolean = false,
    /** a cover drawn in code instead of a picture, like Liked songs' */
    val drawn: (@Composable (Modifier) -> Unit)? = null,
)

/** the page's top and first songs. [clean] leaves only the artwork and the title, for a wallpaper */
@Composable
private fun RePage(
    look: AlbumLook,
    album: ReAlbum,
    ambient: AlbumAmbient?,
    band: Dp,
    selected: String?,
    ink: () -> ReStroke?,
    clean: Boolean,
    measured: (String, IntSize) -> Unit,
) {
    val page = remember { mutableStateOf(Color.Black) }
    page.value = look.background?.let { Color(it) } ?: ambient?.page ?: Color(0xFF1C1C1C)
    val ratings by SongRatings.all.collectAsState()
    val still: () -> Float = { 0f }
    val cover: @Composable (Modifier) -> Unit = { mod ->
        if (album.drawn != null) album.drawn.invoke(mod)
        else AsyncImage(model = album.cover, contentDescription = null, contentScale = ContentScale.Crop, modifier = mod)
    }
    // behind an artwork cut to a shape: the picture without its moving part, so a video never plays twice
    val soft: @Composable (Modifier) -> Unit = { mod ->
        if (look.artFile != null && look.artKind != MediaKind.VIDEO) ReMediaView(look.artFile, look.artKind, mod) else cover(mod)
    }
    val art: @Composable (Modifier) -> Unit = { mod ->
        Box(mod) {
            if (look.artFile != null) {
                ReArtwork(look.copy(clipSound = false), Modifier.fillMaxSize())
            } else {
                cover(Modifier.fillMaxSize())
                // a song's loop or the album's own moving cover plays over the still one once it's loaded, like on the page
                val own = look.artLoop
                (own ?: album.motion?.takeIf { look.motion })?.let { url ->
                    val whole = own != null && !look.artFill
                    if (whole) LoopPreview(url, Modifier.fillMaxSize().wholeBackdrop())
                    LoopPreview(url, Modifier.fillMaxSize(), whole = whole)
                }
            }
        }
    }
    CompositionLocalProvider(
        LocalDetailInk provides look.primary?.let { Color(it) },
        LocalDetailMuted provides look.mutedInk,
        LocalDetailFont provides remember(look.bodyFont) { ReFonts.family(look.bodyFont) },
        LocalDetailLook provides look.detail,
    ) {
        Box(Modifier.fillMaxSize().background(page.value)) {
            if (look.fullPage) {
                FullPageBackdrop(album.cover, art, look.coverFx, still, page, null, null, soft = soft)
            } else {
                PlaylistCoverBackdrop(
                    coverUrl = album.cover, cover = art, coverHeight = band, scrollProgress = still, background = page,
                    coverBlend = look.blend.takeIf { look.dressed || it != 0.5f }, coverFx = look.coverFx, soft = soft,
                )
            }
            // shrunk, the band's last row of pixels shows through as a hairline; the artwork is all melted by there
            if (!look.fullPage) Box(Modifier.padding(top = band - 2.dp).fillMaxWidth().height(4.dp).background(page.value))
            look.dressing?.let { DetailPageLight(it, still) }
            val over = Modifier.fillMaxWidth().height(band)
            if (look.drawing.isNotEmpty()) ReDrawing(look.drawing, over)
            ReDrawingLine(ink, over)
            ReStickers(look.stickers, over, selected, measured)
            Column(Modifier.fillMaxWidth().wrapContentHeight(Alignment.Top, unbounded = true)) {
                CompositionLocalProvider(LocalDetailPlayTint provides (look.tertiary?.let { Color(it) } ?: ambient?.accent)) {
                    if (clean) {
                        Box(Modifier.fillMaxWidth().height(if (look.fullPage) LocalConfiguration.current.screenHeightDp.dp * 0.86f else band * 1.06f).padding(horizontal = PlaylistInset), contentAlignment = Alignment.BottomStart) {
                            ArtistHeader(album.title, album.logo, album.logoAspect, false, "", null, look.copy(titleMove = TitleMove.OFF), Modifier.fillMaxWidth()) {}
                        }
                    } else if (album.kind == RePageKind.ARTIST) {
                        ArtistHeader(
                            name = album.title, logoUrl = album.logo, logoAspect = album.logoAspect, verified = album.verified, stats = album.stats,
                            avatar = album.avatar?.let { { ArtistAvatar(it) } }, look = look,
                            modifier = Modifier.fillMaxWidth().padding(top = band * ArtistAvatarAt).padding(start = PlaylistInset - 3.dp, end = PlaylistInset),
                        ) { ArtistActions(false, false, null, false, {}, {}, {}, onTune = {}) }
                    } else PlaylistHeader(
                        title = album.title,
                        creators = album.creators.ifEmpty { listOfNotNull(album.artist.takeIf { it.isNotBlank() }?.let { CreatorUi(name = it, avatarUrl = null, artistId = null) }) },
                        stats = "",
                        isPlaying = false,
                        onPlayClick = {},
                        onShuffleClick = {},
                        isSaved = false,
                        onSearchClick = {},
                        titleArt = albumTitleArt(album.title, look),
                        chips = album.chips,
                    )
                }
                if (album.kind == RePageKind.ARTIST && !clean) ArtistShelfTitle(stringResource(R.string.artist_top_songs), Modifier.padding(top = 26.dp, bottom = 2.dp))
                if (!clean) album.tracks.take(9).forEachIndexed { i, t ->
                    PlaylistTrackRow(
                        thumbnailUrl = t.thumb ?: album.cover,
                        title = t.title,
                        subtitle = t.artist.ifBlank { album.artist },
                        isActive = false,
                        isPlaying = false,
                        onClick = {},
                        onLongClick = {},
                        onMenuClick = {},
                        liked = false,
                        onLikeClick = {},
                        beforeLike = if (album.kind == RePageKind.ALBUM) { { StarRating(t.id, ratings[t.id] ?: 0) } } else null,
                        number = i + 1,
                    )
                }
            }
        }
    }
}

/** where on the page a tap landed */
internal enum class ReSpot { ART, TITLE, SONGS }

/**
 * [grab] is what a drag, a pinch or a turn does to the look it started on: the pan is a part of the cover band, the turn
 * in degrees. it gives back the new look and whether something sits right on the middle line, or null when the open
 * tool has nothing to move. [onTouch] hears the sticker under the first finger, before anything moves
 */
@Composable
internal fun ReStage(
    look: AlbumLook,
    album: ReAlbum,
    ambient: AlbumAmbient?,
    selected: String?,
    roomy: Boolean,
    modifier: Modifier = Modifier,
    onTap: (ReSpot) -> Unit,
    onTouch: (sticker: String?) -> Unit,
    onTapSticker: (String) -> Unit,
    grab: (from: AlbumLook, pan: Offset, zoom: Float, turn: Float) -> Pair<AlbumLook, Boolean>?,
    onMoved: (AlbumLook) -> Unit,
    onHands: (Boolean) -> Unit,
    /** a finger draws instead of moving things: each point as a part of the artwork, and when it lifts */
    drawing: Boolean = false,
    ink: () -> ReStroke? = { null },
    onInk: (at: Offset, start: Boolean) -> Unit = { _, _ -> },
    onInkEnd: () -> Unit = {},
    /** leaves only the artwork and the title, drawn into [camera] to save as a picture */
    clean: Boolean = false,
    camera: GraphicsLayer? = null,
) {
    val screen = LocalConfiguration.current
    val wide = screen.screenWidthDp.dp
    val tall = screen.screenHeightDp.dp
    val band = if (album.kind == RePageKind.ARTIST) playlistCoverHeight(tall = false) else playlistCoverHeight()
    val haptics = LocalMochyHaptics.current
    val sizes = remember { mutableStateMapOf<String, IntSize>() }
    var middle by remember { mutableStateOf(false) }
    val nowLook by rememberUpdatedState(look)
    val nowGrab by rememberUpdatedState(grab)
    val tap by rememberUpdatedState(onTap)
    val touch by rememberUpdatedState(onTouch)
    val tapSticker by rememberUpdatedState(onTapSticker)
    val moved by rememberUpdatedState(onMoved)
    val hands by rememberUpdatedState(onHands)
    val inked by rememberUpdatedState(onInk)
    val inkEnd by rememberUpdatedState(onInkEnd)

    BoxWithConstraints(modifier, contentAlignment = Alignment.TopCenter) {
        // with a panel open the artwork and the title fill the room; without one there's more of the songs
        val scale = maxOf(minOf(maxHeight / (band + if (roomy) 210.dp else 16.dp), maxWidth * 0.92f / wide), 0.2f)
        val shape = RoundedCornerShape(34.dp)
        Box(
            Modifier
                .width(wide * scale)
                .fillMaxHeight()
                .clip(shape)
                .clearAndSetSemantics { },
        ) {
            Box(
                Modifier
                    .wrapContentHeight(Alignment.Top, unbounded = true)
                    .requiredSize(wide, tall)
                    .graphicsLayer {
                        // the box is measured at full size around the middle, so it shrinks towards the top middle
                        transformOrigin = TransformOrigin(0.5f, 0f)
                        scaleX = scale
                        scaleY = scale
                    },
            ) {
                Box(
                    if (!clean || camera == null) Modifier else Modifier.drawWithContent {
                        camera.record { this@drawWithContent.drawContent() }
                        drawLayer(camera)
                    },
                ) { RePage(look, album, ambient, band, selected, ink, clean) { id, size -> sizes[id] = size } }
            }
            if (middle) {
                Box(Modifier.align(Alignment.TopCenter).width(1.5.dp).height(band * scale).background(Color(0xFFFFD84A)))
            }
            Box(Modifier.fillMaxSize().border(1.dp, Color.White.copy(alpha = 0.16f), shape))
        }
        Box(
            if (drawing) Modifier.fillMaxSize().pointerInput(scale) {
                val wideOut = wide.toPx() * scale
                val bandPx = band.toPx() * scale
                val left = (size.width - wideOut) / 2f
                fun part(at: Offset) = Offset(((at.x - left) / wideOut).coerceIn(0f, 1f), (at.y / bandPx).coerceIn(0f, 1f))
                awaitEachGesture {
                    val first = awaitFirstDown(requireUnconsumed = false)
                    hands(true)
                    inked(part(first.position), true)
                    while (true) {
                        val event = awaitPointerEvent()
                        val change = event.changes.firstOrNull { it.id == first.id } ?: break
                        if (!change.pressed) break
                        // the points between two frames too, so a quick line stays round
                        change.historical.forEach { inked(part(it.position), false) }
                        inked(part(change.position), false)
                        change.consume()
                    }
                    inkEnd()
                    hands(false)
                }
            } else Modifier.fillMaxSize().pointerInput(scale) {
                val wideOut = wide.toPx() * scale
                val bandPx = band.toPx() * scale
                val left = (size.width - wideOut) / 2f
                fun stickerAt(at: Offset): String? = nowLook.stickers.lastOrNull { s ->
                    val box = sizes[s.id] ?: return@lastOrNull false
                    // turned back upright round its middle, so a turned sticker is still easy to hit
                    val dx = at.x - left - s.x * wideOut
                    val dy = at.y - s.y * bandPx
                    val a = Math.toRadians(-s.angle.toDouble())
                    val x = dx * cos(a) - dy * sin(a)
                    val y = dx * sin(a) + dy * cos(a)
                    // never smaller than a fingertip
                    val halfW = maxOf(box.width * s.scale * scale / 2, 22.dp.toPx())
                    val halfH = maxOf(box.height * s.scale * scale / 2, 22.dp.toPx())
                    abs(x) <= halfW && abs(y) <= halfH
                }?.id
                fingers(
                    onDown = { at ->
                        touch(stickerAt(at))
                        nowLook
                    },
                    onTap = { at ->
                        val hit = stickerAt(at)
                        val y = at.y / bandPx
                        when {
                            hit != null -> tapSticker(hit)
                            y > 0.88f -> tap(ReSpot.SONGS)
                            y > 0.62f -> tap(ReSpot.TITLE)
                            else -> tap(ReSpot.ART)
                        }
                    },
                    onMove = { from, pan, zoom, turn ->
                        val next = nowGrab(from, Offset(pan.x / wideOut, pan.y / bandPx), zoom, turn)
                        if (next != null) {
                            if (next.second && !middle) haptics.play(HapticCue.TICK)
                            middle = next.second
                            moved(next.first)
                        }
                    },
                    onHands = { down ->
                        if (!down) middle = false
                        hands(down)
                    },
                )
            },
        )
    }
}

/** a tap, or a drag, pinch and turn all at once, always measured from where the fingers started */
private suspend fun PointerInputScope.fingers(
    onDown: (Offset) -> AlbumLook,
    onTap: (Offset) -> Unit,
    onMove: (from: AlbumLook, pan: Offset, zoom: Float, turn: Float) -> Unit,
    onHands: (Boolean) -> Unit,
) = awaitEachGesture {
    val first = awaitFirstDown(requireUnconsumed = false)
    val from = onDown(first.position)
    var pan = Offset.Zero
    var zoom = 1f
    var turn = 0f
    var going = false
    var hands = false
    while (true) {
        val event = awaitPointerEvent()
        if (event.changes.none { it.pressed }) break
        pan += event.calculatePan()
        zoom *= event.calculateZoom()
        turn += event.calculateRotation()
        if (!going && (pan.getDistance() > viewConfiguration.touchSlop || event.changes.count { it.pressed } > 1)) {
            going = true
            // starts from here, so nothing jumps by the bit it took to notice
            pan = Offset.Zero
        }
        if (going) {
            if (!hands) {
                hands = true
                onHands(true)
            }
            onMove(from, pan, zoom, turn)
            event.changes.forEach { if (it.positionChanged()) it.consume() }
        }
    }
    if (hands) onHands(false)
    if (!going) onTap(first.position)
}

/** a soft light at the top of the editor in the page's own colour */
internal fun editorBackdrop(page: Color): Brush =
    Brush.verticalGradient(listOf(page.copy(alpha = 0.6f), page.copy(alpha = 0.1f)))
