// ReClipFinder.kt
// the ReEditor's "Find on YouTube": searches for short clips (an animated logo, a visualizer, a music video), plays
// the one you tap right in the sheet, and saves its picture (no sound) into the album's folder so it works offline.
// a pasted youtube link works too, for when the search doesn't turn up the one you want

package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.view.TextureView
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.utils.AppProxy
import com.mochyy.mochymusic.utils.VideoStreams
import com.mochyy.mochymusic.utils.VideoTrack
import com.mochyy.mochymusic.utils.toVideoStreams
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.TimeUnit

/** what a found clip is for: the title (a logo, short ones) or the artwork behind the page (longer is fine) */
internal enum class ClipUse(val longest: Int, val lines: Int) {
    LOGO(longest = 60, lines = 720),
    ARTWORK(longest = 420, lines = 480),
}

/** one search result, or a pasted link */
private data class FoundClip(val videoId: String, val title: String, val thumbnail: String, val seconds: Int?)

// the 11 letters after watch?v=, youtu.be/, shorts/ or embed/ in a pasted link
private val LinkPattern = Regex("""(?:v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})""")

internal object ReClips {
    // a found clip is kept under the same cap as one picked from the phone
    private const val MaxBytes = 60L * 1024 * 1024
    // youtube hands a video out faster in pieces than in one long download
    private const val Piece = 2L * 1024 * 1024

    private val streams = HashMap<String, VideoStreams>()

    private val http by lazy {
        AppProxy.sharedClient.newBuilder()
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(25, TimeUnit.SECONDS)
            .build()
    }

    /** a video's streams, kept for a while so the preview and the save don't ask twice */
    suspend fun streamsFor(videoId: String): VideoStreams? {
        synchronized(streams) { streams[videoId]?.takeUnless { it.isExpired } }?.let { return it }
        val found = withContext(Dispatchers.IO) {
            runCatching { CatalogBackend.resolveVideoStreams(videoId).getOrNull()?.toVideoStreams() }.getOrNull()
        } ?: return null
        synchronized(streams) { streams[videoId] = found }
        return found
    }

    /** the sharpest picture at or under [lines] that fits under the cap, a smaller one when the big one is too heavy */
    fun pick(s: VideoStreams, lines: Int): VideoTrack? {
        val all = (s.tracks + s.sharpTracks).distinctBy { it.itag }
        // h264 first, every phone plays it in hardware
        val ranked = all.filter { it.lines <= lines }.sortedWith(
            compareByDescending<VideoTrack> { it.codecs.startsWith("avc1") }.thenByDescending { it.lines },
        )
        val fits = ranked.firstOrNull { (it.contentLength ?: 0L) in 1L..MaxBytes } ?: ranked.firstOrNull { it.contentLength == null }
        return fits ?: all.filter { (it.contentLength ?: Long.MAX_VALUE) <= MaxBytes }.minByOrNull { it.lines } ?: s.trackFor(lines)
    }

    /**
     * saves the picture of [videoId] into the album's folder and gives back where it went, or null when it couldn't
     * (no streams, too big, the network dropped). a half-saved file is deleted again
     */
    suspend fun save(context: Context, albumId: String, videoId: String, lines: Int, onProgress: (Float) -> Unit): String? = withContext(Dispatchers.IO) {
        val s = streamsFor(videoId) ?: return@withContext null
        val track = pick(s, lines) ?: return@withContext null
        if ((track.contentLength ?: 0L) > MaxBytes) return@withContext null
        val folder = File(context.applicationContext.filesDir, "album_titles").apply { mkdirs() }
        val safeId = albumId.replace(Regex("[^A-Za-z0-9_-]"), "_")
        val ext = if (track.mimeType.contains("webm")) "webm" else "mp4"
        val out = File(folder, "${safeId}_${System.currentTimeMillis()}.$ext")
        var ok = false
        try {
            var total = track.contentLength
            var at = 0L
            out.outputStream().use { sink ->
                val buffer = ByteArray(64 * 1024)
                var more = true
                while (more) {
                    ensureActive()
                    val last = total?.let { minOf(at + Piece, it) - 1 } ?: (at + Piece - 1)
                    val request = okhttp3.Request.Builder()
                        .url(track.url)
                        .apply { s.headers.forEach { (k, v) -> header(k, v) } }
                        .header("Range", "bytes=$at-$last")
                        .build()
                    val got = http.newCall(request).execute().use { response ->
                        // asked past the end: everything's here
                        if (response.code == 416) return@use -1L
                        if (!response.isSuccessful) throw java.io.IOException("couldn't load the clip")
                        if (total == null) {
                            total = response.header("Content-Range")?.substringAfterLast('/')?.toLongOrNull()
                            if ((total ?: 0L) > MaxBytes) throw java.io.IOException("too big")
                        }
                        // a server that ignores the range sends the whole thing at once
                        val whole = response.code == 200
                        // halfway through, a whole copy would land on top of what's saved
                        if (whole && at > 0L) throw java.io.IOException("range ignored")
                        var n = 0L
                        response.body.byteStream().use { input ->
                            while (true) {
                                ensureActive()
                                val read = input.read(buffer)
                                if (read < 0) break
                                sink.write(buffer, 0, read)
                                n += read
                                if (at + n > MaxBytes) throw java.io.IOException("too big")
                                total?.let { t -> onProgress(((at + n).toFloat() / t).coerceIn(0f, 1f)) }
                            }
                        }
                        if (whole) more = false
                        n
                    }
                    if (got <= 0L) break
                    at += got
                    val t = total
                    if (t != null && at >= t) more = false
                    if (t == null && got < Piece) more = false
                }
            }
            ok = out.length() > 0L
            if (ok) out.absolutePath else null
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            null
        } finally {
            if (!ok) out.delete()
        }
    }
}

