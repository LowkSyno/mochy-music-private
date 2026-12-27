// ReEditor.kt
// the full-screen editor for how one album's page looks. a live copy of the page sits in the middle and answers to
// fingers; under it a dock of tools, one panel open at a time. undo and redo, hold to see it without your changes, styles
// made from the cover, styles you saved, and a look as a code for a friend. nothing touches the page until it's saved
package com.mochyy.mochymusic.ui.screens.album

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.allowHardware
import coil3.toBitmap
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.HapticCue
import com.mochyy.mochymusic.ui.component.LocalMochyHaptics
import com.mochyy.mochymusic.ui.component.TopToastHost
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.component.detail.ArtShape
import com.mochyy.mochymusic.ui.component.detail.ButtonFill
import com.mochyy.mochymusic.ui.component.detail.ButtonShape
import com.mochyy.mochymusic.ui.component.detail.ChipStyle
import com.mochyy.mochymusic.ui.component.detail.CoverAir
import com.mochyy.mochymusic.ui.component.detail.RowStyle
import com.mochyy.mochymusic.ui.component.detail.ThumbShape
import com.mochyy.mochymusic.ui.component.detail.TitleSide
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import java.io.File
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** an album track the theme song can be picked from */
data class ReTrack(val id: String, val title: String, val artist: String = "", val seconds: Int? = null, val thumb: String? = null)

internal enum class ReTool(val label: String, val hint: String? = null) {
    STYLES("Styles"),
    ARTWORK("Artwork", "Drag and pinch the artwork"),
    TITLE("Title", "Drag the title anywhere, pinch to size it"),
    COLOURS("Colours"),
    FONTS("Fonts"),
    EFFECTS("Effects"),
    PAGE("Page"),
    DRAW("Draw", "Draw on the artwork"),
    STICKERS("Stickers", "Drag, pinch and turn a sticker"),
    SOUND("Sound"),
}

private enum class ReSheet { MANAGE_FONTS, THEME_SONG, FIND_LOGO, FIND_ART, SONG_LOOP, FIND_OFFICIAL, TRIM, FRAME, FIND_CUTIN, COLOUR }

/** a colour of the page you can pick yourself */
private enum class ReRole(val label: String, val hint: String, val get: (AlbumLook) -> Int?, val set: AlbumLook.(Int?) -> AlbumLook) {
    TITLE("Title", "The title and the songs' names", { it.primary }, { copy(primary = it) }),
    TITLE2("Title 2", "The title fades into this one", { it.titleColor2 }, {
        // a second title colour only shows on a fading title
        copy(titleColor2 = it, titleFill = if (it != null && titleFill == TitleFill.PLAIN) TitleFill.GRADIENT else titleFill)
    }),
    TEXT("Text", "The artist, the tags and the small text", { it.secondary }, { copy(secondary = it) }),
    BUTTONS("Buttons", "Play, and the light behind the songs", { it.tertiary }, { copy(tertiary = it) }),
    LYRICS("Lyrics", "The lyrics of its songs, in the player", { it.lyrics }, { copy(lyrics = it) }),
    PAGE("Page", "What the artwork melts into", { it.background }, { copy(background = it) }),
    PAGE2("Page end", "The page fades into this one further down", { it.background2 }, { copy(background2 = it) }),
}

/** one of the artwork's dials */
private enum class ReDial(
    val label: String,
    @param:DrawableRes val icon: Int,
    val range: ClosedFloatingPointRange<Float>,
    val usual: Float,
    val get: (AlbumLook) -> Float,
    val set: AlbumLook.(Float) -> AlbumLook,
) {
    LIGHT("Light", R.drawable.re_light, -1f..1f, 0f, { it.light }, { copy(light = it) }),
    CONTRAST("Contrast", R.drawable.contrast, -1f..1f, 0f, { it.contrast }, { copy(contrast = it) }),
    COLOUR("Colour", R.drawable.glass_drop, -1f..1f, 0f, { it.saturation }, { copy(saturation = it) }),
    WARMTH("Warmth", R.drawable.re_warm, -1f..1f, 0f, { it.warmth }, { copy(warmth = it) }),
    BLUR("Blur", R.drawable.gradient, 0f..1f, 0f, { it.blur }, { copy(blur = it) }),
    CORNERS("Corners", R.drawable.re_corners, 0f..1f, 0f, { it.vignette }, { copy(vignette = it) }),
    GRAIN("Grain", R.drawable.re_dust, 0f..1f, 0f, { it.grain }, { copy(grain = it) }),
    MELT("Melt", R.drawable.re_melt, 0f..1f, 0.5f, { it.blend }, { copy(blend = it) }),
}

// lets a list of buttons skip some with null and still hold thin lines
private sealed interface Slot
private class Some(val item: ReItem) : Slot
private data object Line : Slot

/** the colour the full picker is open for */
private class ColourPick(val title: String, val hint: String, val get: (AlbumLook) -> Int?, val set: AlbumLook.(Int?) -> AlbumLook)

/** something the editor has to ask before it goes on */
private sealed interface ReAsk {
    data object StyleName : ReAsk
    data object Words : ReAsk
    data class Change(val id: String) : ReAsk
    data class DeleteStyle(val style: ReSavedStyle) : ReAsk
    data object Leave : ReAsk
}

private const val MostStickers = 24

