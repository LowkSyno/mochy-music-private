// ReEditor.kt
// Re:Play's album page editor: a live phone-sized preview of the page with tools under it, in five tabs (artwork,
// title, colours, fonts, sound). nothing is saved until Done; Cancel throws away the files picked along the way

package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil3.compose.AsyncImage
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import androidx.palette.graphics.Palette
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.TopToaster
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import com.mochyy.mochymusic.ui.component.detail.coverFxOverlay
import com.mochyy.mochymusic.ui.component.detail.coverDrift
import androidx.compose.ui.draw.clipToBounds
import kotlinx.coroutines.flow.collectLatest
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import java.io.File

/** an album track the theme song can be picked from */
data class ReTrack(val id: String, val title: String, val artist: String = "", val seconds: Int? = null)

private enum class ReTab(val label: String) { STYLES("Styles"), ARTWORK("Artwork"), TITLE("Title"), COLORS("Colors"), EFFECTS("Effects"), FONTS("Fonts"), SOUND("Sound") }

private enum class ReSheet { BLEND, SIZE, TITLE_FONT, BODY_FONT, LYRICS_FONT, MANAGE_FONTS, THEME_SONG, PRIMARY, SECONDARY, TERTIARY, LYRICS, BACKGROUND, VIGNETTE, GRAIN, TINT, FIND_LOGO, FIND_ART, SONG_LOOP, TRIM, FRAME, FIND_CUTIN }

private val EditorInk = Color.White
private val EditorMuted = Color.White.copy(alpha = 0.55f)
private val EditorChip = Color.White.copy(alpha = 0.1f)