/**
 * the sheet's body: a search box, the clips it found, a preview of the tapped one, and Use to save it.
 * [onPicked] gets the saved file; the sheet closes itself after
 */
@Composable
internal fun ClipFinder(
    albumId: String,
    use: ClipUse,
    startQuery: String,
    onPicked: (String) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    var query by remember { mutableStateOf(startQuery) }
    var searched by remember { mutableStateOf(startQuery) }
    var longer by remember { mutableStateOf(false) }
    var chosen by remember { mutableStateOf<FoundClip?>(null) }
    var saving by remember { mutableStateOf(false) }
    var progress by remember { mutableFloatStateOf(0f) }
    var failed by remember { mutableStateOf<String?>(null) }

    val results by produceState<List<FoundClip>?>(null, searched, longer) {
        value = null
        val text = searched.trim()
        if (text.isEmpty()) {
            value = emptyList()
            return@produceState
        }
        // a pasted link is the one clip
        LinkPattern.find(text)?.groupValues?.get(1)?.let { id ->
            value = listOf(FoundClip(id, "From your link", "https://i.ytimg.com/vi/$id/hqdefault.jpg", null))
            return@produceState
        }
        val cap = if (longer) use.longest * 5 else use.longest
        // all of youtube first, in its own order: logos and intros are ordinary uploads youtube music never shows
        val web = YouTubeClipSearch.search(text, short = use == ClipUse.LOGO && !longer)
            ?.filter { (it.seconds ?: 0) <= cap }
            ?.map { FoundClip(it.videoId, it.title, it.thumbnail, it.seconds) }
        if (!web.isNullOrEmpty()) {
            value = web
            return@produceState
        }
        // youtube's search didn't answer: youtube music's video search, which at least finds music videos
        val found = withContext(Dispatchers.IO) {
            runCatching {
                CatalogBackend.search(text, SearchFilter.FILTER_VIDEO).getOrNull()?.items.orEmpty().filterIsInstance<SongItem>()
            }.getOrNull().orEmpty()
        }
        value = found
            .filter { (it.duration ?: 0) <= cap }
            .map { FoundClip(it.id, it.title, it.thumbnail, it.duration) }
    }

    Text(
        if (use == ClipUse.LOGO) "Find an animated logo" else "Find a moving background",
        fontSize = 20.sp,
        fontWeight = FontWeight.Bold,
        color = Color.White,
    )
    Text(
        if (use == ClipUse.LOGO) "Short clips from YouTube. Only the picture is saved, and No black turns on so a black background melts away"
        else "A visualizer, a music video, anything. Only the picture is saved, no sound",
        fontSize = 13.sp,
        color = Color.White.copy(alpha = 0.55f),
        modifier = Modifier.padding(top = 2.dp, bottom = 12.dp),
    )

    // the search box, a pasted link works too
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.08f))
            .padding(horizontal = 16.dp, vertical = 12.dp),
    ) {
        Icon(painterResource(R.drawable.search_outline), contentDescription = null, tint = Color.White.copy(alpha = 0.6f), modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        Box(Modifier.weight(1f)) {
            if (query.isEmpty()) Text("Search or paste a YouTube link", color = Color.White.copy(alpha = 0.4f), fontSize = 15.sp)
            BasicTextField(
                value = query,
                onValueChange = { query = it },
                singleLine = true,
                textStyle = TextStyle(color = Color.White, fontSize = 15.sp),
                cursorBrush = SolidColor(Color.White),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = {
                    keyboard?.hide()
                    chosen = null
                    searched = query
                }),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (query.isNotEmpty()) {
            Icon(
                painterResource(R.drawable.close),
                contentDescription = "Clear",
                tint = Color.White.copy(alpha = 0.6f),
                modifier = Modifier.size(18.dp).clip(CircleShape).clickable { query = "" },
            )
        }
    }
    Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Chip("Search", on = false) {
            keyboard?.hide()
            chosen = null
            searched = query
        }
        Chip(if (use == ClipUse.LOGO) "Longer clips" else "Longer videos", on = longer) { longer = !longer }
    }
    Spacer(Modifier.height(12.dp))

    // the tapped clip, playing, with Use under it
    chosen?.let { clip ->
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(18.dp))
                .background(Color.Black),
        ) {
            AsyncImage(model = clip.thumbnail, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            StreamPreview(clip.videoId, Modifier.fillMaxSize())
        }
        Spacer(Modifier.height(10.dp))
        if (saving) {
            LinearProgressIndicator(
                progress = { progress },
                color = Color.White,
                trackColor = Color.White.copy(alpha = 0.15f),
                modifier = Modifier.fillMaxWidth().height(6.dp).clip(CircleShape),
            )
            Text("Saving the clip… ${(progress * 100).toInt()}%", color = Color.White.copy(alpha = 0.6f), fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp))
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(clip.title, color = Color.White, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                Spacer(Modifier.width(10.dp))
                Text(
                    "Use this",
                    color = Color.Black,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White)
                        .clickable {
                            failed = null
                            saving = true
                            progress = 0f
                            scope.launch {
                                val path = ReClips.save(context, albumId, clip.videoId, use.lines) { progress = it }
                                saving = false
                                if (path == null) failed = "Couldn't save that one (clips up to 60 MB). Try another" else onPicked(path)
                            }
                        }
                        .padding(horizontal = 18.dp, vertical = 10.dp),
                )
            }
        }
        failed?.let { Text(it, color = Color(0xFFFF8A8A), fontSize = 12.sp, modifier = Modifier.padding(top = 6.dp)) }
        Spacer(Modifier.height(12.dp))
    }

    val list = results
    when {
        list == null -> Box(Modifier.fillMaxWidth().height(160.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
        }
        list.isEmpty() -> Text(
            if (searched.isBlank()) "Type something to search" else if (longer) "Nothing found, try other words or paste a link" else "Nothing short found. Try Longer, other words, or paste a link",
            color = Color.White.copy(alpha = 0.55f),
            fontSize = 13.sp,
            modifier = Modifier.padding(vertical = 30.dp).fillMaxWidth(),
        )
        else -> LazyVerticalGrid(
            columns = GridCells.Fixed(2),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxWidth().heightIn(max = if (chosen != null) 260.dp else 440.dp),
        ) {
            items(list, key = { it.videoId }) { clip ->
                ClipCard(clip, on = clip.videoId == chosen?.videoId) {
                    if (!saving) {
                        failed = null
                        chosen = clip
                    }
                }
            }
        }
    }
}