/** the full-screen editor over [album]'s page; [ambient] is the light its page has without a look */
@Composable
internal fun ReEditor(album: ReAlbum, ambient: AlbumAmbient?, onPages: (() -> Unit)? = null, onDismiss: () -> Unit) {
    // back belongs to the page inside, so it can close its menu or ask before throwing changes away
    val back = remember { mutableStateOf<() -> Unit>(onDismiss) }
    Dialog(
        onDismissRequest = { back.value() },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false, dismissOnClickOutside = false),
    ) { ReEditorPage(album, ambient, back, onPages = onPages, onDismiss = onDismiss) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ReEditorPage(album: ReAlbum, usual: AlbumAmbient?, back: MutableState<() -> Unit>, startLook: AlbumLook? = null, startTool: ReTool = ReTool.STYLES, startPath: List<String> = emptyList(), onPages: (() -> Unit)? = null, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptics = LocalMochyHaptics.current
    // a page that doesn't know its own light gets the cover's, the same one it'll wear with a look
    val found by produceState(usual ?: album.cover?.let { AlbumAmbientLight.cached(it) }, album.cover) {
        if (value == null) value = album.cover?.let { AlbumAmbientLight.extract(context, it) }
    }
    val ambient = usual ?: found
    val noun = album.kind.label.lowercase()
    val looks by AlbumLooks.all.collectAsState()
    val saved = looks[album.id] ?: AlbumLook()
    var draft by remember { mutableStateOf(startLook ?: saved) }
    // files copied in while editing; whatever isn't kept by Done is deleted again
    val fresh = remember { mutableStateListOf<String>() }
    var tool by remember { mutableStateOf(startTool) }
    // what's opened inside the tab: a button's choices or its slider
    var path by remember { mutableStateOf(startPath) }
    val fonts by ReFonts.all.collectAsState()
    var sticker by remember { mutableStateOf(startLook?.stickers?.lastOrNull()?.id) }
    var sheet by remember { mutableStateOf<ReSheet?>(null) }
    var picking by remember { mutableStateOf<ColourPick?>(null) }
    var ask by remember { mutableStateOf<ReAsk?>(null) }
    var menu by remember { mutableStateOf(false) }
    var comparing by remember { mutableStateOf(false) }
    var touching by remember { mutableStateOf(false) }
    var touched by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf<String?>(null) }
    // drawing: the brush, and the line under the finger until it lifts
    var brush by remember { mutableStateOf(ReBrush.PEN) }
    var penColor by remember { mutableStateOf<Int?>(null) }
    var penSize by remember { mutableStateOf(6f) }
    var rubber by remember { mutableStateOf(false) }
    // with nothing left to rub off, the pen is back in hand
    LaunchedEffect(draft.drawing.isEmpty()) { if (draft.drawing.isEmpty()) rubber = false }
    val inkLine = remember { mutableStateOf<ReStroke?>(null) }
    // the pictures found for the makeover, kept so a second tap is quick, and what the finder opens on
    var foundArt by remember { mutableStateOf<List<ReFound>?>(null) }
    var makeovers by remember { mutableStateOf(0) }
    var findKind by remember { mutableStateOf(ReArtKind.PICTURE) }
    var snapping by remember { mutableStateOf(false) }
    val camera = androidx.compose.ui.graphics.rememberGraphicsLayer()
    val mine by ReMyStyles.all.collectAsState()
    LaunchedEffect(Unit) {
        ReFonts.load(context)
        ReMyStyles.load(context)
    }

    // ---- undo and redo: a change that sits still for a moment becomes one step, so a drag is one step, not fifty
    val past = remember { mutableStateListOf<AlbumLook>() }
    val ahead = remember { mutableStateListOf<AlbumLook>() }
    var settled by remember { mutableStateOf(draft) }
    fun settle() {
        if (draft == settled) return
        past += settled
        if (past.size > 60) past.removeAt(0)
        ahead.clear()
        settled = draft
    }
    LaunchedEffect(Unit) {
        snapshotFlow { draft }.collectLatest {
            delay(350)
            settle()
        }
    }
    /** a tap is a step of its own, even right after another one */
    fun apply(edit: AlbumLook.() -> AlbumLook) {
        settle()
        draft = draft.edit()
        settle()
    }
    fun live(edit: AlbumLook.() -> AlbumLook) {
        draft = draft.edit()
    }
    fun undo() {
        settle()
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

    // ---- leaving
    fun dropFresh(keep: AlbumLook?) {
        val kept = keep?.files.orEmpty()
        fresh.filter { it !in kept }.forEach { File(it).delete() }
        fresh.clear()
    }
    fun leave() {
        dropFresh(null)
        onDismiss()
    }
    fun done() {
        val final = draft.takeIf { it != AlbumLook() }
        dropFresh(final)
        // replace lets go of the old look's files that the new one no longer uses
        AlbumLooks.replace(context, album.id, final)
        RePages.keep(context, album.id, final?.let { RePageInfo(album.title, album.artist.takeIf { a -> album.kind != RePageKind.ARTIST && a.isNotBlank() }.orEmpty(), album.cover, album.kind, album.route, System.currentTimeMillis()) })
        haptics.play(HapticCue.CONFIRM)
        onDismiss()
    }

    // ---- the cover's colours, the styles made from them, and a small cover for the cards
    val artPicture = draft.artFile?.takeIf { draft.artKind == MediaKind.IMAGE }
    val coverBitmap by produceState<Bitmap?>(null, album.cover) { value = loadPicture(context, album.cover, 512) }
    val artBitmap by produceState<Bitmap?>(null, artPicture) { value = loadPicture(context, artPicture, 512) }
    val palette by produceState(emptyList<Int>(), coverBitmap, artBitmap) {
        val from = artBitmap ?: coverBitmap ?: return@produceState
        value = withContext(Dispatchers.Default) { runCatching { RePalette.colors(from) }.getOrDefault(emptyList()) }
    }
    val made = remember(palette) { stylesFrom(palette) }
    val thumb = remember(album.cover) { ImageRequest.Builder(context).data(album.cover).size(260, 260).build() }
    // a picture of your own brings its own light, like on the page
    val artAmbient by produceState<AlbumAmbient?>(null, artPicture) { value = artPicture?.let { AlbumAmbientLight.extract(context, "file://$it") } }
    val light = artAmbient?.takeIf { artPicture != null } ?: ambient
    val pageColor = draft.background?.let { Color(it) } ?: light?.page ?: Color(0xFF1C1C1C)

    // ---- stickers
    val chosen = draft.stickers.firstOrNull { it.id == sticker }
    fun stick(new: ReSticker) {
        if (draft.stickers.size >= MostStickers) {
            TopToaster.show("A page can hold $MostStickers stickers", iconRes = R.drawable.re_sticker)
            return
        }
        apply { copy(stickers = stickers + new) }
        sticker = new.id
        haptics.play(HapticCue.CONFIRM)
    }
    fun AlbumLook.changed(id: String, change: ReSticker.() -> ReSticker) = copy(stickers = stickers.map { if (it.id == id) it.change() else it })
    fun answered(kind: ReAsk, text: String) {
        val words = text.trim().take(80)
        when (kind) {
            ReAsk.StyleName -> {
                ReMyStyles.save(context, draft, words)
                TopToaster.show("Style saved, it's under Styles on every page", iconRes = R.drawable.check)
            }
            ReAsk.Words -> if (words.isNotEmpty()) stick(
                ReSticker(kind = StickerKind.WORDS, value = words, color = draft.primary ?: -1, font = draft.font.takeIf { draft.mode == TitleMode.FONT }),
            )
            is ReAsk.Change -> if (words.isNotEmpty()) apply { changed(kind.id) { copy(value = words) } }
            else -> Unit
        }
    }
    fun work(words: String, job: suspend () -> Unit) {
        if (busy != null) return
        busy = words
        scope.launch {
            try { job() } finally { busy = null }
        }
    }
    suspend fun stickPicture(path: String?, cut: Boolean, look: StickerCut) {
        val kept = if (cut && path != null) AlbumLooks.cutOut(context, album.id, path).also { File(path).delete() } else path
        if (kept == null) {
            TopToaster.show(if (cut) "Couldn't cut that one out. It works best on a plain background" else "That picture didn't load", iconRes = R.drawable.image)
            return
        }
        fresh += kept
        stick(ReSticker(kind = StickerKind.PICTURE, value = kept, cut = look))
    }

    // ---- picking a file from the phone
    var pickingFor by remember { mutableStateOf<String?>(null) }
    val mediaPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        val target = pickingFor
        pickingFor = null
        if (uri == null || target == null) return@rememberLauncherForActivityResult
        work("Copying…") {
            if (target == "sticker" || target == "cut") {
                stickPicture(AlbumLooks.keepPicture(context, album.id, uri), cut = target == "cut", look = if (target == "cut") StickerCut.FREE else StickerCut.PRINT)
                return@work
            }
            val kind = AlbumLooks.kindOf(context, uri)
            val path = AlbumLooks.keepMedia(context, album.id, uri, kind)
            if (path == null) {
                TopToaster.show("Couldn't use that file (videos up to 60 MB)", iconRes = R.drawable.image)
                return@work
            }
            fresh += path
            apply {
                if (target == "art") copy(artFile = path, artKind = kind, artLoop = null, artLoopSong = null, artZoom = 1f, artX = 0f, artY = 0f)
                else copy(mode = TitleMode.IMAGE, imageFile = path, logoKind = kind, logoClipStart = 0L, logoClipEnd = 0L)
            }
        }
    }
    fun pick(target: String) {
        pickingFor = target
        val what = if (target == "art" || target == "logo") ActivityResultContracts.PickVisualMedia.ImageAndVideo else ActivityResultContracts.PickVisualMedia.ImageOnly
        mediaPicker.launch(PickVisualMediaRequest(what))
    }
    val fontPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val name = ReFonts.add(context, uri)
            TopToaster.show(if (name != null) "Added $name" else "That file isn't a font this phone can read", iconRes = R.drawable.check)
        }
    }
    fun addFont() {
        if (ReFonts.supported) fontPicker.launch(arrayOf("font/ttf", "font/otf", "application/x-font-ttf", "application/x-font-otf", "application/octet-stream", "font/*"))
        else TopToaster.show("Your own fonts need Android 8 or newer", iconRes = R.drawable.close)
    }

    // ---- looks that travel
    fun copyCode() {
        val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
        clip.setPrimaryClip(ClipData.newPlainText("Re:Play look", "Paste this look into the ReEditor in Re:Play: ${ReCode.text(draft)}"))
        haptics.play(HapticCue.CONFIRM)
        TopToaster.show("Code copied. Send it to a friend, colours and fonts go along but no pictures", iconRes = R.drawable.send_chat)
    }
    fun pasteCode() {
        val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        val text = clip?.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString().orEmpty()
        val found = ReCode.look(text)
        if (found == null) {
            haptics.play(HapticCue.REJECT)
            TopToaster.show("No look on the clipboard. Copy your friend's whole message first", iconRes = R.drawable.content_copy)
            return
        }
        apply { dressedIn(found) }
        haptics.play(HapticCue.CONFIRM)
    }

    // ---- the album's and the artist's own pictures
    /** puts something that was found on the page; false when it didn't load */
    suspend fun wear(f: ReFound, quiet: Boolean = false): Boolean {
        if (f.kind == ReArtKind.MOVING) {
            val edit: AlbumLook.() -> AlbumLook = { copy(artFile = null, artLoop = f.url, artLoopSong = null, artZoom = 1f, artX = 0f, artY = 0f, artFill = true) }
            if (quiet) live(edit) else apply(edit)
            return true
        }
        val path = loadFull(context, f.url)?.let { AlbumLooks.saveBitmap(context, album.id, it) } ?: return false
        fresh += path
        val edit: AlbumLook.() -> AlbumLook = {
            if (f.kind == ReArtKind.LOGO) copy(mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.IMAGE, logoBlend = LogoBlend.NONE, logoShape = 0f, logoClipStart = 0L, logoClipEnd = 0L)
            else copy(artFile = path, artKind = MediaKind.IMAGE, artLoop = null, artLoopSong = null, artZoom = 1f, artX = 0f, artY = 0f, artFill = true)
        }
        if (quiet) live(edit) else apply(edit)
        return true
    }
    /** the whole page done in one tap: its own logo and best picture, and a style in their colours. every tap is another one */
    fun makeover() = work("Making it look good…") {
        // an album keeps its cover and its name, so there's nothing to look for
        val all = foundArt ?: if (album.kind == RePageKind.ALBUM) emptyList() else quickArt(context, album).also { if (it.isNotEmpty()) foundArt = it }
        settle()
        val turn = makeovers++
        // an artist's name is drawn already; an album's own title stays its title
        if (album.kind == RePageKind.ARTIST && draft.imageFile == null) all.firstOrNull { it.kind == ReArtKind.LOGO }?.let { wear(it, quiet = true) }
        // the picture changes with every tap: the page's own one, then the others that were found
        val pictures = all.filter { it.kind == ReArtKind.PICTURE && it.url != all.firstOrNull { f -> f.kind == ReArtKind.PICTURE }?.url }
        val moving = all.firstOrNull { it.kind == ReArtKind.MOVING && it.url != album.motion }
        val own = draft.artFile != null && draft.artFile !in fresh
        if (!own && album.kind != RePageKind.ALBUM) when {
            turn == 0 && album.motion == null && moving != null -> wear(moving, quiet = true)
            turn > 0 && pictures.isNotEmpty() -> wear(pictures[(turn - 1) % pictures.size], quiet = true)
        }
        val from = draft.artFile?.takeIf { draft.artKind == MediaKind.IMAGE }?.let { loadPicture(context, it, 512) }
        val colors = from?.let { b -> withContext(Dispatchers.Default) { runCatching { RePalette.colors(b) }.getOrNull() } } ?: palette
        live { makeoverLook(colors, this, turn) }
        settle()
        haptics.play(HapticCue.CONFIRM)
    }
    fun savePicture() = work("Saving the picture…") {
        snapping = true
        try {
            // a moment for the page to draw itself without its buttons
            delay(700)
            val shot = camera.toImageBitmap()
            when (saveReWallpaper(context, shot, album.title)) {
                true -> TopToaster.show("Saved to your gallery, ready to be a wallpaper", iconRes = R.drawable.check)
                false -> Unit
                null -> TopToaster.show("The picture didn't save", iconRes = R.drawable.image)
            }
        } finally {
            snapping = false
        }
    }

    // ---- drawing
    // white, or black over a light cover, so a line always shows
    val autoInk = remember(palette) {
        val light = palette.map { Color(it).luminance() }.average()
        if (light > 0.55) 0xFF101010.toInt() else -1
    }
    fun inkAt(at: androidx.compose.ui.geometry.Offset, start: Boolean) {
        if (rubber) {
            val hit = nearestLine(draft.drawing, at.x, at.y, androidx.compose.ui.geometry.Size(1f, 1.3f)) ?: return
            haptics.play(HapticCue.TICK)
            live { copy(drawing = drawing.filterIndexed { i, _ -> i != hit }) }
            return
        }
        if (start) {
            if (draft.drawing.size >= MostStrokes) {
                TopToaster.show("That's as much as one page can hold. Rub something out first", iconRes = R.drawable.re_pen)
                return
            }
            inkLine.value = ReStroke(listOf(at.x, at.y), penColor ?: autoInk, penSize, brush)
            return
        }
        val now = inkLine.value ?: return
        val x = now.points[now.points.size - 2]
        val y = now.points.last()
        // points right on top of each other add nothing
        if (abs(at.x - x) + abs(at.y - y) < 0.004f || now.points.size >= MostPoints * 2) return
        inkLine.value = now.copy(points = now.points + at.x + at.y)
    }
    fun inkEnd() {
        val line = inkLine.value
        inkLine.value = null
        if (line != null) apply { copy(drawing = drawing + line) } else settle()
    }

    fun open(next: ReTool) {
        path = emptyList()
        if (tool == next) return
        haptics.play(HapticCue.TICK)
        tool = next
        touched = false
    }

    SideEffect {
        back.value = {
            when {
                menu -> menu = false
                ask != null -> ask = null
                path.isNotEmpty() -> path = path.dropLast(1)
                draft != saved -> ask = ReAsk.Leave
                else -> leave()
            }
        }
    }

    fun cutLogo() {
        val from = draft.imageFile ?: return
        work("Cutting it out…") {
            val cut = AlbumLooks.cutOut(context, album.id, from)
            if (cut == null) {
                TopToaster.show("Couldn't cut that one out. It works best on one flat colour", iconRes = R.drawable.image)
            } else {
                fresh += cut
                apply { copy(imageFile = cut, logoBlend = LogoBlend.NONE) }
                TopToaster.show("Background cut out", iconRes = R.drawable.check)
            }
        }
    }

    // ---- the buttons over the tabs. every one shows what the page wears right now
    fun anyColour(title: String, hint: String, get: (AlbumLook) -> Int?, set: AlbumLook.(Int?) -> AlbumLook) {
        picking = ColourPick(title, hint, get, set)
        sheet = ReSheet.COLOUR
    }
    fun styles(list: List<ReStyle>): List<ReItem?> = list.map { st ->
        ReItem(st.name, ReFace.Page(st.applyTo(AlbumLook()), light?.page ?: Color(0xFF1C1C1C), thumb), on = st.applyTo(draft) == draft) { apply { st.applyTo(this) } }
    }
    fun stickerItems(s: ReSticker): List<ReItem?> = buildList {
        fun set(change: ReSticker.() -> ReSticker) = apply { changed(s.id, change) }
        fun drag(change: ReSticker.() -> ReSticker) = live { changed(s.id, change) }
        add(ReItem("All", ReFace.Glyph(R.drawable.re_sticker)) { sticker = null })
        add(null)
        if (s.kind == StickerKind.WORDS) {
            add(ReItem("Words", ReFace.Glyph(R.drawable.edit)) { ask = ReAsk.Change(s.id) })
            add(ReItem("Font", ReFace.Type(s.font), opens = ReOpen.Choices(reFonts(s.font, true, fonts.map { it.key }) { set { copy(font = it) } })))
        }
        if (s.kind == StickerKind.PICTURE) {
            add(rePick("Edge", StickerCut.entries, s.cut, StickerCut.FREE, {
                ReFace.Glyph(when (it) { StickerCut.FREE -> R.drawable.re_cut; StickerCut.SOFT -> R.drawable.re_card; StickerCut.ROUND -> R.drawable.re_circle; StickerCut.PRINT -> R.drawable.image })
            }, { it.label }) { set { copy(cut = it) } })
        } else {
            add(ReItem("Colour", ReFace.Paint(s.color), opens = ReOpen.Choices(
                reColours(s.color, null, palette, onAny = {
                    anyColour("Sticker", "The colour of this one", { l -> l.stickers.firstOrNull { it.id == s.id }?.color }, { c -> changed(s.id) { copy(color = c ?: -1) } })
                }) { c -> set { copy(color = c ?: -1) } },
            )))
        }
        add(reDial("Size", R.drawable.re_front, s.scale, 0.25f..5f, 1f) { v -> drag { copy(scale = v) } })
        add(reDial("Turn", R.drawable.replay, s.angle, -180f..180f) { v -> drag { copy(angle = v) } })
        add(reDial("Fade", R.drawable.glass_drop, 1f - s.clear, 0f..0.9f) { v -> drag { copy(clear = 1f - v) } })
        add(rePick("Moves", StickerMove.entries, s.move, StickerMove.STILL, {
            ReFace.Glyph(when (it) { StickerMove.STILL -> R.drawable.re_off; StickerMove.FLOAT -> R.drawable.re_bubbles; StickerMove.PULSE -> R.drawable.re_heart; StickerMove.SPIN -> R.drawable.replay; StickerMove.WIGGLE -> R.drawable.re_motion })
        }, { it.label }) { set { copy(move = it) } })
        add(reSwitch("Glow", R.drawable.re_light, s.glow) { set { copy(glow = it) } })
        add(null)
        add(ReItem("Copy", ReFace.Glyph(R.drawable.content_copy)) {
            stick(s.copy(id = UUID.randomUUID().toString(), x = (s.x + 0.08f).coerceAtMost(1f), y = (s.y + 0.06f).coerceAtMost(1f)))
        })
        add(ReItem("To front", ReFace.Glyph(R.drawable.re_front)) { apply { copy(stickers = stickers.filter { it.id != s.id } + s) } })
        add(ReItem("Delete", ReFace.Glyph(R.drawable.delete), danger = true) {
            sticker = null
            apply { copy(stickers = stickers.filter { it.id != s.id }) }
        })
    }
    fun itemsOf(t: ReTool): List<ReItem?> = when (t) {
        ReTool.STYLES -> buildList {
            add(ReItem("Make it", ReFace.Glyph(R.drawable.sparks), onClick = ::makeover))
            add(ReItem("Surprise", ReFace.Glyph(R.drawable.dice)) {
                haptics.play(HapticCue.CONFIRM)
                apply { surpriseLook(palette, this) }
            })
            add(null)
            if (made.isNotEmpty()) {
                addAll(styles(made))
                add(null)
            }
            add(ReItem(
                "Yours", mine.firstOrNull()?.let { ReFace.Page(it.look, light?.page ?: Color(0xFF1C1C1C), thumb) } ?: ReFace.Glyph(R.drawable.add),
                opens = ReOpen.Choices(
                    listOf(ReItem("Save this", ReFace.Glyph(R.drawable.add)) { ask = ReAsk.StyleName }, null) + mine.map { m ->
                        ReItem(m.name, ReFace.Page(m.look, light?.page ?: Color(0xFF1C1C1C), thumb), onLong = { ask = ReAsk.DeleteStyle(m) }) { apply { dressedIn(m.look) } }
                    },
                ),
            ))
            ReStyleShelves.forEach { (name, list) ->
                add(ReItem(name, ReFace.Page(list.first().applyTo(AlbumLook()), light?.page ?: Color(0xFF1C1C1C), thumb), opens = ReOpen.Choices(styles(list))))
            }
        }
        ReTool.ARTWORK -> {
            val own = draft.artFile != null || draft.artLoop != null
            listOfNotNull(
                Some(ReItem(if (album.kind == RePageKind.ARTIST) "Theirs" else "Cover", if (album.drawn != null) ReFace.Glyph(R.drawable.heart) else ReFace.Picture(thumb), on = !own) {
                    apply { copy(artFile = null, artLoop = null, artLoopSong = null) }
                }),
                Some(ReItem("Yours", artPicture?.let { ReFace.Picture(File(it)) } ?: ReFace.Glyph(R.drawable.image), on = draft.artFile != null, dot = draft.artFile != null) { pick("art") }),
                Some(ReItem("Find", ReFace.Glyph(R.drawable.search_outline)) {
                    findKind = ReArtKind.PICTURE
                    sheet = ReSheet.FIND_OFFICIAL
                }),
                Some(ReItem("Song loop", ReFace.Glyph(R.drawable.music_note), on = draft.artLoop != null) { sheet = ReSheet.SONG_LOOP }),
                Some(ReItem("YouTube", ReFace.Glyph(R.drawable.slow_motion_video)) { sheet = ReSheet.FIND_ART }),
                Line,
                Some(rePick(
                    "Shape", ArtShape.entries, draft.artShape, ArtShape.FULL, { ReFace.Glyph(it.icon) }, { it.label },
                    more = if (draft.artShape == ArtShape.FULL) emptyList() else listOf(null, reDial("Size", R.drawable.re_front, draft.artSize, 0.6f..1.35f, 1f) { v -> live { copy(artSize = v) } }),
                ) { apply { copy(artShape = it) } }),
                Some(reDial("Zoom", R.drawable.search_outline, draft.artZoom, 1f..4f, 1f) { v -> live { copy(artZoom = v) } }),
                Some(ReItem("Centre", ReFace.Glyph(R.drawable.undo)) { apply { copy(artZoom = 1f, artX = 0f, artY = 0f) } }).takeIf { draft.artZoom != 1f || draft.artX != 0f || draft.artY != 0f },
                Some(ReDial.MELT.item(draft, ::live)),
                Line,
                Some(reSwitch("Full page", R.drawable.fullscreen, draft.fullPage) { apply { copy(fullPage = it) } }),
                Some(if (own) reSwitch("Fill", R.drawable.crop, draft.artFill) { apply { copy(artFill = it) } }
                else reSwitch("Moving", R.drawable.re_motion, draft.motion && album.motion != null, enabled = album.motion != null) { apply { copy(motion = it) } }),
                Some(reSwitch("Mirror", R.drawable.re_flip, draft.artFlip) { apply { copy(artFlip = it) } }),
                Some(reSwitch("Drift", R.drawable.replay, draft.drift) { apply { copy(drift = it) } }),
            ).map { (it as? Some)?.item }
        }
        ReTool.TITLE -> {
            val logo = draft.mode == TitleMode.IMAGE && draft.imageFile != null
            buildList {
                add(ReItem("Text", ReFace.Type(null), on = draft.mode == TitleMode.DEFAULT) { apply { copy(mode = TitleMode.DEFAULT) } })
                add(ReItem("Font", ReFace.Type(draft.font), on = draft.mode == TitleMode.FONT, opens = ReOpen.Choices(
                    reFonts(draft.font.takeIf { draft.mode == TitleMode.FONT }, false, fonts.map { it.key }) { apply { copy(mode = TitleMode.FONT, font = it ?: TitleFont.DISPLAY.name) } },
                )))
                val file = draft.imageFile
                add(ReItem("Logo", if (file != null && draft.logoKind != MediaKind.VIDEO) ReFace.Picture(File(file), whole = true) else ReFace.Glyph(R.drawable.re_burst), on = logo, dot = logo) {
                    if (file == null) {
                        findKind = ReArtKind.LOGO
                        sheet = ReSheet.FIND_OFFICIAL
                    } else apply { copy(mode = TitleMode.IMAGE) }
                })
                add(ReItem("New logo", ReFace.Glyph(R.drawable.add), opens = ReOpen.Choices(listOf(
                    ReItem("Find", ReFace.Glyph(R.drawable.search_outline)) {
                        findKind = ReArtKind.LOGO
                        sheet = ReSheet.FIND_OFFICIAL
                    },
                    ReItem("Photos", ReFace.Glyph(R.drawable.image)) { pick("logo") },
                    ReItem("Moving", ReFace.Glyph(R.drawable.slow_motion_video)) { sheet = ReSheet.FIND_LOGO },
                    ReItem("Cut-in", ReFace.Glyph(R.drawable.crop)) { sheet = ReSheet.FIND_CUTIN },
                ))))
                add(null)
                if (logo) {
                    // the green screen cut-out needs android 13, so older phones skip it
                    add(rePick("Blend", LogoBlend.entries.filter { it != LogoBlend.KEY_GREEN || greenKeyWorks }, draft.logoBlend, LogoBlend.NONE, {
                        when (it) {
                            LogoBlend.NONE -> ReFace.Glyph(R.drawable.glass_drop)
                            LogoBlend.DROP_BLACK -> ReFace.Paint(0xFF000000.toInt())
                            LogoBlend.DROP_WHITE -> ReFace.Paint(-1)
                            LogoBlend.KEY_GREEN -> ReFace.Paint(0xFF00C853.toInt())
                        }
                    }, { it.label }) { apply { copy(logoBlend = it) } })
                    if (draft.logoKind == MediaKind.IMAGE) add(ReItem("Cut out", ReFace.Glyph(R.drawable.re_cut), onClick = ::cutLogo))
                    add(ReItem("Frame", ReFace.Glyph(R.drawable.crop), dot = draft.logoShape > 0f) { sheet = ReSheet.FRAME })
                    if (draft.logoKind == MediaKind.VIDEO) add(ReItem("Trim", ReFace.Glyph(R.drawable.timer), dot = draft.logoClipEnd > 0L) { sheet = ReSheet.TRIM })
                    add(null)
                }
                add(reDial("Size", R.drawable.re_front, draft.size, 0.5f..2.4f, 1f) { v -> live { copy(size = v) } })
                add(rePick("Side", TitleSide.entries, draft.titleSide, TitleSide.LEFT, {
                    ReFace.Glyph(when (it) { TitleSide.LEFT -> R.drawable.re_left; TitleSide.MIDDLE -> R.drawable.re_middle; TitleSide.RIGHT -> R.drawable.re_right })
                }, { it.label }) { apply { copy(titleSide = it) } })
                add(reDial("Tilt", R.drawable.replay, draft.titleTilt, -15f..15f) { v -> live { copy(titleTilt = v) } })
                add(rePick("Moves", TitleMove.entries, draft.titleMove, TitleMove.OFF, {
                    ReFace.Glyph(when (it) {
                        TitleMove.OFF -> R.drawable.re_off
                        TitleMove.RISE -> R.drawable.re_front
                        TitleMove.ZOOM -> R.drawable.fullscreen
                        TitleMove.REVEAL -> R.drawable.gradient
                        TitleMove.FOCUS -> R.drawable.re_eye
                        TitleMove.FLOAT -> R.drawable.re_bubbles
                        TitleMove.BREATHE -> R.drawable.re_heart
                    })
                }, { it.label }) { apply { copy(titleMove = it) } })
                if (draft.titleX != 0f || draft.titleY != 0f) add(ReItem("Put back", ReFace.Glyph(R.drawable.undo)) { apply { copy(titleX = 0f, titleY = 0f) } })
                if (!logo) {
                    add(null)
                    add(rePick("Letters", TitleFill.entries, draft.titleFill, TitleFill.PLAIN, {
                        ReFace.Glyph(when (it) {
                            TitleFill.PLAIN -> R.drawable.re_title
                            TitleFill.GRADIENT -> R.drawable.gradient
                            TitleFill.OUTLINE -> R.drawable.re_circle
                            TitleFill.SHINE -> R.drawable.re_twinkle
                        })
                    }, { it.label }) { apply { copy(titleFill = it) } })
                    add(reSwitch("Capitals", R.drawable.re_font, draft.titleCaps) { apply { copy(titleCaps = it) } })
                    add(reDial("Glow", R.drawable.re_light, draft.titleGlow, 0f..1f) { v -> live { copy(titleGlow = v) } })
                    add(reDial("Shadow", R.drawable.contrast, draft.titleShadow, 0f..1f) { v -> live { copy(titleShadow = v) } })
                    add(reDial("Spacing", R.drawable.more_horiz, draft.titleSpacing, -0.5f..1f) { v -> live { copy(titleSpacing = v) } })
                    add(reDial("Stretch", R.drawable.re_wide, draft.titleWide, 0.6f..1.6f, 1f) { v -> live { copy(titleWide = v) } })
                    add(reDial("Lines", R.drawable.re_middle, draft.titleLine, 0.7f..1.5f, 1f) { v -> live { copy(titleLine = v) } })
                }
            }
        }
        ReTool.COLOURS -> buildList {
            ReRole.entries.filter { it != ReRole.LYRICS || album.kind != RePageKind.PLAYLIST }.forEach { role ->
                val now = role.get(draft)
                add(ReItem(role.label, ReFace.Paint(now), opens = ReOpen.Choices(
                    reColours(now, "Auto", palette, onAny = { anyColour(role.label, role.hint, role.get, role.set) }) { c -> apply { role.set(this, c) } },
                )))
            }
            add(null)
            add(ReItem("Match", ReFace.Glyph(R.drawable.sparks)) { apply { magicColors(this, palette.map { Color(it) }, light) } })
            add(reSwitch("Slow light", R.drawable.re_dust, draft.aura) { apply { copy(aura = it) } })
            add(ReItem("Reset", ReFace.Glyph(R.drawable.undo), enabled = draft.aura || ReRole.entries.any { it.get(draft) != null }) {
                apply { ReRole.entries.fold(this) { l, role -> role.set(l, null) }.copy(aura = false) }
            })
        }
        ReTool.FONTS -> listOfNotNull(
            Some(ReItem("Title", ReFace.Type(draft.font.takeIf { draft.mode == TitleMode.FONT }), dot = draft.mode == TitleMode.FONT, opens = ReOpen.Choices(
                listOf(ReItem("App", ReFace.Type(null), on = draft.mode == TitleMode.DEFAULT) { apply { copy(mode = TitleMode.DEFAULT) } }) +
                    reFonts(draft.font.takeIf { draft.mode == TitleMode.FONT }, false, fonts.map { it.key }) { apply { copy(mode = TitleMode.FONT, font = it ?: TitleFont.DISPLAY.name) } },
            ))),
            Some(ReItem("Text", ReFace.Type(draft.bodyFont), dot = draft.bodyFont != null, opens = ReOpen.Choices(
                reFonts(draft.bodyFont, true, fonts.map { it.key }) { apply { copy(bodyFont = it) } },
            ))),
            Some(ReItem("Lyrics", ReFace.Type(draft.lyricsFont), dot = draft.lyricsFont != null, opens = ReOpen.Choices(
                reFonts(draft.lyricsFont, true, fonts.map { it.key }) { apply { copy(lyricsFont = it) } },
            ))).takeIf { album.kind != RePageKind.PLAYLIST },
            Line,
            Some(reDial("Text size", R.drawable.re_font, draft.textSize, 0.8f..1.35f, 1f) { v -> live { copy(textSize = v) } }),
            Line,
            Some(ReItem("Add font", ReFace.Glyph(R.drawable.add), onClick = ::addFont)),
            Some(ReItem("Your fonts", ReFace.Glyph(R.drawable.folder)) { sheet = ReSheet.MANAGE_FONTS }),
        ).map { (it as? Some)?.item }
        ReTool.EFFECTS -> buildList {
            add(ReItem(
                "Filters", ReFace.Filter(ReFilters.firstOrNull { it.applyTo(draft) == draft } ?: ReFilters.first(), artPicture?.let { File(it) } ?: thumb),
                opens = ReOpen.Choices(ReFilters.map { f -> ReItem(f.name, ReFace.Filter(f, artPicture?.let { File(it) } ?: thumb), on = f.applyTo(draft) == draft) { apply { f.applyTo(this) } } }),
            ))
            add(null)
            ReDial.entries.filter { it != ReDial.MELT }.forEach { add(it.item(draft, ::live)) }
            add(null)
            add(ReItem("Tint", draft.tint?.let { ReFace.Paint(it) } ?: ReFace.Glyph(R.drawable.palette), dot = draft.tint != null, opens = ReOpen.Choices(
                listOf(ReItem("Off", ReFace.Glyph(R.drawable.re_off), on = draft.tint == null) { apply { copy(tint = null) } }) +
                    (if (draft.tint == null) emptyList() else listOf(reDial("Strength", R.drawable.tune, draft.tintAmount, 0f..1f, 0.5f) { v -> live { copy(tintAmount = v) } })) +
                    reColours(draft.tint, null, palette, onAny = { anyColour("Tint", "One colour laid over the artwork. Grey turns it black and white", { it.tint }, { copy(tint = it) }) }) { c -> apply { copy(tint = c) } },
            )))
            add(rePick(
                "Air", CoverAir.entries, draft.air, CoverAir.NONE, { ReFace.Glyph(it.icon) }, { it.label },
                more = if (draft.air == CoverAir.NONE) emptyList() else listOf(null, reDial("How much", R.drawable.tune, draft.airAmount, 0f..1f, 0.5f) { v -> live { copy(airAmount = v) } }),
            ) { apply { copy(air = it) } })
        }
        ReTool.PAGE -> buildList {
            val artist = album.kind == RePageKind.ARTIST
            add(reSwitch("Big play", R.drawable.play, draft.bigPlay) { apply { copy(bigPlay = it) } })
            add(rePick("Buttons", ButtonShape.entries, draft.buttonShape, ButtonShape.PILL, {
                ReFace.Glyph(when (it) { ButtonShape.PILL -> R.drawable.re_circle; ButtonShape.SOFT -> R.drawable.re_card; ButtonShape.SQUARE -> R.drawable.re_square })
            }, { it.label }, more = listOf(null) + ButtonFill.entries.map { f ->
                ReItem(f.label, ReFace.Glyph(when (f) { ButtonFill.SOLID -> R.drawable.re_button; ButtonFill.GLASS -> R.drawable.glass_drop; ButtonFill.LINE -> R.drawable.re_off }), on = draft.buttonFill == f) { apply { copy(buttonFill = f) } }
            } + listOf(null, reDial("Size", R.drawable.re_front, draft.buttonSize, 0.8f..1.25f, 1f) { v -> live { copy(buttonSize = v) } })) { apply { copy(buttonShape = it) } })
            add(null)
            add(rePick("Songs", RowStyle.entries, draft.rowStyle, RowStyle.COVERS, {
                ReFace.Glyph(when (it) { RowStyle.COVERS -> R.drawable.album; RowStyle.NUMBERS -> R.drawable.queue_music; RowStyle.WORDS -> R.drawable.re_title; RowStyle.CARDS -> R.drawable.re_card })
            }, { it.label }) { apply { copy(rowStyle = it) } })
            if (draft.rowStyle == RowStyle.COVERS || draft.rowStyle == RowStyle.CARDS) add(rePick("Covers", ThumbShape.entries, draft.thumbShape, ThumbShape.SOFT, {
                ReFace.Glyph(when (it) { ThumbShape.SOFT -> R.drawable.re_card; ThumbShape.SQUARE -> R.drawable.re_square; ThumbShape.ROUND -> R.drawable.re_circle })
            }, { it.label }, more = listOf(null, reDial("Size", R.drawable.re_front, draft.thumbSize, 0.7f..1.6f, 1f) { v -> live { copy(thumbSize = v) } })) { apply { copy(thumbShape = it) } })
            add(reDial("Room", R.drawable.re_middle, draft.rowSpace, 0f..1f) { v -> live { copy(rowSpace = v) } })
            add(reSwitch("Lines", R.drawable.more_horiz, draft.rowLines) { apply { copy(rowLines = it) } })
            add(null)
            // these are on while they show
            if (!artist && !draft.hideChips) add(rePick("Tag look", ChipStyle.entries, draft.chipStyle, ChipStyle.GLASS, {
                ReFace.Glyph(when (it) { ChipStyle.GLASS -> R.drawable.glass_drop; ChipStyle.SOLID -> R.drawable.re_button; ChipStyle.LINE -> R.drawable.re_wide; ChipStyle.PLAIN -> R.drawable.re_title })
            }, { it.label }) { apply { copy(chipStyle = it) } })
            add(reSwitch(if (artist) "Numbers" else "Tags", R.drawable.timer, !draft.hideChips) { apply { copy(hideChips = !it) } })
            if (artist) add(reSwitch("Photo", R.drawable.person, !draft.hideAvatar) { apply { copy(hideAvatar = !it) } })
            else add(reSwitch("Artist", R.drawable.person, !draft.hideArtist) { apply { copy(hideArtist = !it) } })
            if (album.kind == RePageKind.ALBUM) add(reSwitch("Stars", R.drawable.star, !draft.hideStars) { apply { copy(hideStars = !it) } })
            add(reSwitch("Hearts", R.drawable.heart, !draft.hideHearts) { apply { copy(hideHearts = !it) } })
            add(reSwitch("Small text", R.drawable.re_font, !draft.hideRowArtist) { apply { copy(hideRowArtist = !it) } })
        }
        ReTool.DRAW -> buildList {
            ReBrush.entries.forEach { b ->
                add(ReItem(b.label, ReFace.Glyph(b.icon), on = !rubber && brush == b) {
                    rubber = false
                    brush = b
                })
            }
            add(ReItem("Rubber", ReFace.Glyph(R.drawable.re_rubber), on = rubber, enabled = draft.drawing.isNotEmpty()) { rubber = true })
            add(null)
            add(ReItem("Colour", ReFace.Paint(penColor), opens = ReOpen.Choices(
                reColours(penColor, "Auto", palette, onAny = {
                    anyColour("Pen", "What you draw with", { penColor }, { c ->
                        penColor = c
                        this
                    })
                }) { penColor = it },
            )))
            add(reDial("Thickness", R.drawable.re_dust, penSize, 2f..26f, 6f) { penSize = it })
            add(null)
            add(ReItem("Clear", ReFace.Glyph(R.drawable.delete), danger = true, enabled = draft.drawing.isNotEmpty()) {
                rubber = false
                apply { copy(drawing = emptyList()) }
            })
        }
        ReTool.STICKERS -> chosen?.let { stickerItems(it) } ?: buildList {
            add(ReItem("Words", ReFace.Glyph(R.drawable.re_font)) { ask = ReAsk.Words })
            add(ReItem("Photo", ReFace.Glyph(R.drawable.image)) { pick("sticker") })
            add(ReItem("Cut-out", ReFace.Glyph(R.drawable.re_cut)) { pick("cut") })
            add(ReItem("Cover", ReFace.Picture(thumb), enabled = coverBitmap != null) {
                val b = coverBitmap
                if (b != null) work("Sticking it on…") { stickPicture(AlbumLooks.saveBitmap(context, album.id, b), cut = false, look = StickerCut.PRINT) }
            })
            add(null)
            ReSymbols.forEach { (name, icon) ->
                add(ReItem(name, ReFace.Glyph(icon), quiet = true) { stick(ReSticker(kind = StickerKind.SYMBOL, value = name, color = RePalette.strongest(palette) ?: -1)) })
            }
        }
        ReTool.SOUND -> listOf(
            ReItem(draft.themeSongTitle ?: "Song", ReFace.Glyph(R.drawable.music_note), on = draft.themeSongId != null) { sheet = ReSheet.THEME_SONG },
            reSwitch("Over music", R.drawable.playlist_play, draft.themeOverMusic, enabled = draft.themeSongId != null) { apply { copy(themeOverMusic = it) } },
            null,
            reSwitch("Clip sound", R.drawable.volume_up, draft.clipSound, enabled = draft.artKind == MediaKind.VIDEO && draft.artFile != null || draft.clipSound) { apply { copy(clipSound = it) } },
        )
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
            Box(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 12.dp)) {
                RePill("Cancel", Modifier.align(Alignment.CenterStart)) { if (draft != saved) ask = ReAsk.Leave else leave() }
                // undo and redo are only there once there's something to go back to
                val steps = busy == null && (past.isNotEmpty() || ahead.isNotEmpty() || draft != settled)
                androidx.compose.animation.AnimatedVisibility(steps, enter = fadeIn() + scaleIn(initialScale = 0.85f), exit = fadeOut() + scaleOut(targetScale = 0.85f), modifier = Modifier.align(Alignment.Center)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ReSmall(R.drawable.undo, "Undo", enabled = past.isNotEmpty() || draft != settled, size = 38.dp) { undo() }
                        Box(Modifier.graphicsLayer { scaleX = -1f }) {
                            ReSmall(R.drawable.undo, "Redo", enabled = ahead.isNotEmpty(), size = 38.dp) { redo() }
                        }
                    }
                }
                busy?.let { ReText(it, 14, Modifier.align(Alignment.Center), color = EditorMuted) }
                RePill("Done", Modifier.align(Alignment.CenterEnd), enabled = busy == null && draft != saved, filled = true) { done() }
            }

            // the page as it'll look
            Box(Modifier.weight(1f).fillMaxWidth()) {
                ReStage(
                    look = if (comparing) AlbumLook() else if (snapping) draft.copy(fullPage = draft.fullPage || draft.artShape == ArtShape.FULL) else draft,
                    album = album,
                    ambient = if (comparing) ambient else light,
                    selected = sticker.takeIf { !comparing && tool == ReTool.STICKERS },
                    modifier = Modifier.fillMaxSize(),
                    onTap = { spot ->
                        when {
                            tool == ReTool.STICKERS && sticker != null -> {
                                path = emptyList()
                                sticker = null
                            }
                            spot == ReSpot.TITLE -> open(ReTool.TITLE)
                            spot == ReSpot.SONGS -> open(ReTool.PAGE)
                            else -> open(ReTool.ARTWORK)
                        }
                    },
                    onTouch = { id ->
                        if (tool == ReTool.STICKERS && id != null && id != sticker) {
                            path = emptyList()
                            sticker = id
                        }
                    },
                    onTapSticker = { id ->
                        sticker = id
                        open(ReTool.STICKERS)
                    },
                    grab = grab@{ from, pan, zoom, turn ->
                        val stuck = if (tool == ReTool.STICKERS) from.stickers.firstOrNull { it.id == sticker } else null
                        when {
                            stuck != null -> {
                                var x = (stuck.x + pan.x).coerceIn(0f, 1f)
                                val middle = abs(x - 0.5f) < 0.018f
                                if (middle) x = 0.5f
                                // catches on upright and sideways, so straight is easy to find again
                                var angle = (stuck.angle + turn) % 360f
                                val straight = (angle / 90f).roundToInt() * 90f
                                if (abs(angle - straight) < 4f) angle = straight
                                from.changed(stuck.id) {
                                    copy(x = x, y = (stuck.y + pan.y).coerceIn(0f, 1f), scale = (stuck.scale * zoom).coerceIn(0.25f, 5f), angle = angle)
                                } to middle
                            }
                            tool == ReTool.ARTWORK -> from.copy(
                                artX = (from.artX + pan.x).coerceIn(-0.5f, 0.5f),
                                // a full page's artwork is the whole screen tall, not just the band
                                artY = (from.artY + pan.y * if (from.fullPage) 0.6f else 1f).coerceIn(-0.5f, 0.5f),
                                artZoom = (from.artZoom * zoom).coerceIn(1f, 4f),
                            ) to false
                            tool == ReTool.TITLE -> {
                                var x = (from.titleX + pan.x).coerceIn(-0.6f, 0.6f)
                                var y = (from.titleY + pan.y).coerceIn(-0.75f, 0.15f)
                                // catches on its usual line both ways, so it's easy to put back by hand
                                if (abs(x) < 0.018f) x = 0f
                                if (abs(y) < 0.014f) y = 0f
                                from.copy(size = (from.size * zoom).coerceIn(0.5f, 2.4f), titleX = x, titleY = y) to (x == 0f && from.titleSide == TitleSide.MIDDLE)
                            }
                            else -> null
                        }
                    },
                    onMoved = { next ->
                        touched = true
                        draft = next
                    },
                    onHands = {
                        touching = it
                        if (it) touched = true
                    },
                    drawing = tool == ReTool.DRAW && !comparing && !snapping,
                    ink = { inkLine.value },
                    onInk = ::inkAt,
                    onInkEnd = ::inkEnd,
                    clean = snapping,
                    camera = camera,
                )
                val hint = tool.hint?.takeIf { !touching && !touched && !comparing && (tool != ReTool.STICKERS || draft.stickers.isNotEmpty()) }
                androidx.compose.animation.AnimatedVisibility(hint != null, enter = fadeIn(), exit = fadeOut(), modifier = Modifier.align(Alignment.TopCenter).padding(top = 10.dp)) {
                    val words = remember { hint.orEmpty() }
                    Box(Modifier.clip(CircleShape).background(Color(0xCC101012)).border(1.dp, Color.White.copy(alpha = 0.14f), CircleShape).padding(horizontal = 13.dp, vertical = 7.dp)) {
                        ReText(hint ?: words, 12, weight = FontWeight.Bold)
                    }
                }
                // hold it to see the page without your changes
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 6.dp, bottom = 4.dp)
                        .size(36.dp)
                        .clip(CircleShape)
                        .background(if (comparing) Color.White else Color(0xCC1A1A1D))
                        .border(1.dp, Color.White.copy(alpha = 0.16f), CircleShape)
                        .semantics { contentDescription = "Hold to see the page without your changes" }
                        .pointerInput(Unit) {
                            awaitEachGesture {
                                awaitFirstDown()
                                comparing = true
                                haptics.play(HapticCue.TICK)
                                waitForUpOrCancellation()
                                comparing = false
                            }
                        },
                ) { Icon(painterResource(R.drawable.re_eye), contentDescription = null, tint = if (comparing) Color.Black else Color.White, modifier = Modifier.size(18.dp)) }
            }

            Spacer(Modifier.height(10.dp))
            ReStrip(tool, path, ::itemsOf) { path = it }
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 14.dp, end = 14.dp, bottom = 10.dp)) {
                ReTabs(ReTool.entries, tool, { it.label }, { changed(it, draft) }, Modifier.weight(1f)) { open(it) }
                Spacer(Modifier.width(10.dp))
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.reTap(scale = 0.9f) { menu = true }.size(52.dp).clip(CircleShape).background(Color(0xFF1C1C1E)).border(1.dp, Color.White.copy(alpha = 0.1f), CircleShape),
                ) { Icon(painterResource(R.drawable.more_horiz), contentDescription = "More", tint = Color.White, modifier = Modifier.size(22.dp)) }
            }
        }

        ReMenu(
            open = menu,
            onClose = { menu = false },
            items = listOfNotNull(
                ReMenuItem(R.drawable.image, "Save as a wallpaper") { savePicture() },
                onPages?.let { open -> ReMenuItem(R.drawable.re_pages, "My pages") {
                    // changes are kept first, they'd be gone otherwise
                    if (draft != saved) done() else leave()
                    open()
                } },
                ReMenuItem(R.drawable.add, "Save as my style") { ask = ReAsk.StyleName },
                ReMenuItem(R.drawable.send_chat, "Copy a code for a friend") { copyCode() },
                ReMenuItem(R.drawable.star, "Paste a friend's look") { pasteCode() },
                ReMenuItem(R.drawable.content_copy, "Copy look for another page") {
                    ReClipboard.copy(draft)
                    TopToaster.show("Look copied. Open any album, artist or playlist and paste it there", iconRes = R.drawable.content_copy)
                },
                ReMenuItem(R.drawable.add, "Paste look", enabled = ReClipboard.look != null) { apply { ReClipboard.pasteOnto(this) ?: this } },
                ReMenuItem(R.drawable.undo, "Undo everything from now", enabled = draft != saved) { apply { saved } },
                ReMenuItem(R.drawable.delete, "Reset the page", danger = true, enabled = draft != AlbumLook()) {
                    sticker = null
                    apply { AlbumLook() }
                    TopToaster.show("Back to the $noun's own look. Undo brings yours back", iconRes = R.drawable.undo)
                },
            ),
        )

        ask?.let { question ->
            ReQuestion(
                question = question,
                start = (question as? ReAsk.Change)?.let { q -> draft.stickers.firstOrNull { it.id == q.id }?.value }.orEmpty(),
                onClose = { ask = null },
                onAnswer = { answered(question, it) },
                onDelete = { (question as? ReAsk.DeleteStyle)?.let { ReMyStyles.remove(context, it.style) } },
                onLeave = ::leave,
                onKeep = ::done,
            )
        }
        // the app's own toasts are under this window
        TopToastHost()
    }

    // the bigger tools open in a sheet over the editor
    sheet?.let { open ->
        ModalBottomSheet(
            onDismissRequest = { sheet = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = Color(0xFF161618),
            contentColor = Color.White,
        ) {
            Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
                when (open) {
                    ReSheet.COLOUR -> picking?.let { p ->
                        ColorSheet(p.title, p.hint, p.get(draft), palette.map { Color(it) }) { c -> live { p.set(this, c) } }
                    }
                    ReSheet.MANAGE_FONTS -> ManageFonts(context, onAdd = { addFont() }) { gone ->
                        live {
                            copy(
                                font = if (font == gone) TitleFont.DISPLAY.name else font,
                                bodyFont = bodyFont.takeIf { it != gone },
                                lyricsFont = lyricsFont.takeIf { it != gone },
                                stickers = stickers.map { if (it.font == gone) it.copy(font = null) else it },
                            )
                        }
                    }
                    ReSheet.THEME_SONG -> ThemeSongSheet(album.tracks, draft.themeSongId) { t ->
                        apply { copy(themeSongId = t?.id, themeSongTitle = t?.title) }
                        sheet = null
                    }
                    ReSheet.FIND_OFFICIAL -> ArtFinderSheet(album, findKind) { f ->
                        sheet = null
                        work("Getting it…") { if (!wear(f)) TopToaster.show("That one didn't load. Try another", iconRes = R.drawable.image) }
                    }
                    ReSheet.FIND_LOGO -> ClipFinder(album.id, ClipUse.LOGO, "${album.title} logo animation") { path ->
                        fresh += path
                        apply {
                            copy(
                                mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.VIDEO,
                                logoBlend = LogoBlend.DROP_BLACK, logoClipStart = 0L, logoClipEnd = 0L,
                            )
                        }
                        sheet = null
                        TopToaster.show("Logo added. Trim cuts it, Blend changes how it melts in", iconRes = R.drawable.check)
                    }
                    ReSheet.FIND_ART -> ClipFinder(album.id, ClipUse.ARTWORK, if (album.kind == RePageKind.ARTIST) "${album.title} visualizer" else "${album.artist.substringBefore(",").trim()} ${album.title} visualizer".trim()) { path ->
                        fresh += path
                        apply { copy(artFile = path, artKind = MediaKind.VIDEO, artLoop = null, artLoopSong = null, artZoom = 1f, artX = 0f, artY = 0f) }
                        sheet = null
                        TopToaster.show("Moving artwork added", iconRes = R.drawable.check)
                    }
                    ReSheet.SONG_LOOP -> SongLoopSheet(album.tracks, draft.artLoopSong, album.title, album.artist) { url, song ->
                        apply { copy(artFile = null, artLoop = url, artLoopSong = song) }
                        sheet = null
                    }
                    ReSheet.FIND_CUTIN -> ClipFinder(album.id, ClipUse.LOGO, "${album.title} cut-in animation") { path ->
                        fresh += path
                        // a cut-in: a thin moving strip, zoomed a little so the black bars round most clips fall away
                        apply {
                            copy(
                                mode = TitleMode.IMAGE, imageFile = path, logoKind = MediaKind.VIDEO,
                                logoBlend = LogoBlend.NONE, logoClipStart = 0L, logoClipEnd = 0L,
                                logoShape = 3.2f, logoWidth = 0.8f, logoZoom = 1.15f, logoFocusX = 0.5f, logoFocusY = 0.5f,
                            )
                        }
                        sheet = ReSheet.FRAME
                        TopToaster.show("Cut-in added. Drag it to pick the part that shows", iconRes = R.drawable.check)
                    }
                    ReSheet.FRAME -> draft.imageFile?.let { path -> FrameSheet(path, draft) { next -> live { next } } }
                    ReSheet.TRIM -> draft.imageFile?.let { path ->
                        TrimSheet(path, draft.logoClipStart, draft.logoClipEnd) { a, b -> live { copy(logoClipStart = a, logoClipEnd = b) } }
                    }
                }
            }
        }
    }
}

