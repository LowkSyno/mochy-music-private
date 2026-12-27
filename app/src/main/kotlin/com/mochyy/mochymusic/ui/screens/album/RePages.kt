// RePages.kt
// every page someone has dressed up in the ReEditor, on one page: albums, artists and playlists, each as a little card
// wearing its own look. a small file beside the looks remembers what each one is called and where it opens
package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.detail.coverFxOverlay
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

const val MyPagesRoute = "my_pages"

/** what a page can be */
@Serializable
enum class RePageKind(val label: String, val many: String) { ALBUM("Album", "Albums"), ARTIST("Artist", "Artists"), PLAYLIST("Playlist", "Playlists") }

/** what a dressed-up page is called and where it opens */
@Serializable
data class RePageInfo(val title: String, val by: String = "", val cover: String? = null, val kind: RePageKind = RePageKind.ALBUM, val route: String, val at: Long = 0L)

object RePages {
    private const val FileName = "re_pages.json"
    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()
    private val _all = MutableStateFlow<Map<String, RePageInfo>>(emptyMap())
    val all: StateFlow<Map<String, RePageInfo>> = _all.asStateFlow()
    @Volatile private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val file = File(context.applicationContext.filesDir, FileName)
        scope.launch {
            lock.withLock {
                val stored = runCatching { json.decodeFromString<Map<String, RePageInfo>>(file.readText()) }.getOrNull().orEmpty()
                _all.update { stored + it }
            }
        }
    }

    /** remembers a page as its look is saved; null forgets it */
    fun keep(context: Context, key: String, info: RePageInfo?) {
        load(context)
        _all.update { if (info == null) it - key else it + (key to info) }
        val file = File(context.applicationContext.filesDir, FileName)
        // reads what's newest once the first load is through, so nothing kept earlier is lost
        scope.launch { lock.withLock { runCatching { file.writeText(json.encodeToString(_all.value)) } } }
    }
}

@Composable
fun MyPagesScreen(navController: NavController) {
    val context = LocalContext.current
    val database = LocalDatabase.current
    LaunchedEffect(Unit) {
        AlbumLooks.load(context)
        ReFonts.load(context)
        RePages.load(context)
    }
    val looks by AlbumLooks.all.collectAsState()
    val known by RePages.all.collectAsState()
    // albums dressed up before this page existed have no name kept yet, so the library is asked once
    val older by produceState(emptyMap<String, RePageInfo>(), looks, known) {
        value = looks.keys.filter { it !in known && ':' !in it }.mapNotNull { id ->
            val found = runCatching { database.album(id).firstOrNull() }.getOrNull() ?: return@mapNotNull null
            id to RePageInfo(found.album.title, found.artists.joinToString { it.name }, found.album.thumbnailUrl, RePageKind.ALBUM, "album/$id")
        }.toMap()
    }
    val pages = remember(looks, known, older) {
        looks.mapNotNull { (key, look) -> (known[key] ?: older[key])?.let { it to look } }.sortedByDescending { it.first.at }
    }
    MyPages(
        pages,
        onBack = { navController.navigateUp() },
        onForget = { gone ->
            // the page's key: the route's own id, with what it is in front unless it's an album
            val key = (known + older).entries.firstOrNull { it.value.route == gone.route }?.key
            if (key != null) {
                AlbumLooks.replace(context, key, null)
                RePages.keep(context, key, null)
            }
        },
    ) { navController.navigate(it.route) }
}