@Composable
private fun Chip(text: String, on: Boolean, onClick: () -> Unit) {
    Text(
        text,
        color = if (on) Color.Black else Color.White,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (on) Color.White else Color.White.copy(alpha = 0.1f))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 7.dp),
    )
}

@Composable
private fun ClipCard(clip: FoundClip, on: Boolean, onClick: () -> Unit) {
    Column(Modifier.clip(RoundedCornerShape(14.dp)).clickable(onClick = onClick)) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(14.dp))
                .background(Color.White.copy(alpha = 0.06f))
                .then(if (on) Modifier.border(2.dp, Color.White, RoundedCornerShape(14.dp)) else Modifier),
        ) {
            AsyncImage(model = clip.thumbnail, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            clip.seconds?.let { s ->
                Text(
                    "%d:%02d".format(s / 60, s % 60),
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(5.dp)
                        .clip(RoundedCornerShape(5.dp))
                        .background(Color.Black.copy(alpha = 0.7f))
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                )
            }
        }
        Text(
            clip.title,
            color = Color.White.copy(alpha = 0.85f),
            fontSize = 12.sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 5.dp, start = 2.dp, end = 2.dp),
        )
    }
}

// the tapped clip streaming muted on a loop, over its thumbnail until the first picture is up
@Composable
private fun StreamPreview(videoId: String, modifier: Modifier) {
    val context = LocalContext.current
    // first: still asking; second: the streams, null when youtube wouldn't hand them out
    val asked by produceState<Pair<Boolean, VideoStreams?>>(false to null, videoId) { value = true to ReClips.streamsFor(videoId) }
    val s = asked.second
    if (s == null) {
        Box(modifier, contentAlignment = Alignment.Center) {
            Text(
                if (asked.first) "This one won't play here, try another" else "Loading…",
                color = Color.White,
                fontSize = 13.sp,
                modifier = Modifier.clip(CircleShape).background(Color.Black.copy(alpha = 0.65f)).padding(horizontal = 12.dp, vertical = 6.dp),
            )
        }
        return
    }
    val track = remember(s) { s.trackFor(360) } ?: return
    var aspect by remember(videoId) { mutableFloatStateOf(16f / 9f) }
    var ready by remember(videoId) { mutableStateOf(false) }
    val player = remember(track.url) {
        val http = OkHttpDataSource.Factory(AppProxy.sharedClient).setDefaultRequestProperties(s.headers)
        ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(DefaultDataSource.Factory(context, http)))
            .build()
            .apply {
                volume = 0f
                repeatMode = Player.REPEAT_MODE_ONE
                setVideoScalingMode(C.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING)
                val mime = track.mimeType.substringBefore(';').ifBlank { MimeTypes.VIDEO_MP4 }
                setMediaItem(MediaItem.Builder().setUri(track.url).setMimeType(mime).build())
                playWhenReady = true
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
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
        }
    }
    BoxWithConstraints(modifier.graphicsLayer { alpha = if (ready) 1f else 0f }, contentAlignment = Alignment.Center) {
        val a = aspect
        val box = maxWidth / maxHeight
        // fits the whole clip in, a logo's edges matter
        val (w, h) = if (a >= box) maxWidth to (maxWidth / a) else (maxHeight * a) to maxHeight
        AndroidView(
            factory = { ctx -> TextureView(ctx).also { player.setVideoTextureView(it) } },
            onRelease = { player.clearVideoTextureView(it) },
            modifier = Modifier.requiredSize(w, h),
        )
    }
}

