// ReSheets.kt
// the ReEditor's bigger tools, each in a sheet of its own over the editor: any colour, your fonts, the theme song, a
// song's loop as artwork, framing a logo and trimming a clip
package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
private fun SheetTitle(title: String, sub: String?) {
    Text(title, fontSize = 20.sp, fontWeight = FontWeight.Bold)
    if (sub != null) Text(sub, fontSize = 13.sp, color = EditorMuted)
    Spacer(Modifier.height(14.dp))
}

@Composable
internal fun ManageFonts(context: Context, onAdd: () -> Unit, onGone: (String) -> Unit) {
    val added by ReFonts.all.collectAsState()
    SheetTitle("Your fonts", "Fonts you add work on every album you dress up")
    added.forEach { f ->
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.06f)).padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
            Column(Modifier.weight(1f)) {
                Text(f.name, fontFamily = ReFonts.family(f.key), fontSize = 20.sp, maxLines = 1)
                Text("Installed font", fontSize = 12.sp, color = EditorMuted)
            }
            Text(
                "Delete",
                color = Color(0xFFFF6B6B),
                fontSize = 14.sp,
                modifier = Modifier.clip(CircleShape).clickable {
                    ReFonts.delete(context, f)
                    onGone(f.key)
                }.padding(horizontal = 10.dp, vertical = 6.dp),
            )
        }
        Spacer(Modifier.height(8.dp))
    }
    Text(
        "Add from Files…",
        fontSize = 16.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.06f)).clickable(onClick = onAdd).padding(16.dp),
    )
}

@Composable
internal fun ThemeSongSheet(tracks: List<ReTrack>, current: String?, onPick: (ReTrack?) -> Unit) {
    SheetTitle("Theme song", "Starts when you open the page. Turn on Over music to start it even while something else plays")
    LazyColumn(Modifier.heightIn(max = 440.dp)) {
        item {
            SongPick("None", current == null) { onPick(null) }
        }
        items(tracks) { t -> SongPick(t.title, t.id == current) { onPick(t) } }
    }
}

/**
 * one of the album's songs' moving backgrounds (its canvas loop, the one the player shows) as the page's artwork. every
 * song is looked up as the sheet opens, through the canvas sources set in settings, so you can see which ones have one
 */
@Composable
internal fun SongLoopSheet(tracks: List<ReTrack>, current: String?, album: String, albumArtist: String, onPick: (String, String) -> Unit) {
    val context = LocalContext.current
    SheetTitle("Song loop", "Use a song's moving background, the loop the player shows, as the page's artwork")
    if (com.mochyy.mochymusic.backend.CanvasBackend.providers.isEmpty() || com.mochyy.mochymusic.ui.player.canvasSources(context).isEmpty()) {
        Text(
            "No canvas sources are on. Turn one on in Settings → Now playing (Canvas), then come back",
            color = EditorMuted,
            fontSize = 13.sp,
            modifier = Modifier.padding(vertical = 18.dp),
        )
        return
    }
    // song id → its loop, "" for none; missing while it's still being looked up
    val loops = remember { androidx.compose.runtime.mutableStateMapOf<String, String>() }
    LaunchedEffect(tracks) {
        val storefront = java.util.Locale.getDefault().country.takeIf { it.length == 2 }?.lowercase(java.util.Locale.ROOT) ?: "us"
        val gate = kotlinx.coroutines.sync.Semaphore(3)
        tracks.filter { it.id !in loops }.forEach { t ->
            launch {
                gate.acquire()
                try {
                    val found = try {
                        com.mochyy.mochymusic.ui.player.findCanvas(
                            context = context,
                            title = t.title,
                            artist = t.artist.ifBlank { albumArtist.substringBefore(",").trim() },
                            album = album,
                            storefront = storefront,
                            durationSec = t.seconds,
                        )?.preferredAnimationUrl
                    } catch (e: kotlinx.coroutines.CancellationException) {
                        throw e
                    } catch (_: Exception) {
                        null
                    }
                    loops[t.id] = found.orEmpty()
                } finally {
                    gate.release()
                }
            }
        }
    }
    val checked = tracks.count { it.id in loops }
    val withLoop = tracks.count { !loops[it.id].isNullOrEmpty() }
    Text(
        when {
            checked < tracks.size -> "Looking… $checked of ${tracks.size}"
            withLoop == 0 -> "None of these songs have a moving background on your canvas sources. Try Moving or YouTube instead"
            else -> "$withLoop of ${tracks.size} have one"
        },
        color = EditorMuted,
        fontSize = 12.sp,
        modifier = Modifier.padding(bottom = 8.dp),
    )
    LazyColumn(Modifier.heightIn(max = 440.dp)) {
        items(tracks, key = { it.id }) { t ->
            val loop = loops[t.id]
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (t.title == current) Color.White.copy(alpha = 0.12f) else Color.Transparent)
                    .clickable(enabled = !loop.isNullOrEmpty()) {
                        val url = loop ?: return@clickable
                        onPick(url, t.title)
                        TopToaster.show("Using ${t.title}'s moving background", iconRes = R.drawable.check)
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                Text(
                    t.title,
                    fontSize = 15.sp,
                    color = if (loop == "") EditorMuted else Color.White,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Spacer(Modifier.width(10.dp))
                when {
                    loop == null -> Text("…", color = EditorMuted, fontSize = 13.sp)
                    loop.isEmpty() -> Text("No loop", color = EditorMuted, fontSize = 12.sp)
                    else -> Text(
                        "Moving",
                        color = Color.Black,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.clip(CircleShape).background(Color.White).padding(horizontal = 9.dp, vertical = 3.dp),
                    )
                }
            }
        }
    }
}