/**
 * the full-screen editor. [coverUrl] and [ambient] are the album's own picture and light, shown until something
 * replaces them; [tracks] are the songs a theme song can be picked from
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReEditor(
    albumId: String,
    title: String,
    artist: String,
    year: Int?,
    coverUrl: String?,
    ambient: AlbumAmbient?,
    tracks: List<ReTrack>,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val looks by AlbumLooks.all.collectAsState()
    val saved = looks[albumId]
    var draft by remember { mutableStateOf(saved ?: AlbumLook()) }
    // files copied in while editing; whatever isn't kept by Done is deleted again
    val fresh = remember { mutableStateListOf<String>() }
    var tab by remember { mutableStateOf(ReTab.STYLES) }
    // undo and redo: a change that sits still for a moment becomes one step, so a slider drag is one step, not fifty
    val past = remember { mutableStateListOf<AlbumLook>() }
    val ahead = remember { mutableStateListOf<AlbumLook>() }
    var settled by remember { mutableStateOf(draft) }
    LaunchedEffect(Unit) {
        androidx.compose.runtime.snapshotFlow { draft }.collectLatest { now ->
            kotlinx.coroutines.delay(350)
            if (now != settled) {
                past += settled
                if (past.size > 60) past.removeAt(0)
                ahead.clear()
                settled = now
            }
        }
    }
    fun undo() {
        val back = past.removeLastOrNull() ?: return
        ahead += draft
        settled = back
        draft = back
    }
    fun redo() {
        val next = ahead.removeLastOrNull() ?: return
        past += draft
        settled = next
        draft = next
    }
    var sheet by remember { mutableStateOf<ReSheet?>(null) }
    var busy by remember { mutableStateOf(false) }
    var busyText by remember { mutableStateOf("Copying…") }
    LaunchedEffect(Unit) { ReFonts.load(context) }

    // a file picked while editing is only kept if the saved look uses it
    fun dropFresh(keep: AlbumLook?) {
        fresh.filter { it != keep?.artFile && it != keep?.imageFile }.forEach { File(it).delete() }
        fresh.clear()
    }
    val cancel = {
        dropFresh(null)
        onDismiss()
    }
    val done = {
        val final = draft.takeIf { it != AlbumLook() }
        dropFresh(final)
        // replace lets go of the old look's files that the new one no longer uses
        AlbumLooks.replace(context, albumId, final)
        onDismiss()
    }

    // what the page wears where nothing's picked: the album's own light
    val swatches by produceSwatches(context, draft.artFile?.takeIf { draft.artKind == MediaKind.IMAGE } ?: coverUrl)

    // picking a file from the phone: artwork or logo, whatever kind it is
    var pickingFor by remember { mutableStateOf<String?>(null) }
    val mediaPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        val target = pickingFor
        pickingFor = null
        if (uri == null || target == null) return@rememberLauncherForActivityResult
        busy = true
        busyText = "Copying…"
        scope.launch {
            val kind = AlbumLooks.kindOf(context, uri)
            val path = AlbumLooks.keepMedia(context, albumId, uri, kind)
            busy = false
            if (path == null) {
                TopToaster.show("Couldn't use that file (videos up to 60 MB)", iconRes = R.drawable.image)
                return@launch
            }
            fresh += path
            draft = if (target == "art") {
                draft.copy(artFile = path, artKind = kind, artLoop = null, artLoopSong = null)
            } else {
                draft.copy(mode = TitleMode.IMAGE, imageFile = path, logoKind = kind, logoClipStart = 0L, logoClipEnd = 0L)
            }
        }
    }
    fun pick(target: String) {
        pickingFor = target
        mediaPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
    }
    val fontPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val name = ReFonts.add(context, uri)
            TopToaster.show(if (name != null) "Added $name" else "That file isn't a font this phone can read", iconRes = R.drawable.check)
        }
    }

    Dialog(
        onDismissRequest = cancel,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .background(Color.Black)
                .windowInsetsPadding(WindowInsets.statusBars)
                .windowInsetsPadding(WindowInsets.navigationBars),
        ) {
            // cancel, the name, done
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
            ) {
                TopPill("Cancel", filled = false, onClick = cancel)
                Spacer(Modifier.weight(1f))
                HistoryButton(enabled = past.isNotEmpty(), mirrored = false, label = "Undo") { undo() }
                Text("RE:EDITOR", color = EditorMuted, fontSize = 11.sp, fontFamily = FontFamily.Monospace, letterSpacing = 2.sp, modifier = Modifier.padding(horizontal = 10.dp))
                HistoryButton(enabled = ahead.isNotEmpty(), mirrored = true, label = "Redo") { redo() }
                Spacer(Modifier.weight(1f))
                TopPill("Done", filled = draft != (saved ?: AlbumLook()), onClick = done)
            }

            // the page as it'll look
            Box(Modifier.weight(1f).fillMaxWidth().padding(vertical = 6.dp), contentAlignment = Alignment.Center) {
                PagePreview(draft, title, artist, year, coverUrl, ambient, Modifier.fillMaxHeight().aspectRatio(0.47f))
                if (busy) {
                    Text(
                        busyText,
                        color = Color.White,
                        fontSize = 13.sp,
                        modifier = Modifier.clip(CircleShape).background(Color.Black.copy(alpha = 0.7f)).padding(horizontal = 14.dp, vertical = 8.dp),
                    )
                }
            }

            // the tab's tools
            AnimatedContent(tab, transitionSpec = { fadeIn(tween(180)) togetherWith fadeOut(tween(120)) }, label = "reTools") { t ->
                Row(
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp, vertical = 10.dp),
                ) {
                    when (t) {
                        ReTab.STYLES -> {
                            Tool("Magic", picked = false, preview = { Text("✦", color = Color.White, fontSize = 22.sp) }) {
                                draft = magicColors(draft, swatches, ambient)
                            }
                            ReStyles.forEach { style ->
                                Tool(style.name, picked = style.applyTo(draft) == draft, preview = { StyleDot(style) }) {
                                    draft = style.applyTo(draft)
                                }
                            }
                            Divider()
                            Tool("Copy look", picked = false, preview = { ToolIcon(R.drawable.content_copy) }) {
                                ReClipboard.copy(draft)
                                TopToaster.show("Look copied, open another album's ReEditor to paste it", iconRes = R.drawable.content_copy)
                            }
                            if (ReClipboard.look != null) {
                                Tool("Paste look", picked = false, preview = { ToolIcon(R.drawable.add) }) {
                                    ReClipboard.pasteOnto(draft)?.let { draft = it }
                                }
                            }
                        }
                        ReTab.EFFECTS -> {
                            Tool("Vignette", picked = draft.vignette > 0.01f, preview = { VignetteDot() }) { sheet = ReSheet.VIGNETTE }
                            Tool("Grain", picked = draft.grain > 0.01f, preview = { GrainDot() }) { sheet = ReSheet.GRAIN }
                            ColorTool("Tint", draft.tint) { sheet = ReSheet.TINT }
                            Tool("Drift", picked = draft.drift, preview = { ToolIcon(R.drawable.replay) }) { draft = draft.copy(drift = !draft.drift) }
                            Divider()
                            Tool("Clear", picked = false, preview = { ToolIcon(R.drawable.close) }) {
                                draft = draft.copy(vignette = 0f, grain = 0f, tint = null, tintAmount = 0.5f, drift = false)
                            }
                        }
                        ReTab.ARTWORK -> {
                            Tool("Original", picked = draft.artFile == null && draft.artLoop == null, preview = { CoverDot(coverUrl) }) {
                                draft = draft.copy(artFile = null, artLoop = null, artLoopSong = null)
                            }
                            Tool("From Files", picked = draft.artFile != null, preview = {
                                draft.artFile?.let { ReMediaView(it, draft.artKind, Modifier.fillMaxSize(), playing = false) } ?: ToolIcon(R.drawable.folder)
                            }) { pick("art") }
                            Tool("Song loop", picked = draft.artLoop != null, preview = { ToolIcon(R.drawable.music_note) }) { sheet = ReSheet.SONG_LOOP }
                            Tool("YouTube", picked = false, preview = { ToolIcon(R.drawable.slow_motion_video) }) { sheet = ReSheet.FIND_ART }
                            Tool("Moving", picked = draft.motion && draft.artFile == null && draft.artLoop == null, preview = { ToolIcon(R.drawable.replay) }) { draft = draft.copy(motion = !draft.motion) }
                            Divider()
                            if (draft.artFile != null || draft.artLoop != null) {
                                Tool("Whole picture", picked = !draft.artFill, preview = { ToolIcon(R.drawable.fullscreen_exit) }) {
                                    draft = draft.copy(artFill = !draft.artFill)
                                    TopToaster.show(
                                        if (draft.artFill) "Artwork crops to fill the space" else "The whole picture shows, nothing cut off",
                                        iconRes = R.drawable.image,
                                    )
                                }
                            }
                            Tool("Full page", picked = draft.fullPage, preview = { ToolIcon(R.drawable.fullscreen) }) {
                                draft = draft.copy(fullPage = !draft.fullPage)
                                TopToaster.show(if (draft.fullPage) "The artwork now sits behind the whole page" else "The artwork is back in its band at the top", iconRes = R.drawable.fullscreen)
                            }
                            Tool("Blend", picked = sheet == ReSheet.BLEND, preview = { ToolIcon(R.drawable.gradient) }) { sheet = ReSheet.BLEND }
                        }
                        ReTab.TITLE -> {
                            Tool("Text", picked = draft.mode == TitleMode.DEFAULT, preview = { Aa(null) }) { draft = draft.copy(mode = TitleMode.DEFAULT) }
                            Tool("Font", picked = draft.mode == TitleMode.FONT, preview = { Aa(ReFonts.family(draft.font) ?: draft.titleFont.family) }) {
                                draft = draft.copy(mode = TitleMode.FONT)
                                sheet = ReSheet.TITLE_FONT
                            }
                            Tool("Logo", picked = draft.mode == TitleMode.IMAGE, preview = {
                                draft.imageFile?.let { ReMediaView(it, draft.logoKind, Modifier.fillMaxSize().padding(6.dp), fill = false, playing = false) } ?: ToolIcon(R.drawable.image)
                            }) {
                                if (draft.imageFile != null && draft.mode != TitleMode.IMAGE) draft = draft.copy(mode = TitleMode.IMAGE) else pick("logo")
                            }
                            Tool("Artist logo", picked = false, preview = { ToolIcon(R.drawable.person) }) {
                                if (busy) return@Tool
                                busy = true
                                scope.launch {
                                    val path = findArtistLogo(context, albumId, artist)
                                    busy = false
                                    when (path) {
                                        null -> TopToaster.show("No see-through logo found for $artist", iconRes = R.drawable.image)
                                        NeedsKey -> TopToaster.show("Add a fanart.tv key in Settings → Integrations to find logos", iconRes = R.drawable.image)
                                        else -> {
                                            fresh += path
                                            draft = draft.copy(mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.IMAGE, logoBlend = LogoBlend.NONE, logoClipStart = 0L, logoClipEnd = 0L)
                                        }
                                    }
                                }
                            }
                            Tool("Find on YouTube", picked = false, preview = { ToolIcon(R.drawable.slow_motion_video) }) { sheet = ReSheet.FIND_LOGO }
                            Tool("Cut-in", picked = draft.mode == TitleMode.IMAGE && draft.logoShape > 0f, preview = { Box(Modifier.size(width = 30.dp, height = 10.dp).clip(RoundedCornerShape(3.dp)).background(Color.White)) }) { sheet = ReSheet.FIND_CUTIN }
                            if (draft.mode == TitleMode.IMAGE && draft.imageFile != null) {
                                if (draft.logoKind == MediaKind.VIDEO) {
                                    Tool("Trim", picked = draft.logoClipStart > 0L || draft.logoClipEnd > 0L, preview = { ToolIcon(R.drawable.timer) }) { sheet = ReSheet.TRIM }
                                }
                                Tool("Frame", picked = draft.logoShape > 0f, preview = { ToolIcon(R.drawable.crop) }) { sheet = ReSheet.FRAME }
                                Tool("Blend in", picked = draft.logoBlend != LogoBlend.NONE, preview = {
                                    Text(draft.logoBlend.label, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }) {
                                    // the green screen cut-out needs android 13, so older phones skip it
                                    val all = LogoBlend.entries.filter { it != LogoBlend.KEY_GREEN || greenKeyWorks }
                                    draft = draft.copy(logoBlend = all[(all.indexOf(draft.logoBlend) + 1) % all.size])
                                }
                                if (draft.logoKind == MediaKind.IMAGE) {
                                    Tool("Cut out", picked = false, preview = { ToolIcon(R.drawable.gradient) }) {
                                        val from = draft.imageFile ?: return@Tool
                                        if (busy) return@Tool
                                        busy = true
                                        scope.launch {
                                            val path = AlbumLooks.cutOut(context, albumId, from)
                                            busy = false
                                            if (path == null) {
                                                TopToaster.show("Couldn't cut that one out", iconRes = R.drawable.image)
                                            } else {
                                                fresh += path
                                                draft = draft.copy(imageFile = path, logoBlend = LogoBlend.NONE)
                                                TopToaster.show("Background cut out", iconRes = R.drawable.check)
                                            }
                                        }
                                    }
                                }
                            }
                            Divider()
                            Tool("Size", picked = sheet == ReSheet.SIZE, preview = { ToolIcon(R.drawable.tune) }) { sheet = ReSheet.SIZE }
                        }
                        ReTab.COLORS -> {
                            ColorTool("Primary", draft.primary) { sheet = ReSheet.PRIMARY }
                            ColorTool("Secondary", draft.secondary) { sheet = ReSheet.SECONDARY }
                            ColorTool("Tertiary", draft.tertiary) { sheet = ReSheet.TERTIARY }
                            ColorTool("Lyrics", draft.lyrics) { sheet = ReSheet.LYRICS }
                            ColorTool("Background", draft.background) { sheet = ReSheet.BACKGROUND }
                            Divider()
                            Tool("Magic", picked = false, preview = { Text("✦", color = Color.White, fontSize = 22.sp) }) {
                                draft = magicColors(draft, swatches, ambient)
                            }
                        }
                        ReTab.FONTS -> {
                            Tool("Title", picked = draft.mode == TitleMode.FONT, preview = { Aa(ReFonts.family(draft.font) ?: draft.titleFont.family) }) { sheet = ReSheet.TITLE_FONT }
                            Tool("Body", picked = draft.bodyFont != null, preview = { Aa(ReFonts.family(draft.bodyFont)) }) { sheet = ReSheet.BODY_FONT }
                            Tool("Lyrics", picked = draft.lyricsFont != null, preview = { Aa(ReFonts.family(draft.lyricsFont)) }) { sheet = ReSheet.LYRICS_FONT }
                            Divider()
                            Tool("Add font", picked = false, preview = { ToolIcon(R.drawable.add) }) {
                                if (ReFonts.supported) fontPicker.launch(arrayOf("font/ttf", "font/otf", "application/x-font-ttf", "application/x-font-otf", "application/octet-stream", "font/*"))
                                else TopToaster.show("Your own fonts need Android 8 or newer", iconRes = R.drawable.close)
                            }
                            Tool("Manage", picked = false, preview = { ToolIcon(R.drawable.folder) }) { sheet = ReSheet.MANAGE_FONTS }
                        }
                        ReTab.SOUND -> {
                            Tool("Theme song", picked = draft.themeSongId != null, preview = { ToolIcon(R.drawable.music_note) }) { sheet = ReSheet.THEME_SONG }
                            Tool("Over music", picked = draft.themeOverMusic, preview = { ToolIcon(R.drawable.playlist_play) }) { draft = draft.copy(themeOverMusic = !draft.themeOverMusic) }
                            Tool("Clip sound", picked = draft.clipSound, preview = { ToolIcon(if (draft.clipSound) R.drawable.volume_up else R.drawable.volume_off) }) { draft = draft.copy(clipSound = !draft.clipSound) }
                        }
                    }
                }
            }

            // the tabs, with a dot under any that changed something
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                Row(
                    Modifier
                        .weight(1f)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.08f))
                        .horizontalScroll(rememberScrollState())
                        .padding(4.dp),
                ) {
                    ReTab.entries.forEach { t ->
                        val on = t == tab
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (on) Color.White.copy(alpha = 0.16f) else Color.Transparent)
                                .clickable { tab = t }
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                        ) {
                            Text(t.label.uppercase(), color = if (on) Color.White else EditorMuted, fontSize = 12.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.6.sp)
                            Box(Modifier.padding(top = 3.dp).size(4.dp).clip(CircleShape).background(if (changed(t, draft)) Color.White else Color.Transparent))
                        }
                    }
                }
                Spacer(Modifier.width(10.dp))
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(48.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.08f))
                        .clickable {
                            draft = AlbumLook()
                            TopToaster.show("Back to the album's own look", iconRes = R.drawable.undo)
                        },
                ) { Icon(painterResource(R.drawable.undo), contentDescription = "Reset", tint = Color.White, modifier = Modifier.size(20.dp)) }
            }
        }

        // the bigger tools open in a sheet over the editor
        sheet?.let { open ->
            ModalBottomSheet(
                onDismissRequest = { sheet = null },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = Color(0xFF161616),
                contentColor = Color.White,
            ) {
                Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
                    when (open) {
                        ReSheet.BLEND -> SliderSheet("Blend", "How far the artwork melts into the page", draft.blend, 0f..1f, "${(draft.blend * 100).toInt()}%") { draft = draft.copy(blend = it) }
                        ReSheet.SIZE -> SliderSheet("Title size", null, draft.size, 0.5f..2f, "${(draft.size * 100).toInt()}%") { draft = draft.copy(size = it) }
                        ReSheet.TITLE_FONT -> FontSheet("Title font", draft.font, allowApp = false) { draft = draft.copy(mode = TitleMode.FONT, font = it ?: TitleFont.DISPLAY.name) }
                        ReSheet.BODY_FONT -> FontSheet("Body font", draft.bodyFont, allowApp = true) { draft = draft.copy(bodyFont = it) }
                        ReSheet.LYRICS_FONT -> FontSheet("Lyrics font", draft.lyricsFont, allowApp = true) { draft = draft.copy(lyricsFont = it) }
                        ReSheet.MANAGE_FONTS -> ManageFonts(context, onAdd = {
                            if (ReFonts.supported) fontPicker.launch(arrayOf("font/ttf", "font/otf", "application/x-font-ttf", "application/x-font-otf", "application/octet-stream", "font/*"))
                        }) { gone ->
                            if (draft.font == gone) draft = draft.copy(font = TitleFont.DISPLAY.name)
                            if (draft.bodyFont == gone) draft = draft.copy(bodyFont = null)
                            if (draft.lyricsFont == gone) draft = draft.copy(lyricsFont = null)
                        }
                        ReSheet.THEME_SONG -> ThemeSongSheet(tracks, draft.themeSongId) { t ->
                            draft = draft.copy(themeSongId = t?.id, themeSongTitle = t?.title)
                            sheet = null
                        }
                        ReSheet.PRIMARY -> ColorSheet("Primary", "The title and the song names", draft.primary, swatches) { draft = draft.copy(primary = it) }
                        ReSheet.SECONDARY -> ColorSheet("Secondary", "Artists, tags and the smaller text", draft.secondary, swatches) { draft = draft.copy(secondary = it) }
                        ReSheet.TERTIARY -> ColorSheet("Tertiary", "The Play button and the page's buttons", draft.tertiary, swatches) { draft = draft.copy(tertiary = it) }
                        ReSheet.LYRICS -> ColorSheet("Lyrics", "The lyrics while a song from this album plays", draft.lyrics, swatches) { draft = draft.copy(lyrics = it) }
                        ReSheet.BACKGROUND -> ColorSheet("Background", "The page behind everything", draft.background, swatches) { draft = draft.copy(background = it) }
                        ReSheet.VIGNETTE -> SliderSheet("Vignette", "Darker corners round the artwork", draft.vignette, 0f..1f, "${(draft.vignette * 100).toInt()}%") { draft = draft.copy(vignette = it) }
                        ReSheet.GRAIN -> SliderSheet("Grain", "Film grain over the artwork", draft.grain, 0f..1f, "${(draft.grain * 100).toInt()}%") { draft = draft.copy(grain = it) }
                        ReSheet.FIND_LOGO -> ClipFinder(albumId, ClipUse.LOGO, "$title logo animation") { path ->
                            fresh += path
                            draft = draft.copy(
                                mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.VIDEO,
                                logoBlend = LogoBlend.DROP_BLACK, logoClipStart = 0L, logoClipEnd = 0L,
                            )
                            sheet = null
                            TopToaster.show("Logo added. Trim cuts it, Blend in changes how it melts in", iconRes = R.drawable.check)
                        }
                        ReSheet.FIND_ART -> ClipFinder(albumId, ClipUse.ARTWORK, "${artist.substringBefore(",").trim()} $title visualizer") { path ->
                            fresh += path
                            draft = draft.copy(artFile = path, artKind = MediaKind.VIDEO, artLoop = null, artLoopSong = null)
                            sheet = null
                            TopToaster.show("Moving artwork added", iconRes = R.drawable.check)
                        }
                        ReSheet.SONG_LOOP -> SongLoopSheet(tracks, draft.artLoopSong, title, artist) { url, song ->
                            draft = draft.copy(artFile = null, artLoop = url, artLoopSong = song)
                            sheet = null
                        }
                        ReSheet.FIND_CUTIN -> ClipFinder(albumId, ClipUse.LOGO, "$title cut-in animation") { path ->
                            fresh += path
                            // a cut-in: a thin moving strip, zoomed a little so the black bars round most clips fall away
                            draft = draft.copy(
                                mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.VIDEO,
                                logoBlend = LogoBlend.NONE, logoClipStart = 0L, logoClipEnd = 0L,
                                logoShape = 3.2f, logoWidth = 0.8f, logoZoom = 1.15f, logoFocusX = 0.5f, logoFocusY = 0.5f,
                            )
                            sheet = ReSheet.FRAME
                            TopToaster.show("Cut-in added. Drag it to pick the part that shows", iconRes = R.drawable.check)
                        }
                        ReSheet.FRAME -> draft.imageFile?.let { path ->
                            FrameSheet(path, draft) { draft = it }
                        }
                        ReSheet.TRIM -> draft.imageFile?.let { path ->
                            TrimSheet(path, draft.logoClipStart, draft.logoClipEnd) { a, b -> draft = draft.copy(logoClipStart = a, logoClipEnd = b) }
                        }
                        ReSheet.TINT -> {
                            ColorSheet("Tint", "Colours the artwork, grey turns it black and white", draft.tint, swatches) { draft = draft.copy(tint = it) }
                            Spacer(Modifier.height(18.dp))
                            SliderSheet("Strength", null, draft.tintAmount, 0f..1f, "${(draft.tintAmount * 100).toInt()}%") { draft = draft.copy(tintAmount = it) }
                        }
                    }
                }
            }
        }
    }
}

private fun changed(tab: ReTab, l: AlbumLook): Boolean = when (tab) {
    ReTab.STYLES -> ReStyles.any { it.applyTo(l) == l }
    ReTab.EFFECTS -> l.vignette > 0.01f || l.grain > 0.01f || l.tint != null || l.drift
    ReTab.ARTWORK -> l.artFile != null || l.artLoop != null || l.fullPage || !l.motion || l.blend != 0.5f
    ReTab.TITLE -> l.mode != TitleMode.DEFAULT || l.size != 1f || l.logoClipStart > 0L || l.logoClipEnd > 0L
    ReTab.COLORS -> l.primary != null || l.secondary != null || l.tertiary != null || l.lyrics != null || l.background != null
    ReTab.FONTS -> l.bodyFont != null || l.lyricsFont != null || (l.mode == TitleMode.FONT && l.font != TitleFont.DISPLAY.name)
    ReTab.SOUND -> l.themeSongId != null || l.clipSound || l.themeOverMusic
}

/** colours picked for you from the artwork: its strongest colour as the page, readable inks over it, a bright accent */
private fun magicColors(look: AlbumLook, swatches: List<Color>, ambient: AlbumAmbient?): AlbumLook {
    val page = swatches.firstOrNull() ?: ambient?.page ?: Color(0xFF202020)
    val light = page.luminance() > 0.45f
    val ink = if (light) Color(0xFF101010) else Color.White
    val accent = swatches.drop(1).maxByOrNull { colorDistance(it, page) } ?: ambient?.accent ?: ink
    return look.copy(
        background = page.toArgb(),
        primary = ink.toArgb(),
        secondary = ink.copy(alpha = 0.7f).toArgb(),
        tertiary = accent.toArgb(),
        lyrics = (if (colorDistance(accent, page) > 0.35f) accent else ink).toArgb(),
    )
}