/** how long a saved clip runs, in ms, 0 when the phone can't tell */
internal suspend fun clipLength(path: String): Long = withContext(Dispatchers.IO) {
    runCatching {
        val r = android.media.MediaMetadataRetriever()
        try {
            r.setDataSource(path)
            r.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } finally {
            r.release()
        }
    }.getOrDefault(0L)
}

/**
 * a song's moving background (a link, an mp4 or a stream playlist) looping muted in the ReEditor's preview. the page
 * itself plays it on the canvas player; this one keeps going while a sheet is open over the editor
 */
@Composable
internal fun LoopPreview(url: String, modifier: Modifier, whole: Boolean = false) {
    val context = LocalContext.current
    var aspect by remember(url) { mutableFloatStateOf(0f) }
    var ready by remember(url) { mutableStateOf(false) }
    val player = remember(url) {
        val http = OkHttpDataSource.Factory(AppProxy.sharedClient)
        ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(DefaultDataSource.Factory(context, http)))
            .build()
            .apply {
                volume = 0f
                repeatMode = Player.REPEAT_MODE_ONE
                setMediaItem(MediaItem.Builder().setUri(url).setMimeType(com.mochyy.mochymusic.ui.player.canvasMimeType(url)).build())
                playWhenReady = true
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
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
        }
    }
    BoxWithConstraints(modifier.graphicsLayer { alpha = if (ready) 1f else 0f }, contentAlignment = Alignment.Center) {
        val a = aspect
        if (a <= 0f) return@BoxWithConstraints
        val box = maxWidth / maxHeight
        // cropped to fill like the page's band, or the whole loop fitted in
        val (w, h) = if ((a >= box) != whole) (maxHeight * a) to maxHeight else maxWidth to (maxWidth / a)
        AndroidView(
            factory = { ctx -> TextureView(ctx).also { player.setVideoTextureView(it) } },
            onRelease = { player.clearVideoTextureView(it) },
            modifier = Modifier.requiredSize(w, h),
        )
    }
}