/** frames a logo into a cut-in strip: its shape, how wide, how far in, and drag (or pinch) the preview to pick the part */
@Composable
internal fun FrameSheet(path: String, look: AlbumLook, onChange: (AlbumLook) -> Unit) {
    val current by androidx.compose.runtime.rememberUpdatedState(look)
    SheetTitle("Frame", "Crop the logo into a strip, like a game's cut-in. Drag or pinch the preview to pick the part that shows")
    val shapes = listOf("Own shape" to 0f, "Wide" to 2f, "Strip" to 3.2f, "Thin" to 4.5f)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 6.dp, bottom = 12.dp)) {
        shapes.forEach { (label, shape) ->
            val on = if (shape == 0f) look.logoShape <= 0f else kotlin.math.abs(look.logoShape - shape) < 0.05f
            Text(
                label,
                color = if (on) Color.Black else Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (on) Color.White else EditorChip)
                    .clickable { onChange(current.copy(logoShape = shape)) }
                    .padding(horizontal = 14.dp, vertical = 8.dp),
            )
        }
    }
    // the preview over a checkerboard-free dark stage, the same drawing the page uses
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 90.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .pointerInput(Unit) {
                detectTransformGestures { _, pan, zoom, _ ->
                    val l = current
                    if (l.logoShape <= 0f) return@detectTransformGestures
                    // the finger drags the picture: moving it right shows more of its left side
                    val w = size.width.toFloat().coerceAtLeast(1f)
                    val z = (l.logoZoom * zoom).coerceIn(1f, 4f)
                    onChange(
                        l.copy(
                            logoZoom = z,
                            logoFocusX = (l.logoFocusX - pan.x / w * 1.6f / z).coerceIn(0f, 1f),
                            logoFocusY = (l.logoFocusY - pan.y / w * 4f / z).coerceIn(0f, 1f),
                        ),
                    )
                }
            }
            .padding(14.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        LogoMedia(path, look, height = 70.dp)
    }
    if (look.logoShape > 0f) {
        Spacer(Modifier.height(10.dp))
        ReSlider("Width", look.logoWidth, 0.3f..1f, usual = 0.8f) { onChange(current.copy(logoWidth = it)) }
        ReSlider("Zoom", look.logoZoom, 1f..4f, usual = 1f) { onChange(current.copy(logoZoom = it)) }
        Text(
            "Reset",
            color = Color.White,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier
                .padding(top = 6.dp)
                .clip(CircleShape)
                .background(EditorChip)
                .clickable { onChange(current.copy(logoWidth = 0.8f, logoZoom = 1f, logoFocusX = 0.5f, logoFocusY = 0.5f)) }
                .padding(horizontal = 14.dp, vertical = 8.dp),
        )
    }
}