private suspend fun loadPicture(context: Context, source: String?, size: Int): Bitmap? {
    if (source == null) return null
    return withContext(Dispatchers.IO) {
        runCatching {
            val request = ImageRequest.Builder(context)
                .data(if (source.startsWith("/")) File(source) else source)
                .size(size, size)
                .allowHardware(false)
                .build()
            context.imageLoader.execute(request).image?.toBitmap()
        }.getOrNull()
    }
}

/** colours picked for you from the artwork: its strongest colour as the page, readable inks over it, a bright accent */
private fun magicColors(look: AlbumLook, swatches: List<Color>, ambient: AlbumAmbient?): AlbumLook {
    fun apart(a: Color, b: Color): Float {
        val dr = a.red - b.red
        val dg = a.green - b.green
        val db = a.blue - b.blue
        return kotlin.math.sqrt(dr * dr + dg * dg + db * db)
    }
    val page = swatches.firstOrNull() ?: ambient?.page ?: Color(0xFF202020)
    val ink = if (page.luminance() > 0.45f) Color(0xFF101010) else Color.White
    val accent = swatches.drop(1).maxByOrNull { apart(it, page) } ?: ambient?.accent ?: ink
    return look.copy(
        background = page.toArgb(),
        primary = ink.toArgb(),
        secondary = ink.copy(alpha = 0.7f).toArgb(),
        tertiary = accent.toArgb(),
        lyrics = (if (apart(accent, page) > 0.35f) accent else ink).toArgb(),
    )
}