@Composable
internal fun MyPages(pages: List<Pair<RePageInfo, AlbumLook>>, onBack: () -> Unit, onForget: (RePageInfo) -> Unit = {}, onOpen: (RePageInfo) -> Unit) {
    var asking by remember { mutableStateOf<String?>(null) }
    var only by remember { mutableStateOf<RePageKind?>(null) }
    val kinds = RePageKind.entries.filter { k -> pages.any { it.first.kind == k } }
    val shown = pages.filter { only == null || it.first.kind == only }
    val inset = LocalPlayerAwareWindowInsets.current.asPaddingValues()
    LazyVerticalGrid(
        columns = GridCells.Adaptive(150.dp),
        contentPadding = PaddingValues(start = 18.dp, end = 18.dp, top = inset.calculateTopPadding() + 10.dp, bottom = inset.calculateBottomPadding() + 24.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.fillMaxSize().background(Color(0xFF0B0B0D)),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Column(Modifier.padding(bottom = 8.dp)) {
                ReSmall(R.drawable.arrow_back_ios, "Back", onClick = onBack)
                Spacer(Modifier.height(18.dp))
                ReText("My pages", 34, weight = FontWeight.Black, spacing = (-0.05).em)
                Spacer(Modifier.height(4.dp))
                ReText(
                    when (pages.size) {
                        0 -> "Pages you dress up show here"
                        1 -> "1 page you dressed up"
                        else -> "${pages.size} pages you dressed up. Hold one to take its look off"
                    },
                    14, weight = FontWeight.Medium, color = EditorMuted,
                )
                if (kinds.size > 1) {
                    Spacer(Modifier.height(16.dp))
                    ReChoice(listOf<RePageKind?>(null) + kinds, only, { it?.many ?: "All" }) { only = it }
                }
            }
        }
        if (pages.isEmpty()) item(span = { GridItemSpan(maxLineSpan) }) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth().padding(top = 56.dp, start = 20.dp, end = 20.dp)) {
                Box(Modifier.size(84.dp).clip(CircleShape).background(EditorChip), contentAlignment = Alignment.Center) {
                    Icon(painterResource(R.drawable.re_pages), contentDescription = null, tint = Color.White, modifier = Modifier.size(34.dp))
                }
                Spacer(Modifier.height(18.dp))
                ReText("Nothing here yet", 20, weight = FontWeight.Black, spacing = (-0.03).em)
                Spacer(Modifier.height(6.dp))
                androidx.compose.material3.Text(
                    "Open an album, an artist or a playlist and tap the sliders next to Play. That opens the ReEditor",
                    color = EditorMuted, fontSize = 14.sp, lineHeight = 20.sp, fontFamily = InterFontFamily, textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                )
            }
        }
        items(shown, key = { it.first.route }) { (info, look) ->
            Box {
                MyPageCard(info, look, onLong = { asking = info.route }) { if (asking == info.route) asking = null else onOpen(info) }
                if (asking == info.route) Column(
                    verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.matchParentSize().clip(RoundedCornerShape(26.dp)).background(Color(0xD9000000)).padding(14.dp),
                ) {
                    ReText("Take its look off?", 14, weight = FontWeight.Bold)
                    Box(
                        Modifier.reTap { asking = null; onForget(info) }.fillMaxWidth().height(40.dp).clip(CircleShape).background(Color(0xFFFF4D5E)),
                        contentAlignment = Alignment.Center,
                    ) { ReText("Take it off", 13, weight = FontWeight.Bold) }
                    Box(
                        Modifier.reTap { asking = null }.fillMaxWidth().height(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f)),
                        contentAlignment = Alignment.Center,
                    ) { ReText("Keep it", 13, weight = FontWeight.Bold) }
                }
            }
        }
    }
}

@Composable
private fun MyPageCard(info: RePageInfo, look: AlbumLook, onLong: () -> Unit, onClick: () -> Unit) {
    val back = look.background?.let { Color(it) } ?: Color(0xFF1B1B1F)
    val end = look.background2?.let { Color(it) } ?: back
    val ink = look.primary?.let { Color(it) } ?: Color.White
    val shape = RoundedCornerShape(26.dp)
    val art: Any? = look.artFile?.takeIf { look.artKind != MediaKind.VIDEO }?.let { File(it) } ?: info.cover
    val fx = look.coverFx
    Box(
        Modifier
            .reTap(scale = 0.96f, onLong = onLong, onClick = onClick)
            .fillMaxWidth()
            .aspectRatio(0.74f)
            .clip(shape)
            .background(Brush.verticalGradient(0.5f to back, 1f to end)),
    ) {
        Box(Modifier.fillMaxWidth().fillMaxHeight(0.72f).coverFxOverlay(fx)) {
            MiniArt(fx, art, 92.dp, place = true)
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient((0.6f - 0.35f * look.blend) to back.copy(alpha = 0f), 1f to back)))
        }
        Column(Modifier.align(Alignment.BottomStart).padding(14.dp)) {
            val logo = look.imageFile?.takeIf { look.mode == TitleMode.IMAGE && look.logoKind != MediaKind.VIDEO }
            if (logo != null) {
                AsyncImage(File(logo), contentDescription = info.title, contentScale = ContentScale.Fit, alignment = Alignment.BottomStart, modifier = Modifier.logoBlend(look.logoBlend).fillMaxWidth().height(44.dp))
            } else {
                val lettered = look.mode == TitleMode.FONT
                androidx.compose.material3.Text(
                    text = if (look.titleCaps) info.title.uppercase() else info.title,
                    color = ink, fontSize = 19.sp, lineHeight = 24.sp, maxLines = 2, overflow = TextOverflow.Ellipsis,
                    fontFamily = if (lettered) ReFonts.family(look.font) ?: look.titleFont.family else InterFontFamily,
                    fontWeight = if (lettered) ReFonts.weight(look.font) else FontWeight.ExtraBold,
                )
            }
            Spacer(Modifier.height(4.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                ReText(
                    listOf(info.kind.label, info.by).filter { it.isNotBlank() }.distinct().joinToString(" · "),
                    11, weight = FontWeight.SemiBold, color = (look.secondary?.let { Color(it) } ?: ink.copy(alpha = 0.7f)),
                )
            }
        }
        Box(Modifier.fillMaxSize().border(1.dp, Color.White.copy(alpha = 0.12f), shape))
    }
}