private fun colorDistance(a: Color, b: Color): Float {
    val dr = a.red - b.red
    val dg = a.green - b.green
    val db = a.blue - b.blue
    return kotlin.math.sqrt(dr * dr + dg * dg + db * db)
}

// the artwork's main colours, most common first, for the colour sheets and the magic button
@Composable
private fun produceSwatches(context: Context, source: String?) = androidx.compose.runtime.produceState(emptyList<Color>(), source) {
    if (source == null) return@produceState
    value = withContext(Dispatchers.IO) {
        runCatching {
            val request = ImageRequest.Builder(context)
                .data(if (source.startsWith("/")) File(source) else source)
                .size(128, 128)
                .allowHardware(false)
                .build()
            val bitmap = context.imageLoader.execute(request).image?.toBitmap() ?: return@runCatching emptyList()
            Palette.from(bitmap).maximumColorCount(16).generate().swatches
                .sortedByDescending { it.population }
                .map { Color(it.rgb) }
                .take(8)
        }.getOrDefault(emptyList())
    }
}

// ---- the preview ------------------------------------------------------------------------------------------------

@Composable
private fun PagePreview(look: AlbumLook, title: String, artist: String, year: Int?, coverUrl: String?, ambient: AlbumAmbient?, modifier: Modifier) {
    val page = look.background?.let { Color(it) } ?: ambient?.page ?: Color(0xFF1C1C1C)
    val ink = look.primary?.let { Color(it) } ?: Color.White
    val muted = look.secondary?.let { Color(it) } ?: ink.copy(alpha = 0.62f)
    val accent = look.tertiary?.let { Color(it) } ?: ambient?.accent ?: Color.White
    val body = ReFonts.family(look.bodyFont)
    val shape = RoundedCornerShape(34.dp)
    BoxWithConstraints(
        modifier
            .clip(shape)
            .background(page)
            .border(1.dp, Color.White.copy(alpha = 0.14f), shape),
    ) {
        val h = maxHeight
        // the artwork band, melting into the page as the blend says
        Box(
            Modifier
                .fillMaxWidth()
                // full page, the artwork runs behind everything and only sinks into the page colour
                .height(if (look.fullPage) h else h * 0.66f)
                .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    drawRect(
                        if (look.fullPage) {
                            Brush.verticalGradient(
                                0f to Color.White,
                                0.3f to Color.White.copy(alpha = 0.8f),
                                0.62f to Color.White.copy(alpha = 0.38f),
                                1f to Color.White.copy(alpha = 0.14f),
                            )
                        } else {
                            // the same melt as the page: higher up, and over more steps
                            val from = 0.62f - 0.42f * look.blend
                            val mid = 0.88f - 0.26f * look.blend
                            Brush.verticalGradient(
                                0f to Color.White,
                                from to Color.White,
                                (from + (mid - from) * 0.35f) to Color.White.copy(alpha = 0.84f),
                                (from + (mid - from) * 0.7f) to Color.White.copy(alpha = 0.54f),
                                mid to Color.White.copy(alpha = 0.2f),
                                0.97f to Color.Transparent,
                            )
                        },
                        blendMode = BlendMode.DstIn,
                    )
                },
        ) {
            Box(Modifier.fillMaxSize().coverFxOverlay(look.coverFx)) {
                Box(Modifier.fillMaxSize().clipToBounds().coverDrift(look.drift)) {
                    if (look.artFile != null) {
                        ReArtwork(look.copy(clipSound = false), Modifier.fillMaxSize())
                    } else {
                        AsyncImage(model = coverUrl, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                        // a song's moving background plays over the cover once it's loaded, like on the page
                        look.artLoop?.let { url ->
                            if (!look.artFill) LoopPreview(url, Modifier.fillMaxSize().wholeBackdrop())
                            LoopPreview(url, Modifier.fillMaxSize(), whole = !look.artFill)
                        }
                    }
                }
            }
        }
        Column(
            Modifier
                .fillMaxWidth()
                .padding(top = h * 0.5f)
                .padding(horizontal = 14.dp),
        ) {
            // the title, the way the page will draw it, shrunk to the preview
            Box(Modifier.heightIn(min = 30.dp), contentAlignment = Alignment.CenterStart) {
                when {
                    look.mode == TitleMode.IMAGE && look.imageFile != null -> Box(Modifier.fillMaxWidth(0.85f)) {
                        LogoMedia(look.imageFile, look, height = 46.dp)
                    }
                    else -> Text(
                        title,
                        color = ink,
                        fontFamily = if (look.mode == TitleMode.FONT) ReFonts.family(look.font) ?: look.titleFont.family else body,
                        fontWeight = if (look.mode == TitleMode.FONT) ReFonts.weight(look.font) else FontWeight.Bold,
                        fontSize = (19f * look.size).sp,
                        lineHeight = (21f * look.size).sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            Spacer(Modifier.height(6.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                listOfNotNull("Album", year?.toString()).forEach {
                    Text(
                        it, color = muted, fontSize = 8.sp, fontFamily = body,
                        modifier = Modifier.clip(CircleShape).border(0.7.dp, muted.copy(alpha = 0.5f), CircleShape).padding(horizontal = 6.dp, vertical = 1.dp),
                    )
                }
            }
            Spacer(Modifier.height(6.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(11.dp).clip(CircleShape).background(muted.copy(alpha = 0.5f)))
                Spacer(Modifier.width(5.dp))
                Text(artist, color = ink.copy(alpha = 0.9f), fontSize = 9.sp, fontFamily = body, fontWeight = FontWeight.SemiBold, maxLines = 1)
            }
            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                MiniCircle(muted) { Text("☆", color = ink, fontSize = 10.sp) }
                Spacer(Modifier.width(5.dp))
                MiniCircle(muted) { Text("+", color = ink, fontSize = 11.sp) }
                Spacer(Modifier.weight(1f))
                Icon(painterResource(R.drawable.shuffle), contentDescription = null, tint = ink, modifier = Modifier.size(12.dp))
                Spacer(Modifier.width(10.dp))
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.size(30.dp).clip(CircleShape).background(accent),
                ) {
                    Icon(painterResource(R.drawable.play), contentDescription = null, tint = if (accent.luminance() > 0.5f) Color.Black else Color.White, modifier = Modifier.size(13.dp))
                }
            }
            Spacer(Modifier.height(10.dp))
            repeat(2) { i ->
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 3.dp)) {
                    Text("${i + 1}", color = muted, fontSize = 8.sp, fontFamily = body, modifier = Modifier.width(12.dp))
                    Column {
                        Box(Modifier.width(if (i == 0) 90.dp else 70.dp).height(5.dp).clip(CircleShape).background(ink.copy(alpha = 0.8f)))
                        Spacer(Modifier.height(3.dp))
                        Box(Modifier.width(50.dp).height(4.dp).clip(CircleShape).background(muted.copy(alpha = 0.6f)))
                    }
                }
            }
        }
        // the floating bar and mini player, wearing the page's colours
        Column(Modifier.align(Alignment.BottomCenter).padding(horizontal = 10.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                MiniCircle(ink.copy(alpha = 0.3f), size = 26) { Text("‹", color = ink, fontSize = 13.sp) }
                Spacer(Modifier.weight(1f))
                Row(
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.clip(CircleShape).background(lerpColor(page, Color.Black, 0.35f).copy(alpha = 0.85f)).padding(horizontal = 12.dp, vertical = 6.dp),
                ) {
                    listOf(R.drawable.home, R.drawable.library_music, R.drawable.search_outline).forEach {
                        Icon(painterResource(it), contentDescription = null, tint = ink.copy(alpha = 0.8f), modifier = Modifier.size(12.dp))
                    }
                }
            }
            Spacer(Modifier.height(6.dp))
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(lerpColor(page, Color.Black, 0.35f).copy(alpha = 0.9f))
                    .padding(6.dp),
            ) {
                Box(Modifier.size(22.dp).clip(RoundedCornerShape(5.dp))) {
                    if (look.artFile != null && look.artKind == MediaKind.IMAGE) ReMediaView(look.artFile, look.artKind, Modifier.fillMaxSize())
                    else AsyncImage(model = coverUrl, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                }
                Spacer(Modifier.width(7.dp))
                Column(Modifier.weight(1f)) {
                    Text(look.themeSongTitle ?: title, color = ink, fontSize = 9.sp, fontWeight = FontWeight.Bold, fontFamily = body, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(artist, color = muted, fontSize = 8.sp, fontFamily = body, maxLines = 1)
                }
                Icon(painterResource(R.drawable.pause), contentDescription = null, tint = ink, modifier = Modifier.size(12.dp))
                Spacer(Modifier.width(8.dp))
                Icon(painterResource(R.drawable.skip_next), contentDescription = null, tint = ink, modifier = Modifier.size(12.dp))
                Spacer(Modifier.width(4.dp))
            }
        }
    }
}

private fun lerpColor(a: Color, b: Color, t: Float) = androidx.compose.ui.graphics.lerp(a, b, t)

@Composable
private fun MiniCircle(ring: Color, size: Int = 20, content: @Composable () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.size(size.dp).clip(CircleShape).border(0.8.dp, ring, CircleShape),
    ) { content() }
}

