// ReFinder.kt
// the real pictures, moving covers and logos an album or an artist already has out there, found through the sources the app
// already uses for artist pages and covers, to pick from in the ReEditor. plus the one-tap makeover that uses them
package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.backend.CanvasBackend
import com.mochyy.mochymusic.backend.CoverBackend
import com.mochyy.mochymusic.constants.FanartApiKeyKey
import com.mochyy.mochymusic.module.TrackQuery
import com.mochyy.mochymusic.ui.player.appleArtworkUrl
import com.mochyy.mochymusic.ui.screens.artist.ArtistFanart
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

internal enum class ReArtKind(val label: String) { LOGO("Logos"), MOVING("Moving"), PICTURE("Pictures") }

/** one thing that was found; a moving one shows [still] in the list */
internal data class ReFound(val kind: ReArtKind, val url: String, val from: String, val still: String? = url)

/** who made it, best guess first: the album's artist, the artist, or whoever a playlist plays most */
internal fun ReAlbum.people(): List<String> = when (kind) {
    RePageKind.ARTIST -> listOf(title)
    RePageKind.ALBUM -> artist.split(",", " & ").map { it.trim() }
    RePageKind.PLAYLIST -> tracks.map { it.artist }.filter { it.isNotBlank() }.groupingBy { it }.eachCount().entries.sortedByDescending { it.value }.map { it.key }
}.filter { it.isNotBlank() }.distinct().take(3)

/** asks every source at once and hands things over as they come in */
internal suspend fun findArt(context: Context, album: ReAlbum, names: List<String>, found: (ReFound) -> Unit) = coroutineScope {
    // one source that's down never stops the others
    fun ask(job: suspend () -> Unit) = launch {
        try { job() } catch (e: CancellationException) { throw e } catch (_: Exception) {}
    }
    album.cover?.let { found(ReFound(ReArtKind.PICTURE, it.resize(1600, 1600), "Cover")) }
    album.avatar?.takeIf { album.kind == RePageKind.ARTIST }?.let { found(ReFound(ReArtKind.PICTURE, it.resize(1600, 1600), "Photo")) }
    album.motion?.let { found(ReFound(ReArtKind.MOVING, it, "Moving cover", album.cover)) }
    names.forEach { name ->
        ask {
            val e = withContext(Dispatchers.IO) { CanvasBackend.artistEditorial(name) } ?: return@ask
            val frame = e.previewFrameUrl?.let { appleArtworkUrl(it, 1600, 1600) }
            e.logoUrl?.let { url ->
                val aspect = (e.logoAspect ?: 3f).coerceIn(0.5f, 12f)
                found(ReFound(ReArtKind.LOGO, appleArtworkUrl(url, 1200, (1200 / aspect).toInt().coerceAtLeast(1), format = "webp"), name))
            }
            (e.motionSquareUrl ?: e.motionVideoUrl)?.let { found(ReFound(ReArtKind.MOVING, it, name, frame)) }
            frame?.let { found(ReFound(ReArtKind.PICTURE, it, name)) }
            e.bannerUrl?.let { found(ReFound(ReArtKind.PICTURE, appleArtworkUrl(it, 2400, 1200), name)) }
        }
        ask {
            val key = context.dataStore.get(FanartApiKeyKey, "")
            val art = if (key.isBlank()) null else withContext(Dispatchers.IO) { ArtistFanart.find(name, key) }
            art?.logos?.take(8)?.forEach { found(ReFound(ReArtKind.LOGO, it, name)) }
            art?.backgrounds?.take(12)?.forEach { found(ReFound(ReArtKind.PICTURE, it, name)) }
        }
        ask { CoverBackend.resolveArtistImage(name)?.let { found(ReFound(ReArtKind.PICTURE, it, name)) } }
    }
    album.tracks.firstOrNull()?.let { t ->
        if (album.kind == RePageKind.ALBUM) ask {
            CoverBackend.searchCovers(TrackQuery(title = t.title, artists = names, album = album.title, durationMs = t.seconds?.times(1000L)))
                .sortedByDescending { it.score }.take(8).forEach { found(ReFound(ReArtKind.PICTURE, it.url, "Cover")) }
        }
    }
    // an artist's or a playlist's own covers
    if (album.kind != RePageKind.ALBUM) {
        album.tracks.mapNotNull { it.thumb }.distinct().take(10).forEach { found(ReFound(ReArtKind.PICTURE, it.resize(1600, 1600), "Cover")) }
    }
}

internal suspend fun loadFull(context: Context, url: String, most: Int = 1600): Bitmap? = withContext(Dispatchers.IO) {
    runCatching {
        val request = ImageRequest.Builder(context).data(url).size(most, most).allowHardware(false).build()
        context.imageLoader.execute(request).image?.toBitmap()
    }.getOrNull()
}

/** what the makeover found: a drawn name for an artist's page, and whether there's something moving */
internal suspend fun quickArt(context: Context, album: ReAlbum): List<ReFound> {
    val all = java.util.Collections.synchronizedList(ArrayList<ReFound>())
    withTimeoutOrNull(8_000L) { findArt(context, album, album.people().take(1)) { all += it } }
    return all.toList()
}