/** the stretch of a video logo that loops: two handles for where it starts and where it ends */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TrimSheet(path: String, start: Long, end: Long, onChange: (Long, Long) -> Unit) {
    val length by androidx.compose.runtime.produceState(-1L, path) { value = clipLength(path) }
    SheetTitle("Trim", "Drag the handles to pick the part of the clip that loops")
    if (length <= 0L) {
        Text(
            if (length < 0L) "Reading the clip…" else "Couldn't read how long this clip is, so it plays whole",
            color = EditorMuted, fontSize = 13.sp, modifier = Modifier.padding(vertical = 18.dp),
        )
        return
    }
    val total = length / 1000f
    var range by remember(length) {
        mutableStateOf((start / 1000f).coerceIn(0f, total)..(if (end > 0L) end / 1000f else total).coerceIn(0f, total))
    }
    fun stamp(sec: Float) = "%d:%04.1f".format((sec / 60).toInt(), sec % 60)
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(top = 8.dp)) {
        Text("${stamp(range.start)} – ${stamp(range.endInclusive)}", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        Text("%.1fs".format(range.endInclusive - range.start), color = EditorMuted, fontSize = 13.sp)
    }
    androidx.compose.material3.RangeSlider(
        value = range,
        onValueChange = { r ->
            // never shorter than half a second, or there'd be nothing to loop
            range = if (r.endInclusive - r.start < 0.5f) range else r
        },
        valueRange = 0f..total,
        onValueChangeFinished = {
            val a = (range.start * 1000).toLong()
            val b = (range.endInclusive * 1000).toLong()
            onChange(a, if (b >= length - 100L) 0L else b)
        },
        colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = Color.White, inactiveTrackColor = Color.White.copy(alpha = 0.2f)),
    )
    Text(
        "Whole clip",
        color = Color.White,
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .padding(top = 6.dp)
            .clip(CircleShape)
            .background(EditorChip)
            .clickable {
                range = 0f..total
                onChange(0L, 0L)
            }
            .padding(horizontal = 14.dp, vertical = 8.dp),
    )
}