// ---- the dock ----------------------------------------------------------------------------------------------------

private fun changed(tool: ReTool, l: AlbumLook): Boolean = when (tool) {
    ReTool.STYLES -> false
    ReTool.ARTWORK -> l.artFile != null || l.artLoop != null || l.fullPage || l.drift || !l.motion || l.artShape != ArtShape.FULL || l.artFlip ||
        l.artZoom != 1f || l.artX != 0f || l.artY != 0f || l.blend != ReDial.MELT.usual
    ReTool.TITLE -> l.mode != TitleMode.DEFAULT || l.lettered || l.titleSide != TitleSide.LEFT
    ReTool.COLOURS -> l.aura || ReRole.entries.any { it.get(l) != null }
    ReTool.FONTS -> l.mode == TitleMode.FONT || l.bodyFont != null || l.lyricsFont != null || l.textSize != 1f
    ReTool.EFFECTS -> l.tint != null || l.duoDark != null || l.air != CoverAir.NONE || ReDial.entries.any { it != ReDial.MELT && it.get(l) != it.usual }
    ReTool.PAGE -> l.detail != AlbumLook(titleSide = l.titleSide, titleX = l.titleX, titleY = l.titleY, textSize = l.textSize, tertiary = l.tertiary).detail || l.hideAvatar
    ReTool.DRAW -> l.drawing.isNotEmpty()
    ReTool.STICKERS -> l.stickers.isNotEmpty()
    ReTool.SOUND -> l.themeSongId != null || l.clipSound
}