// ---- the tool row ------------------------------------------------------------------------------------------------

@Composable
private fun Tool(label: String, picked: Boolean, preview: @Composable () -> Unit, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(66.dp)) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(60.dp)
                .clip(RoundedCornerShape(20.dp))
                .background(EditorChip)
                .border(if (picked) 2.5.dp else 0.dp, if (picked) Color.White else Color.Transparent, RoundedCornerShape(20.dp))
                .clickable(onClick = onClick),
        ) { preview() }
        Spacer(Modifier.height(6.dp))
        Text(label, color = if (picked) EditorInk else EditorMuted, fontSize = 11.sp, maxLines = 1, fontWeight = if (picked) FontWeight.SemiBold else FontWeight.Normal)
    }
}

@Composable
private fun ColorTool(label: String, argb: Int?, onClick: () -> Unit) {
    Tool(label, picked = argb != null, preview = {
        if (argb == null) {
            Text("A", color = EditorMuted, fontSize = 13.sp, fontWeight = FontWeight.Bold)
        } else {
            Box(Modifier.size(34.dp).clip(CircleShape).background(Color(argb)).border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape))
        }
    }, onClick = onClick)
}

@Composable
private fun Divider() {
    Box(Modifier.padding(top = 14.dp).width(1.dp).height(32.dp).background(Color.White.copy(alpha = 0.15f)))
}