@Composable
private fun SongPick(title: String, on: Boolean, onClick: () -> Unit) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(if (on) Color.White.copy(alpha = 0.12f) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
    ) {
        Text(title, fontSize = 15.sp, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (on) Icon(painterResource(R.drawable.check), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
    }
}

private val PresetColors = listOf(
    0xFFFFFFFF, 0xFF0D0D0D, 0xFFE8D2B0, 0xFFFF2A2A, 0xFFFFE135, 0xFF1F5BFF,
    0xFFFF5C8A, 0xFF9B8CFF, 0xFF2EE59D, 0xFFFF8A1A, 0xFF3AC8FF, 0xFF6B4A2B,
).map { Color(it) }

/** a colour: Auto, the artwork's own, presets, or any colour from the picker */
@Composable
internal fun ColorSheet(title: String, sub: String, current: Int?, swatches: List<Color>, onPick: (Int?) -> Unit) {
    SheetTitle(title, sub)
    var hsv by remember { mutableStateOf(current?.let { toHsv(Color(it)) } ?: floatArrayOf(0f, 0f, 1f)) }
    fun set(c: Color?) {
        if (c != null) hsv = toHsv(c)
        onPick(c?.toArgb())
    }
    if (swatches.isNotEmpty()) {
        Text("FROM THE ARTWORK", fontSize = 11.sp, color = EditorMuted, letterSpacing = 1.sp)
        Spacer(Modifier.height(8.dp))
        SwatchRow(swatches, current) { set(it) }
        Spacer(Modifier.height(14.dp))
    }
    Text("PRESETS", fontSize = 11.sp, color = EditorMuted, letterSpacing = 1.sp)
    Spacer(Modifier.height(8.dp))
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(38.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f))
                    .border(if (current == null) 2.5.dp else 1.dp, if (current == null) Color.White else Color.White.copy(alpha = 0.2f), CircleShape)
                    .clickable { set(null) },
            ) { Text("Auto", fontSize = 9.sp, color = Color.White) }
        }
        items(PresetColors) { c -> Swatch(c, current == c.toArgb()) { set(c) } }
    }
    Spacer(Modifier.height(16.dp))
    Text("ANY COLOUR", fontSize = 11.sp, color = EditorMuted, letterSpacing = 1.sp)
    Spacer(Modifier.height(8.dp))
    // saturation left to right, brightness top to bottom, the hue on the bar under it
    val hue = hsv[0]
    Box(
        Modifier
            .fillMaxWidth()
            .height(150.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.horizontalGradient(listOf(Color.White, Color.hsv(hue, 1f, 1f))))
            .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black)))
            .pointerInput(hue) {
                fun at(o: Offset) {
                    val s = (o.x / size.width).coerceIn(0f, 1f)
                    val v = 1f - (o.y / size.height).coerceIn(0f, 1f)
                    hsv = floatArrayOf(hue, s, v)
                    onPick(Color.hsv(hue, s, v).toArgb())
                }
                detectTapGestures { at(it) }
            }
            .pointerInput(hue) {
                detectDragGestures { change, _ ->
                    val s = (change.position.x / size.width).coerceIn(0f, 1f)
                    val v = 1f - (change.position.y / size.height).coerceIn(0f, 1f)
                    hsv = floatArrayOf(hue, s, v)
                    onPick(Color.hsv(hue, s, v).toArgb())
                }
            },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawCircle(Color.White, radius = 9.dp.toPx(), center = Offset(hsv[1] * size.width, (1f - hsv[2]) * size.height), style = Stroke(2.5.dp.toPx()))
        }
    }
    Spacer(Modifier.height(10.dp))
    Box(
        Modifier
            .fillMaxWidth()
            .height(26.dp)
            .clip(CircleShape)
            .background(Brush.horizontalGradient((0..6).map { Color.hsv(it * 60f % 360f, 1f, 1f) }))
            .pointerInput(Unit) {
                fun at(x: Float) {
                    val h = (x / size.width).coerceIn(0f, 0.999f) * 360f
                    hsv = floatArrayOf(h, hsv[1].coerceAtLeast(0.05f), hsv[2].coerceAtLeast(0.05f))
                    onPick(Color.hsv(hsv[0], hsv[1], hsv[2]).toArgb())
                }
                detectTapGestures { at(it.x) }
            }
            .pointerInput("drag") {
                detectDragGestures { change, _ ->
                    val h = (change.position.x / size.width).coerceIn(0f, 0.999f) * 360f
                    hsv = floatArrayOf(h, hsv[1].coerceAtLeast(0.05f), hsv[2].coerceAtLeast(0.05f))
                    onPick(Color.hsv(hsv[0], hsv[1], hsv[2]).toArgb())
                }
            },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawCircle(Color.White, radius = 10.dp.toPx(), center = Offset(hue / 360f * size.width, size.height / 2), style = Stroke(3.dp.toPx()))
        }
    }
}

@Composable
private fun SwatchRow(colors: List<Color>, current: Int?, onPick: (Color) -> Unit) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(colors) { c -> Swatch(c, current == c.toArgb()) { onPick(c) } }
    }
}

@Composable
private fun Swatch(c: Color, on: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .size(38.dp)
            .clip(CircleShape)
            .background(c)
            .border(if (on) 2.5.dp else 1.dp, if (on) Color.White else Color.White.copy(alpha = 0.2f), CircleShape)
            .clickable(onClick = onClick),
    )
}

private fun toHsv(c: Color): FloatArray {
    val out = FloatArray(3)
    android.graphics.Color.colorToHSV(c.toArgb(), out)
    return out
}

// what findArtistLogo hands back when there's no fanart.tv key to look with
internal const val NeedsKey = "needs-key"

/**
 * the artist's see-through hd logo from fanart.tv, saved into the album's folder. it uses the key from
 * settings → integrations; with none set it says so instead of looking
 */
internal suspend fun findArtistLogo(context: Context, albumId: String, artist: String): String? {
    val key = context.dataStore.get(com.mochyy.mochymusic.constants.FanartApiKeyKey, "")
    if (key.isBlank()) return NeedsKey
    val name = artist.substringBefore(",").substringBefore(" & ").trim()
    val art = withContext(Dispatchers.IO) { com.mochyy.mochymusic.ui.screens.artist.ArtistFanart.find(name, key) } ?: return null
    val url = art.logoUrl ?: return null
    val bitmap = withContext(Dispatchers.IO) {
        runCatching {
            val request = ImageRequest.Builder(context).data(url).allowHardware(false).build()
            context.imageLoader.execute(request).image?.toBitmap()
        }.getOrNull()
    } ?: return null
    return AlbumLooks.saveBitmap(context, albumId, bitmap)
}