/** a dial as a button in the row */
private fun ReDial.item(look: AlbumLook, live: (AlbumLook.() -> AlbumLook) -> Unit): ReItem = reDial(
    label, icon, get(look), range, usual,
    note = if (this == ReDial.BLUR && android.os.Build.VERSION.SDK_INT < 31) "Blur needs Android 12 or newer, so it won't show on this phone" else null,
) { v -> live { set(this, v) } }

/** Cancel and Done */
@Composable
private fun RePill(text: String, modifier: Modifier, enabled: Boolean = true, filled: Boolean = false, onClick: () -> Unit) {
    val fill by animateColorAsState(if (filled && enabled) Color.White else Color(0xFF1C1C1E), tween(220), label = "rePill")
    val ink by animateColorAsState(if (!enabled) Color.White.copy(alpha = 0.35f) else if (filled) Color.Black else Color.White, tween(220), label = "rePillInk")
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .reTap(enabled, cue = if (filled) null else HapticCue.TAP, onClick = onClick)
            .height(38.dp)
            .clip(CircleShape)
            .background(fill)
            .border(1.dp, Color.White.copy(alpha = 0.1f), CircleShape)
            .padding(horizontal = 17.dp),
    ) { ReText(text, 15, weight = FontWeight.Bold, color = ink) }
}