@Composable
internal fun ArtFinderSheet(album: ReAlbum, start: ReArtKind, onPick: (ReFound) -> Unit) {
    val context = LocalContext.current
    val focus = LocalFocusManager.current
    val people = remember(album) { album.people() }
    var typed by remember { mutableStateOf(people.firstOrNull().orEmpty()) }
    var asked by remember { mutableStateOf(people) }
    var kind by remember { mutableStateOf(start) }
    var looking by remember { mutableStateOf(true) }
    val all = remember { mutableStateListOf<ReFound>() }
    LaunchedEffect(asked) {
        all.clear()
        looking = true
        findArt(context, album, asked) { f -> if (all.none { it.url == f.url }) all += f }
        looking = false
    }
    ReText("Find artwork", 20, weight = FontWeight.Black, spacing = (-0.03).em)
    Spacer(Modifier.height(12.dp))
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().clip(CircleShape).background(EditorChip).padding(horizontal = 16.dp, vertical = 12.dp),
    ) {
        Icon(painterResource(R.drawable.search_outline), contentDescription = null, tint = EditorMuted, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(10.dp))
        BasicTextField(
            value = typed,
            onValueChange = { typed = it.take(60) },
            singleLine = true,
            textStyle = TextStyle(color = Color.White, fontSize = 15.sp, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold),
            cursorBrush = SolidColor(Color.White),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = {
                focus.clearFocus()
                typed.trim().takeIf { it.isNotEmpty() }?.let { asked = listOf(it) }
            }),
            modifier = Modifier.weight(1f).semantics { contentDescription = "Artist to look for" },
        )
    }
    Spacer(Modifier.height(12.dp))
    ReChoice(ReArtKind.entries, kind, { k -> all.count { it.kind == k }.let { n -> if (n == 0) k.label else "${k.label} $n" } }) { kind = it }
    Spacer(Modifier.height(12.dp))
    val shown = all.filter { it.kind == kind }
    LazyVerticalGrid(
        columns = GridCells.Fixed(2),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.fillMaxWidth().height(420.dp),
    ) {
        if (shown.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) {
            androidx.compose.material3.Text(
                when {
                    looking -> "Looking…"
                    kind == ReArtKind.LOGO -> "No logo found. Try another name, add a fanart.tv key in Settings → Integrations for more, or pick one from your phone"
                    kind == ReArtKind.MOVING -> "Nothing moving found. Try YouTube clip or Song loop in Artwork"
                    else -> "No pictures found. Try another name"
                },
                color = EditorMuted, fontSize = 14.sp, lineHeight = 20.sp, fontFamily = InterFontFamily, modifier = Modifier.padding(vertical = 26.dp),
            )
        }
        items(shown, key = { it.url }) { f ->
            val shape = RoundedCornerShape(20.dp)
            Box(
                Modifier
                    .reTap(scale = 0.96f) { onPick(f) }
                    .fillMaxWidth()
                    .aspectRatio(if (kind == ReArtKind.LOGO) 1.7f else 1f)
                    .clip(shape)
                    .background(Color.White.copy(alpha = 0.07f))
                    .border(1.dp, Color.White.copy(alpha = 0.1f), shape),
            ) {
                AsyncImage(
                    model = f.still, contentDescription = "${f.from} ${f.kind.label}",
                    contentScale = if (f.kind == ReArtKind.LOGO) ContentScale.Fit else ContentScale.Crop,
                    modifier = Modifier.fillMaxSize().padding(if (f.kind == ReArtKind.LOGO) 18.dp else 0.dp),
                )
                if (f.kind != ReArtKind.LOGO) Box(Modifier.align(Alignment.BottomStart).padding(8.dp).clip(CircleShape).background(Color(0xB3000000)).padding(horizontal = 9.dp, vertical = 4.dp)) {
                    ReText(f.from, 11, weight = FontWeight.Bold)
                }
            }
        }
    }
}

/** a page as a picture in the gallery: true once it's there, false when the phone was asked where to put it, null when it failed */
internal suspend fun saveReWallpaper(context: Context, shot: androidx.compose.ui.graphics.ImageBitmap, title: String): Boolean? = withContext(Dispatchers.IO) {
    runCatching {
        val raw = shot.asAndroidBitmap()
        // a picture drawn by the graphics chip can't be written out, so it's copied into memory first
        val bitmap = if (android.os.Build.VERSION.SDK_INT >= 26 && raw.config == Bitmap.Config.HARDWARE) raw.copy(Bitmap.Config.ARGB_8888, false) else raw
        val slug = title.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-').take(40).ifEmpty { "page" }
        val name = "replay-$slug-${System.currentTimeMillis()}.png"
        // the shared folders only take files without a permission from android 10 on; before that it goes out through the share sheet
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            val values = android.content.ContentValues().apply {
                put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "image/png")
                put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH, android.os.Environment.DIRECTORY_PICTURES + "/RePlay")
            }
            val uri = context.contentResolver.insert(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return@runCatching null
            val written = context.contentResolver.openOutputStream(uri)?.use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) } == true
            if (!written) context.contentResolver.delete(uri, null, null)
            true.takeIf { written }
        } else {
            val dir = java.io.File(context.cacheDir, "images").apply { mkdirs() }
            val file = java.io.File(dir, name)
            file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            val uri = androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.FileProvider", file)
            val send = android.content.Intent(android.content.Intent.ACTION_SEND).setType("image/png").putExtra(android.content.Intent.EXTRA_STREAM, uri).addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
            context.startActivity(android.content.Intent.createChooser(send, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
            false
        }
    }.getOrNull()
}