@Composable
private fun ToolIcon(res: Int) {
    Icon(painterResource(res), contentDescription = null, tint = Color.White, modifier = Modifier.size(24.dp))
}

@Composable
private fun Aa(family: FontFamily?) {
    Text("Aa", color = Color.White, fontSize = 22.sp, fontFamily = family)
}

@Composable
private fun CoverDot(url: String?) {
    AsyncImage(model = url, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
}

@Composable
private fun TopPill(text: String, filled: Boolean, onClick: () -> Unit) {
    Text(
        text,
        color = if (filled) Color.Black else Color.White,
        fontSize = 15.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (filled) Color.White else Color.White.copy(alpha = 0.12f))
            .clickable(onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 9.dp),
    )
}

// ---- the sheets ------------------------------------------------------------------------------------------------

@Composable
private fun SheetTitle(title: String, sub: String?) {
    Text(title, fontSize = 20.sp, fontWeight = FontWeight.Bold)
    if (sub != null) Text(sub, fontSize = 13.sp, color = EditorMuted)
    Spacer(Modifier.height(14.dp))
}

@Composable
private fun SliderSheet(title: String, sub: String?, value: Float, range: ClosedFloatingPointRange<Float>, shown: String, onChange: (Float) -> Unit) {
    SheetTitle(title, sub)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Slider(
            value = value,
            onValueChange = onChange,
            valueRange = range,
            modifier = Modifier.weight(1f),
            colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = Color.White, inactiveTrackColor = Color.White.copy(alpha = 0.18f)),
        )
        Text(shown, color = EditorMuted, fontSize = 13.sp, modifier = Modifier.padding(start = 12.dp).width(44.dp))
    }
}