// ---- the menu and the questions -----------------------------------------------------------------------------------

private class ReMenuItem(@param:DrawableRes val icon: Int, val text: String, val danger: Boolean = false, val enabled: Boolean = true, val onClick: () -> Unit)

@Composable
private fun ReMenu(open: Boolean, onClose: () -> Unit, items: List<ReMenuItem>) {
    if (open) Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClick = onClose))
    Box(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().padding(top = 16.dp, bottom = 72.dp, end = 14.dp), contentAlignment = Alignment.BottomEnd) {
        val corner = androidx.compose.ui.graphics.TransformOrigin(0.9f, 1f)
        AnimatedVisibility(
            open,
            enter = fadeIn(tween(140)) + scaleIn(spring(0.78f, 520f), 0.82f, corner),
            exit = fadeOut(tween(110)) + scaleOut(tween(110), 0.92f, corner),
        ) {
            Column(
                Modifier
                    .width(272.dp)
                    .clip(RoundedCornerShape(26.dp))
                    .background(Color(0xFF1C1C1F))
                    .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(26.dp))
                    .verticalScroll(rememberScrollState())
                    .padding(8.dp),
            ) {
                items.forEach { item ->
                    val ink = (if (item.danger) Color(0xFFFF6B6B) else Color.White).copy(alpha = if (item.enabled) 1f else 0.3f)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier
                            .fillMaxWidth()
                            .reTap(item.enabled, scale = 0.98f) {
                                onClose()
                                item.onClick()
                            }
                            .clip(RoundedCornerShape(18.dp))
                            .padding(horizontal = 12.dp, vertical = 12.dp),
                    ) {
                        Icon(painterResource(item.icon), contentDescription = null, tint = ink, modifier = Modifier.size(19.dp))
                        ReText(item.text, 14, Modifier.padding(start = 12.dp), color = ink)
                    }
                }
            }
        }
    }
}

