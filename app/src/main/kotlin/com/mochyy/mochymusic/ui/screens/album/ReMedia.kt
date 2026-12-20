// ReMedia.kt
// draws a picked artwork or logo whatever it is: a still, a moving gif or webp, or a short video looping on its own small
// player (muted, or with its sound when the album's look asks for it)

package com.mochyy.mochymusic.ui.screens.album

import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.view.TextureView
import android.widget.ImageView
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.unit.dp
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import coil3.compose.AsyncImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * a picked file drawn to fill (artwork) or to fit (a logo) its box. [playing] pauses a moving one, [sound] lets a
 * video be heard; [onReady] says once a video's first picture is up
 */
@Composable
fun ReMediaView(
    path: String,
    kind: MediaKind,
    modifier: Modifier = Modifier,
    fill: Boolean = true,
    playing: Boolean = true,
    sound: Boolean = false,
    alignment: Alignment = Alignment.Center,
    onReady: ((Boolean) -> Unit)? = null,
    // a video plays only this stretch of itself on its loop, in ms; an end of 0 runs to the end
    clipStartMs: Long = 0L,
    clipEndMs: Long = 0L,
) {
    when (kind) {
        MediaKind.IMAGE -> AsyncImage(
            model = File(path),
            contentDescription = null,
            contentScale = if (fill) ContentScale.Crop else ContentScale.Fit,
            alignment = alignment,
            modifier = modifier,
        )
        MediaKind.GIF -> MovingPicture(path, fill, playing, modifier, centered = alignment == Alignment.Center)
        MediaKind.VIDEO -> ClipPlayer(path, fill, playing, sound, alignment, modifier, onReady, clipStartMs, clipEndMs)
    }
}

// android 9 and up play gifs and moving webp themselves; older phones show the first frame
@Composable
private fun MovingPicture(path: String, fill: Boolean, playing: Boolean, modifier: Modifier, centered: Boolean = false) {
    // a logo sits at the start of its line; an artwork shown whole sits in the middle
    val fitType = if (centered) ImageView.ScaleType.FIT_CENTER else ImageView.ScaleType.FIT_START
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
        AsyncImage(model = File(path), contentDescription = null, contentScale = if (fill) ContentScale.Crop else ContentScale.Fit, modifier = modifier)
        return
    }
    val drawable by produceState<Drawable?>(null, path) {
        value = withContext(Dispatchers.IO) {
            runCatching { ImageDecoder.decodeDrawable(ImageDecoder.createSource(File(path))) }.getOrNull()
        }
    }
    val d = drawable ?: return
    DisposableEffect(d, playing) {
        (d as? AnimatedImageDrawable)?.let { if (playing) it.start() else it.stop() }
        onDispose { (d as? AnimatedImageDrawable)?.stop() }
    }
    AndroidView(
        factory = { ctx ->
            ImageView(ctx).apply {
                scaleType = if (fill) ImageView.ScaleType.CENTER_CROP else fitType
                setImageDrawable(d)
            }
        },
        update = {
            if (it.drawable !== d) it.setImageDrawable(d)
            it.scaleType = if (fill) ImageView.ScaleType.CENTER_CROP else fitType
        },
        modifier = modifier,
    )
}

// a short clip from the phone on a loop, drawn on a texture so it can fade and scale with the page
@Composable
private fun ClipPlayer(
    path: String,
    fill: Boolean,
    playing: Boolean,
    sound: Boolean,
    alignment: Alignment,
    modifier: Modifier,
    onReady: ((Boolean) -> Unit)?,
    clipStartMs: Long = 0L,
    clipEndMs: Long = 0L,
) {
    val context = LocalContext.current
    var aspect by remember(path) { mutableFloatStateOf(0f) }
    var ready by remember(path, clipStartMs, clipEndMs) { mutableStateOf(false) }
    val player = remember(path, clipStartMs, clipEndMs) {
        val start = clipStartMs.coerceAtLeast(0L)
        val end = clipEndMs.takeIf { it > start + 200L } ?: androidx.media3.common.C.TIME_END_OF_SOURCE
        val clip = MediaItem.ClippingConfiguration.Builder().setStartPositionMs(start).setEndPositionMs(end).build()
        ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.Builder().setUri(Uri.fromFile(File(path))).setClippingConfiguration(clip).build())
            repeatMode = Player.REPEAT_MODE_ONE
            volume = 0f
            prepare()
        }
    }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onVideoSizeChanged(videoSize: VideoSize) {
                if (videoSize.width > 0 && videoSize.height > 0) aspect = videoSize.width * videoSize.pixelWidthHeightRatio / videoSize.height
            }

            override fun onRenderedFirstFrame() {
                ready = true
                onReady?.invoke(true)
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
            onReady?.invoke(false)
        }
    }
    LaunchedEffect(player, playing) { player.playWhenReady = playing }
    LaunchedEffect(player, sound) { player.volume = if (sound) 1f else 0f }
    BoxWithConstraints(modifier.graphicsLayer { alpha = if (ready) 1f else 0f }, contentAlignment = alignment) {
        val a = aspect
        if (a <= 0f) return@BoxWithConstraints
        val box = maxWidth / maxHeight
        // cropped to fill, or shrunk to fit inside, keeping the video's own shape
        val (w, h) = if ((a >= box) == fill) (maxHeight * a) to maxHeight else maxWidth to (maxWidth / a)
        AndroidView(
            factory = { ctx -> TextureView(ctx).also { player.setVideoTextureView(it) } },
            onRelease = { player.clearVideoTextureView(it) },
            modifier = Modifier.requiredSize(w, h),
        )
    }
}

/** a full-page artwork that fills its box, for the page band and the editor's preview */
@Composable
fun ReArtwork(look: AlbumLook, modifier: Modifier = Modifier.fillMaxSize(), playing: Boolean = true) {
    val path = look.artFile ?: return
    val sound = look.clipSound && look.artKind == MediaKind.VIDEO
    if (look.artFill) {
        ReMediaView(path, look.artKind, modifier, fill = true, playing = playing, sound = sound)
        return
    }
    // the whole picture, nothing cut off, on a blurred and dimmed copy of itself that fills the rest of the space
    androidx.compose.foundation.layout.Box(modifier) {
        ReMediaView(
            path, look.artKind,
            Modifier.fillMaxSize().wholeBackdrop(),
            fill = true, playing = playing, sound = false,
        )
        ReMediaView(path, look.artKind, Modifier.fillMaxSize(), fill = false, playing = playing, sound = sound, alignment = Alignment.Center)
    }
}

/** blurred and darkened, for the copy behind a picture shown whole; before android 12 it's only darkened */
fun Modifier.wholeBackdrop(): Modifier = this
    .then(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Modifier.blur(36.dp) else Modifier)
    .drawWithContent {
        drawContent()
        drawRect(androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.32f))
    }

/** a video artwork's sound, on a little player of its own with no picture, looping while the page is open */
@Composable
fun ReClipSound(path: String) {
    val context = LocalContext.current
    val player = remember(path) {
        ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.fromUri(Uri.fromFile(File(path))))
            repeatMode = Player.REPEAT_MODE_ONE
            prepare()
            playWhenReady = true
        }
    }
    DisposableEffect(player) { onDispose { player.release() } }
    androidx.lifecycle.compose.LifecycleStartEffect(player) {
        player.playWhenReady = true
        onStopOrDispose { player.playWhenReady = false }
    }
}