@Composable
private fun FontSheet(title: String, current: String?, allowApp: Boolean, onPick: (String?) -> Unit) {
    val added by ReFonts.all.collectAsState()
    SheetTitle(title, if (added.isEmpty()) "Add your own .ttf or .otf from Fonts › Add font" else null)
    val keys = buildList {
        if (allowApp) add(null)
        TitleFont.entries.forEach { add(it.name) }
        added.forEach { add(it.key) }
    }
    LazyColumn(Modifier.heightIn(max = 420.dp)) {
        items(keys) { key ->
            val on = key == current
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (on) Color.White.copy(alpha = 0.12f) else Color.Transparent)
                    .clickable { onPick(key) }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            ) {
                Text(ReFonts.label(key), fontFamily = ReFonts.family(key), fontWeight = ReFonts.weight(key), fontSize = 20.sp, modifier = Modifier.weight(1f), maxLines = 1)
                if (on) Icon(painterResource(R.drawable.check), contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
private fun ManageFonts(context: Context, onAdd: () -> Unit, onGone: (String) -> Unit) {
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
private fun ThemeSongSheet(tracks: List<ReTrack>, current: String?, onPick: (ReTrack?) -> Unit) {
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
private fun SongLoopSheet(tracks: List<ReTrack>, current: String?, album: String, albumArtist: String, onPick: (String, String) -> Unit) {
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
private fun FrameSheet(path: String, look: AlbumLook, onChange: (AlbumLook) -> Unit) {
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
        SliderSheet("Width", null, look.logoWidth, 0.3f..1f, "${(look.logoWidth * 100).toInt()}%") { onChange(current.copy(logoWidth = it)) }
        SliderSheet("Zoom", null, look.logoZoom, 1f..4f, "%.1fx".format(look.logoZoom)) { onChange(current.copy(logoZoom = it)) }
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
private fun TrimSheet(path: String, start: Long, end: Long, onChange: (Long, Long) -> Unit) {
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
private fun ColorSheet(title: String, sub: String, current: Int?, swatches: List<Color>, onPick: (Int?) -> Unit) {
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


// ---- the new tools' bits ----------------------------------------------------------------------------------------

@Composable
private fun HistoryButton(enabled: Boolean, mirrored: Boolean, label: String, onClick: () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(36.dp)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = if (enabled) 0.1f else 0.04f))
            .clickable(enabled = enabled, onClick = onClick),
    ) {
        Icon(
            painterResource(R.drawable.undo),
            contentDescription = label,
            tint = Color.White.copy(alpha = if (enabled) 1f else 0.3f),
            modifier = Modifier.size(18.dp).graphicsLayer { if (mirrored) scaleX = -1f },
        )
    }
}

/** a style's preview: its page colour with its accent sweeping across */
@Composable
private fun StyleDot(style: ReStyle) {
    val (page, accent) = style.dot
    Box(
        Modifier
            .size(38.dp)
            .clip(CircleShape)
            .background(Brush.linearGradient(listOf(Color(page), Color(page), Color(accent))))
            .border(1.dp, Color.White.copy(alpha = 0.3f), CircleShape),
    )
}

@Composable
private fun VignetteDot() {
    Box(
        Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(Brush.radialGradient(0f to Color(0xFFBBBBBB), 0.5f to Color(0xFF888888), 1f to Color.Black)),
    )
}

@Composable
private fun GrainDot() {
    Box(
        Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(Color(0xFF6A6A6A))
            .drawWithContent {
                drawContent()
                drawRect(com.mochyy.mochymusic.ui.component.FrostGrainBrush, alpha = 0.8f)
            },
    )
}


// what findArtistLogo hands back when there's no fanart.tv key to look with
private const val NeedsKey = "needs-key"

/**
 * the artist's see-through hd logo from fanart.tv, saved into the album's folder. it uses the key from
 * settings → integrations; with none set it says so instead of looking
 */
private suspend fun findArtistLogo(context: Context, albumId: String, artist: String): String? {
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