@Composable
private fun ReQuestion(question: ReAsk, start: String, onClose: () -> Unit, onAnswer: (String) -> Unit, onDelete: () -> Unit, onLeave: () -> Unit, onKeep: () -> Unit) {
    var text by remember(question) { mutableStateOf(androidx.compose.ui.text.input.TextFieldValue(start, androidx.compose.ui.text.TextRange(start.length))) }
    val typing = question is ReAsk.StyleName || question is ReAsk.Words || question is ReAsk.Change
    val focus = remember { FocusRequester() }
    LaunchedEffect(question) { if (typing) runCatching { focus.requestFocus() } }
    fun ok() {
        onClose()
        onAnswer(text.text)
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.6f))
            .clickable(remember { MutableInteractionSource() }, null, onClick = onClose)
            .imePadding()
            .padding(24.dp),
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(30.dp))
                .background(Color(0xFF1C1C1F))
                .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(30.dp))
                .clickable(remember { MutableInteractionSource() }, null) {}
                .padding(20.dp),
        ) {
            ReText(
                when (question) {
                    ReAsk.StyleName -> "Name your style"
                    ReAsk.Words -> "What should it say?"
                    is ReAsk.Change -> "Change the words"
                    is ReAsk.DeleteStyle -> "Delete ${question.style.name}?"
                    ReAsk.Leave -> "Keep your changes?"
                },
                19, weight = FontWeight.Black, maxLines = 2, spacing = (-0.02).em,
            )
            if (typing) {
                BasicTextField(
                    value = text,
                    onValueChange = { if (it.text.length <= 80) text = it },
                    textStyle = TextStyle(color = Color.White, fontSize = 17.sp, fontFamily = InterFontFamily, fontWeight = FontWeight.SemiBold),
                    cursorBrush = SolidColor(Color.White),
                    singleLine = question is ReAsk.StyleName,
                    maxLines = 4,
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.Sentences,
                        imeAction = if (question is ReAsk.StyleName) ImeAction.Done else ImeAction.Default,
                    ),
                    keyboardActions = KeyboardActions(onDone = { ok() }),
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).clip(RoundedCornerShape(18.dp)).background(EditorChip).padding(horizontal = 16.dp, vertical = 14.dp),
                    decorationBox = { field ->
                        Box {
                            if (text.text.isEmpty()) ReText(if (question is ReAsk.StyleName) "My style" else "Your words", 17, color = EditorMuted)
                            field()
                        }
                    },
                )
            } else {
                ReText(
                    if (question is ReAsk.Leave) "They aren't saved on the page yet" else "Pages already wearing it stay as they are",
                    13, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                when (question) {
                    ReAsk.Leave -> {
                        ReAnswer("Throw away", Modifier.weight(1f), danger = true) { onClose(); onLeave() }
                        ReAnswer("Save", Modifier.weight(1f), filled = true) { onClose(); onKeep() }
                    }
                    is ReAsk.DeleteStyle -> {
                        ReAnswer("Keep it", Modifier.weight(1f), onClick = onClose)
                        ReAnswer("Delete", Modifier.weight(1f), danger = true) { onDelete(); onClose() }
                    }
                    else -> {
                        ReAnswer("Cancel", Modifier.weight(1f), onClick = onClose)
                        ReAnswer("OK", Modifier.weight(1f), filled = true) { ok() }
                    }
                }
            }
        }
    }
}

@Composable
private fun ReAnswer(text: String, modifier: Modifier, filled: Boolean = false, danger: Boolean = false, onClick: () -> Unit) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier.reTap(scale = 0.96f, onClick = onClick).height(48.dp).clip(CircleShape).background(if (filled) Color.White else Color.White.copy(alpha = 0.1f)),
    ) { ReText(text, 15, weight = FontWeight.Bold, color = if (filled) Color.Black else if (danger) Color(0xFFFF6B6B) else Color.White) }
}
