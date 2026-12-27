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
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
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
import com.mochyy.mochymusic.ui.component.detail.CreatorUi
import com.mochyy.mochymusic.ui.component.detail.HeaderChip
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

internal enum class ReTool(val label: String, @param:DrawableRes val icon: Int, val hint: String? = null) {
    STYLES("Styles", R.drawable.sparks),
    ARTWORK("Artwork", R.drawable.image, "Drag and pinch the artwork"),
    ADJUST("Adjust", R.drawable.tune),
    TITLE("Title", R.drawable.re_title, "Drag the title anywhere, pinch to size it"),
    DRAW("Draw", R.drawable.re_pen, "Draw on the artwork"),
    STICKERS("Stickers", R.drawable.re_sticker, "Drag, pinch and turn a sticker"),
    COLOURS("Colours", R.drawable.palette),
    AIR("Air", R.drawable.re_snow),
    SONGS("Songs", R.drawable.queue_music),
    DETAILS("Details", R.drawable.re_button),
    FONTS("Fonts", R.drawable.re_font),
    SOUND("Sound", R.drawable.volume_up),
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
internal fun ReEditorPage(album: ReAlbum, usual: AlbumAmbient?, back: MutableState<() -> Unit>, startLook: AlbumLook? = null, startTool: ReTool? = ReTool.STYLES, onPages: (() -> Unit)? = null, onDismiss: () -> Unit) {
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
    var dial by remember { mutableStateOf(ReDial.LIGHT) }
    var role by remember { mutableStateOf(ReRole.TITLE) }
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
    fun openWords(kind: ReAsk) {
        ask = kind
    }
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
        if (tool == next) return
        haptics.play(HapticCue.TICK)
        tool = next
    }

    SideEffect {
        back.value = {
            when {
                menu -> menu = false
                ask != null -> ask = null
                draft != saved -> ask = ReAsk.Leave
                else -> leave()
            }
        }
    }

    val shownPage by animateColorAsState(pageColor, tween(400), label = "rePage")
    Box(Modifier.fillMaxSize().background(Color.Black).background(editorBackdrop(shownPage))) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
            // undo, redo, the name, more, done
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 10.dp)) {
                ReSmall(R.drawable.undo, "Undo", enabled = past.isNotEmpty() || draft != settled, size = 40.dp) { undo() }
                Spacer(Modifier.width(8.dp))
                Box(Modifier.graphicsLayer { scaleX = -1f }) {
                    ReSmall(R.drawable.undo, "Redo", enabled = ahead.isNotEmpty(), size = 40.dp) { redo() }
                }
                Column(Modifier.weight(1f).padding(horizontal = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    ReText("ReEditor", 16, weight = FontWeight.Black, spacing = (-0.03).em)
                    ReText(busy ?: album.title, 11, weight = FontWeight.Medium, color = if (busy != null) EditorLit else EditorMuted)
                }
                ReSmall(R.drawable.more_horiz, "More", size = 40.dp) { menu = true }
                Spacer(Modifier.width(8.dp))
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier.reTap(enabled = busy == null, cue = null, scale = 0.9f) { done() }.size(40.dp).clip(CircleShape).background(Color.White),
                ) { Icon(painterResource(R.drawable.check), contentDescription = "Done", tint = Color.Black, modifier = Modifier.size(22.dp)) }
            }

            // the page as it'll look
            Box(Modifier.weight(1f).fillMaxWidth()) {
                ReStage(
                    look = if (comparing) AlbumLook() else if (snapping) draft.copy(fullPage = draft.fullPage || draft.artShape == ArtShape.FULL) else draft,
                    album = album,
                    ambient = if (comparing) ambient else light,
                    selected = sticker.takeIf { !comparing && tool == ReTool.STICKERS },
                    roomy = tool == null,
                    modifier = Modifier.fillMaxSize(),
                    onTap = { spot ->
                        when {
                            tool == ReTool.STICKERS && sticker != null -> sticker = null
                            spot == ReSpot.TITLE -> open(ReTool.TITLE)
                            spot == ReSpot.SONGS -> open(ReTool.SONGS)
                            else -> open(ReTool.ARTWORK)
                        }
                    },
                    onTouch = { id -> if (tool == ReTool.STICKERS && id != null) sticker = id },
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
                val hint = tool?.hint?.takeIf { !touching && !touched && !comparing && (tool != ReTool.STICKERS || draft.stickers.isNotEmpty()) }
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
                        .padding(end = 14.dp, bottom = 8.dp)
                        .size(44.dp)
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
                ) { Icon(painterResource(R.drawable.re_eye), contentDescription = null, tint = if (comparing) Color.Black else Color.White, modifier = Modifier.size(20.dp)) }
            }

            // the open tool
            val panelHeight = minOf(LocalConfiguration.current.screenHeightDp * 0.37f, 330f).dp
            AnimatedContent(
                targetState = tool,
                transitionSpec = {
                    (fadeIn(tween(200, 60)) togetherWith fadeOut(tween(110))) using SizeTransform(clip = false) { _, _ -> spring(0.86f, 420f) }
                },
                label = "rePanel",
            ) { t ->
                if (t == null) {
                    Spacer(Modifier.fillMaxWidth())
                    return@AnimatedContent
                }
                Column(
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier
                        .padding(start = 10.dp, end = 10.dp, top = 10.dp)
                        .fillMaxWidth()
                        .height(panelHeight)
                        .clip(RoundedCornerShape(32.dp))
                        .background(Color(0xEB141416))
                        .border(1.dp, Color.White.copy(alpha = 0.1f), RoundedCornerShape(32.dp))
                        .verticalScroll(rememberScrollState())
                        .padding(PanelPad),
                ) {
                    when (t) {
                        ReTool.STYLES -> StylesPanel(
                            draft, made, mine, thumb, light?.page ?: Color(0xFF1C1C1C),
                            onMake = ::makeover,
                            onSurprise = {
                                haptics.play(HapticCue.CONFIRM)
                                apply { surpriseLook(palette, this) }
                            },
                            onStyle = { apply { it.applyTo(this) } },
                            onMine = { apply { dressedIn(it.look) } },
                            onSave = { ask = ReAsk.StyleName },
                            onDelete = { ask = ReAsk.DeleteStyle(it) },
                        )
                        ReTool.ARTWORK -> ArtworkPanel(draft, album.motion != null, ::apply, ::live, onPick = { pick("art") }, onYouTube = { sheet = ReSheet.FIND_ART }, onLoop = { sheet = ReSheet.SONG_LOOP }, onOfficial = {
                            findKind = ReArtKind.PICTURE
                            sheet = ReSheet.FIND_OFFICIAL
                        }, kind = album.kind)
                        ReTool.ADJUST -> {
                            ReScroller {
                                ReFilters.forEach { f ->
                                    ReFilterCard(f, artPicture?.let { File(it) } ?: thumb, on = remember(f, draft) { f.applyTo(draft) == draft }) { apply { f.applyTo(this) } }
                                }
                            }
                            ReScroller(gap = 4.dp) {
                                ReDial.entries.forEach { d -> ReDialFace(d.icon, d.label, d.get(draft) - d.usual, (d.range.start - d.usual)..(d.range.endInclusive - d.usual), d == dial) { dial = d } }
                            }
                            androidx.compose.runtime.key(dial) {
                                ReSlider(dial.label, dial.get(draft), dial.range, dial.usual) { v -> live { dial.set(this, v) } }
                            }
                            if (dial == ReDial.BLUR && android.os.Build.VERSION.SDK_INT < 31) {
                                ReText("Blur needs Android 12 or newer, so it won't show on this phone", 12, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2)
                            }
                            ReGroup("Tint", "One colour laid over the artwork. Grey turns it black and white") {
                                ReColors(draft.tint, "Off", palette, onAny = {
                                    picking = ColourPick("Tint", "One colour laid over the artwork", { it.tint }, { copy(tint = it) })
                                    sheet = ReSheet.COLOUR
                                }) { c -> apply { copy(tint = c) } }
                                if (draft.tint != null) ReSlider("Strength", draft.tintAmount, 0f..1f, 0.5f) { v -> live { copy(tintAmount = v) } }
                            }
                        }
                        ReTool.TITLE -> TitlePanel(
                            draft, ::apply, ::live,
                            onPick = { pick("logo") },
                            onArtistLogo = {
                                findKind = ReArtKind.LOGO
                                sheet = ReSheet.FIND_OFFICIAL
                            },
                            onFind = { sheet = ReSheet.FIND_LOGO },
                            onCutIn = { sheet = ReSheet.FIND_CUTIN },
                            onFrame = { sheet = ReSheet.FRAME },
                            onTrim = { sheet = ReSheet.TRIM },
                            onCutOut = {
                                val from = draft.imageFile
                                if (from != null) work("Cutting it out…") {
                                    val path = AlbumLooks.cutOut(context, album.id, from)
                                    if (path == null) {
                                        TopToaster.show("Couldn't cut that one out", iconRes = R.drawable.image)
                                    } else {
                                        fresh += path
                                        apply { copy(imageFile = path, logoBlend = LogoBlend.NONE) }
                                        TopToaster.show("Background cut out", iconRes = R.drawable.check)
                                    }
                                }
                            },
                        )
                        ReTool.DRAW -> {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                ReBrush.entries.forEach { b ->
                                    ReBig(b.icon, b.label, !rubber && brush == b, Modifier.weight(1f)) {
                                        rubber = false
                                        brush = b
                                    }
                                }
                                ReBig(R.drawable.re_rubber, "Rubber", rubber, Modifier.weight(1f), enabled = draft.drawing.isNotEmpty()) { rubber = true }
                            }
                            if (rubber) {
                                ReText("Rub over a line to take it off", 13, weight = FontWeight.Medium, color = EditorMuted)
                            } else {
                                ReColors(penColor, "Auto", palette, onAny = {
                                    picking = ColourPick("Pen", "What you draw with", { penColor }, { c ->
                                        penColor = c
                                        this
                                    })
                                    sheet = ReSheet.COLOUR
                                }) { penColor = it }
                                ReSlider("Thickness", penSize, 2f..26f, usual = 6f) { penSize = it }
                            }
                            if (draft.drawing.isNotEmpty()) ReRow(R.drawable.delete, "Clear the drawing", danger = true) {
                                rubber = false
                                apply { copy(drawing = emptyList()) }
                            }
                        }
                        ReTool.STICKERS -> {
                            ReScroller {
                                ReBig(R.drawable.re_font, "Words", false) { openWords(ReAsk.Words) }
                                ReBig(R.drawable.image, "Photo", false) { pick("sticker") }
                                ReBig(R.drawable.album, "This cover", false, enabled = coverBitmap != null) {
                                    val b = coverBitmap
                                    if (b != null) work("Sticking it on…") { stickPicture(AlbumLooks.saveBitmap(context, album.id, b), cut = false, look = StickerCut.PRINT) }
                                }
                                ReBig(R.drawable.re_cut, "Cut-out", false) { pick("cut") }
                            }
                            if (chosen != null) {
                                StickerCard(
                                    chosen, palette,
                                    onWords = { openWords(ReAsk.Change(chosen.id)) },
                                    onCopy = {
                                        stick(chosen.copy(id = UUID.randomUUID().toString(), x = (chosen.x + 0.08f).coerceAtMost(1f), y = (chosen.y + 0.06f).coerceAtMost(1f)))
                                    },
                                    onFront = { apply { copy(stickers = stickers.filter { it.id != chosen.id } + chosen) } },
                                    onDelete = {
                                        sticker = null
                                        apply { copy(stickers = stickers.filter { it.id != chosen.id }) }
                                    },
                                    onAnyColour = {
                                        val id = chosen.id
                                        picking = ColourPick("Sticker", "The colour of this one", { l -> l.stickers.firstOrNull { it.id == id }?.color }, { c -> changed(id) { copy(color = c ?: -1) } })
                                        sheet = ReSheet.COLOUR
                                    },
                                    apply = { change -> apply { changed(chosen.id, change) } },
                                    live = { change -> live { changed(chosen.id, change) } },
                                )
                            } else {
                                ReText(
                                    if (draft.stickers.isEmpty()) "Cut-out takes the background off a photo, best on a plain one" else "Tap a sticker on the page to change it",
                                    12, weight = FontWeight.Medium, color = EditorMuted, maxLines = 2,
                                )
                            }
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                ReSymbols.entries.chunked(7).forEach { line ->
                                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        line.forEach { (name, icon) ->
                                            Box(
                                                contentAlignment = Alignment.Center,
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .reTap(cue = null, scale = 0.88f) { stick(ReSticker(kind = StickerKind.SYMBOL, value = name, color = RePalette.strongest(palette) ?: -1)) }
                                                    .height(42.dp)
                                                    .clip(RoundedCornerShape(14.dp))
                                                    .background(Color.White.copy(alpha = 0.07f)),
                                            ) { Icon(painterResource(icon), contentDescription = name, tint = Color.White, modifier = Modifier.size(20.dp)) }
                                        }
                                    }
                                }
                            }
                        }
                        ReTool.COLOURS -> {
                            ReScroller { ReRole.entries.filter { it != ReRole.LYRICS || album.kind != RePageKind.PLAYLIST }.forEach { r -> ReRoleChip(r.label, r.get(draft), r == role) { role = r } } }
                            ReText(role.hint, 13, weight = FontWeight.Medium, color = Color.White.copy(alpha = 0.6f))
                            ReColors(role.get(draft), "Auto", palette, onAny = {
                                val r = role
                                picking = ColourPick(r.label, r.hint, r.get, r.set)
                                sheet = ReSheet.COLOUR
                            }) { c -> apply { role.set(this, c) } }
                            ReRow(R.drawable.sparks, "Match the artwork", "Picks all of them from the picture for you") {
                                apply { magicColors(this, palette.map { Color(it) }, light) }
                            }
                            ReGroup("Living light") {
                                ReToggle(R.drawable.re_dust, "Slow light behind the songs", "In the page's own colours", draft.aura) { apply { copy(aura = it) } }
                            }
                        }
                        ReTool.AIR -> {
                            ReText("In the air", 20, weight = FontWeight.Black, spacing = (-0.03).em)
                            CoverAir.entries.chunked(4).forEach { line ->
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    line.forEach { air -> ReBig(air.icon, air.label, draft.air == air, Modifier.weight(1f)) { apply { copy(air = air) } } }
                                }
                            }
                            if (draft.air != CoverAir.NONE) ReSlider("How much", draft.airAmount, 0f..1f, 0.5f) { v -> live { copy(airAmount = v) } }
                        }
                        ReTool.SONGS -> {
                            ReGroup("The list", "Tap Songs again to close this and see more of it") {
                                ReChoice(RowStyle.entries, draft.rowStyle, { it.label }) { apply { copy(rowStyle = it) } }
                                ReSlider("Room between songs", draft.rowSpace, 0f..1f) { v -> live { copy(rowSpace = v) } }
                                ReToggle(R.drawable.more_horiz, "Lines between songs", on = draft.rowLines) { apply { copy(rowLines = it) } }
                            }
                            if (draft.rowStyle == RowStyle.COVERS || draft.rowStyle == RowStyle.CARDS) ReGroup("Little covers") {
                                ReChoice(ThumbShape.entries, draft.thumbShape, { it.label }) { apply { copy(thumbShape = it) } }
                                ReSlider("Size", draft.thumbSize, 0.7f..1.6f, usual = 1f) { v -> live { copy(thumbSize = v) } }
                            }
                            ReGroup("Hide") {
                                if (album.kind == RePageKind.ALBUM) ReToggle(R.drawable.star, "Stars", on = draft.hideStars) { apply { copy(hideStars = it) } }
                                ReToggle(R.drawable.heart, "Hearts", on = draft.hideHearts) { apply { copy(hideHearts = it) } }
                                ReToggle(R.drawable.person, "The line under a song's name", on = draft.hideRowArtist) { apply { copy(hideRowArtist = it) } }
                            }
                        }
                        ReTool.DETAILS -> {
                            ReGroup("Buttons") {
                                ReChoice(ButtonShape.entries, draft.buttonShape, { it.label }) { apply { copy(buttonShape = it) } }
                                ReChoice(ButtonFill.entries, draft.buttonFill, { it.label }) { apply { copy(buttonFill = it) } }
                                ReSlider("Size", draft.buttonSize, 0.8f..1.25f, usual = 1f) { v -> live { copy(buttonSize = v) } }
                            }
                            if (album.kind == RePageKind.ARTIST) {
                                ReGroup("Hide") {
                                    ReToggle(R.drawable.person, "The round photo", on = draft.hideAvatar) { apply { copy(hideAvatar = it) } }
                                    ReToggle(R.drawable.graphic_eq, "The listener numbers", on = draft.hideChips) { apply { copy(hideChips = it) } }
                                }
                            } else {
                                ReGroup("Tags", "The year, the number of songs and the length") {
                                    ReToggle(R.drawable.timer, "Hide them", on = draft.hideChips) { apply { copy(hideChips = it) } }
                                    if (!draft.hideChips) ReChoice(ChipStyle.entries, draft.chipStyle, { it.label }) { apply { copy(chipStyle = it) } }
                                }
                                ReGroup("Name") {
                                    ReToggle(R.drawable.person, if (album.kind == RePageKind.ALBUM) "Hide the artist" else "Hide who made it", on = draft.hideArtist) { apply { copy(hideArtist = it) } }
                                }
                            }
                        }
                        ReTool.FONTS -> {
                            ReGroup("Text", "Everything on the page but the title") {
                                ReFontChips(draft.bodyFont, allowApp = true) { apply { copy(bodyFont = it) } }
                                ReSlider("Size", draft.textSize, 0.8f..1.35f, usual = 1f) { v -> live { copy(textSize = v) } }
                            }
                            if (album.kind != RePageKind.PLAYLIST) ReGroup("Lyrics", if (album.kind == RePageKind.ARTIST) "This artist's songs sing their lyrics in this font" else "Its songs sing their lyrics in this font") {
                                ReFontChips(draft.lyricsFont, allowApp = true) { apply { copy(lyricsFont = it) } }
                            }
                            ReRow(R.drawable.add, "Add a font from Files", "Any .ttf or .otf, it works on every page") { addFont() }
                            ReRow(R.drawable.folder, "Your fonts") { sheet = ReSheet.MANAGE_FONTS }
                        }
                        ReTool.SOUND -> ReGroup("Theme song", "Starts when you open this page") {
                            ReRow(R.drawable.music_note, "Song", trailing = draft.themeSongTitle ?: "None") { sheet = ReSheet.THEME_SONG }
                            ReToggle(R.drawable.playlist_play, "Over other music", "Starts even while something else plays", draft.themeOverMusic) { apply { copy(themeOverMusic = it) } }
                            ReToggle(R.drawable.volume_up, "The artwork's own sound", "For a video you use as artwork", draft.clipSound) { apply { copy(clipSound = it) } }
                        }
                    }
                }
            }
            ReDock(tool, draft) { t ->
                tool = if (tool == t) null else t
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
                ReMenuItem(R.drawable.close, "Leave without saving") { if (draft != saved) ask = ReAsk.Leave else leave() },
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
                        TopToaster.show("Logo added. Trim cuts it, Blend in changes how it melts in", iconRes = R.drawable.check)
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
    ReTool.FONTS -> l.bodyFont != null || l.lyricsFont != null || l.textSize != 1f
    ReTool.DRAW -> l.drawing.isNotEmpty()
    ReTool.ARTWORK -> l.artShape != ArtShape.FULL || l.artFlip || l.artFile != null || l.artLoop != null || l.fullPage || !l.motion || l.drift || l.artZoom != 1f || l.artX != 0f || l.artY != 0f
    ReTool.ADJUST -> l.tint != null || ReDial.entries.any { it.get(l) != it.usual } || l.duoDark != null
    ReTool.TITLE -> l.mode != TitleMode.DEFAULT || l.lettered || l.titleSide != TitleSide.LEFT
    ReTool.STICKERS -> l.stickers.isNotEmpty()
    ReTool.COLOURS -> l.aura || ReRole.entries.any { it.get(l) != null }
    ReTool.AIR -> l.air != CoverAir.NONE
    ReTool.SONGS -> l.rowStyle != RowStyle.COVERS || l.hideStars || l.hideHearts || l.hideRowArtist || l.rowLines || l.rowSpace != 0f || l.thumbShape != ThumbShape.SOFT || l.thumbSize != 1f
    ReTool.DETAILS -> l.hideChips || l.hideArtist || l.hideAvatar || l.chipStyle != ChipStyle.GLASS || l.buttonShape != ButtonShape.PILL || l.buttonFill != ButtonFill.SOLID || l.buttonSize != 1f
    ReTool.SOUND -> l.themeSongId != null || l.clipSound || l.themeOverMusic
}

@Composable
private fun ReDock(tool: ReTool?, look: AlbumLook, onTool: (ReTool) -> Unit) {
    val scroll = rememberScrollState()
    val at = remember { androidx.compose.runtime.mutableIntStateOf(0) }
    val item = with(androidx.compose.ui.platform.LocalDensity.current) { 66.dp.roundToPx() }
    // brings the open tool to the middle
    LaunchedEffect(tool, scroll.maxValue, at.intValue) {
        if (tool != null && at.intValue > 0) scroll.animateScrollTo((tool.ordinal * item + item / 2 - at.intValue / 2).coerceIn(0, scroll.maxValue))
    }
    Row(
        Modifier
            .fillMaxWidth()
            .onSizeChanged { at.intValue = it.width }
            .horizontalScroll(scroll)
            .padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 6.dp),
    ) {
        ReTool.entries.forEach { t ->
            val on = t == tool
            val fill by animateColorAsState(if (on) Color.White else Color.White.copy(alpha = 0.1f), tween(200), label = "reDock")
            val dot by animateFloatAsState(if (!on && changed(t, look)) 1f else 0f, label = "reDot")
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.reTap(scale = 0.92f) { onTool(t) }.width(66.dp).semantics(mergeDescendants = true) { selected = on },
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Box(Modifier.size(width = 48.dp, height = 34.dp).clip(CircleShape).background(fill), contentAlignment = Alignment.Center) {
                        Icon(painterResource(t.icon), contentDescription = null, tint = if (on) Color.Black else Color.White, modifier = Modifier.size(19.dp))
                    }
                    // this tool changed something
                    Box(Modifier.align(Alignment.TopEnd).size(8.dp).graphicsLayer { alpha = dot; scaleX = dot; scaleY = dot }.clip(CircleShape).background(EditorLit))
                }
                Spacer(Modifier.height(5.dp))
                ReText(t.label, 11, weight = if (on) FontWeight.Bold else FontWeight.SemiBold, color = Color.White.copy(alpha = if (on) 1f else 0.6f))
            }
        }
    }
}

// ---- panels ------------------------------------------------------------------------------------------------------

@Composable
private fun StylesPanel(
    look: AlbumLook,
    made: List<ReStyle>,
    mine: List<ReSavedStyle>,
    cover: Any?,
    page: Color,
    onMake: () -> Unit,
    onSurprise: () -> Unit,
    onStyle: (ReStyle) -> Unit,
    onMine: (ReSavedStyle) -> Unit,
    onSave: () -> Unit,
    onDelete: (ReSavedStyle) -> Unit,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        @Composable
        fun big(icon: Int, text: String, filled: Boolean, modifier: Modifier, onClick: () -> Unit) = Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
            modifier = modifier.reTap(cue = null, scale = 0.95f, onClick = onClick).height(50.dp).clip(CircleShape).background(if (filled) Color.White else EditorChip).padding(horizontal = 14.dp),
        ) {
            val ink = if (filled) Color.Black else Color.White
            Icon(painterResource(icon), contentDescription = null, tint = ink, modifier = Modifier.size(19.dp))
            ReText(text, 15, Modifier.padding(start = 8.dp), weight = FontWeight.Bold, color = ink)
        }
        big(R.drawable.sparks, "Make it for me", true, Modifier.weight(1.35f), onMake)
        big(R.drawable.dice, "Surprise", false, Modifier.weight(1f), onSurprise)
    }
    @Composable
    fun row(name: String, styles: List<ReStyle>) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            ReText(name, 13, weight = FontWeight.Bold, color = Color.White.copy(alpha = 0.6f))
            ReScroller {
                styles.forEach { s ->
                    val shown = remember(s) { s.applyTo(AlbumLook()) }
                    ReStyleCard(s.name, shown, cover, page, on = remember(s, look) { s.applyTo(look) == look }) { onStyle(s) }
                }
            }
        }
    }
    if (made.isNotEmpty()) row("Made from this cover", made)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        ReText(if (mine.isEmpty()) "Yours" else "Yours · hold one to delete it", 13, weight = FontWeight.Bold, color = Color.White.copy(alpha = 0.6f))
        ReScroller {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
                modifier = Modifier.reTap(onClick = onSave).size(width = 94.dp, height = 126.dp).clip(RoundedCornerShape(20.dp)).background(EditorChip),
            ) {
                Icon(painterResource(R.drawable.add), contentDescription = null, tint = Color.White, modifier = Modifier.size(24.dp))
                Spacer(Modifier.height(6.dp))
                ReText("Save this", 12, weight = FontWeight.Bold)
            }
            mine.forEach { s ->
                androidx.compose.runtime.key(s.id) { ReStyleCard(s.name, s.look, cover, page, onLong = { onDelete(s) }) { onMine(s) } }
            }
        }
    }
    ReStyleShelves.forEach { (name, styles) -> row(name, styles) }
}

@Composable
private fun ArtworkPanel(
    look: AlbumLook,
    hasMotion: Boolean,
    apply: (AlbumLook.() -> AlbumLook) -> Unit,
    live: (AlbumLook.() -> AlbumLook) -> Unit,
    onPick: () -> Unit,
    onYouTube: () -> Unit,
    onLoop: () -> Unit,
    onOfficial: () -> Unit,
    kind: RePageKind,
) {
    val own = look.artFile != null || look.artLoop != null
    ReScroller {
        ReBig(if (kind == RePageKind.ARTIST) R.drawable.person else R.drawable.album, if (kind == RePageKind.ARTIST) "Their own" else "Own cover", !own) { apply { copy(artFile = null, artLoop = null, artLoopSong = null) } }
        ReBig(R.drawable.search_outline, "Find some", false, onClick = onOfficial)
        ReBig(R.drawable.image, "Your own", look.artFile != null, onClick = onPick)
        ReBig(R.drawable.slow_motion_video, "YouTube clip", false, onClick = onYouTube)
        ReBig(R.drawable.music_note, "Song loop", look.artLoop != null, onClick = onLoop)
    }
    ReGroup("Shape") {
        ReScroller { ArtShape.entries.forEach { shape -> ReBig(shape.icon, shape.label, look.artShape == shape, Modifier.width(76.dp)) { apply { copy(artShape = shape) } } } }
        if (look.artShape != ArtShape.FULL) ReSlider("Size", look.artSize, 0.6f..1.35f, usual = 1f) { v -> live { copy(artSize = v) } }
    }
    ReGroup("Zoom and place", "Or drag and pinch it right on the page") {
        ReSlider("Zoom", look.artZoom, 1f..4f, usual = 1f) { v -> live { copy(artZoom = v) } }
        if (look.artZoom != 1f || look.artX != 0f || look.artY != 0f) {
            ReRow(R.drawable.undo, "Put it back in the middle") { apply { copy(artZoom = 1f, artX = 0f, artY = 0f) } }
        }
    }
    ReGroup("How it sits") {
        ReToggle(R.drawable.fullscreen, "Full page", "The artwork stays behind the whole page", look.fullPage) { apply { copy(fullPage = it) } }
        if (own) {
            ReToggle(R.drawable.crop, "Fill the space", "Off shows the whole picture, whatever its shape", look.artFill) { apply { copy(artFill = it) } }
        } else {
            ReToggle(R.drawable.slow_motion_video, "Moving cover", if (hasMotion) "This one has it" else "When there is one", look.motion) { apply { copy(motion = it) } }
        }
        ReToggle(R.drawable.re_flip, "Mirror it", on = look.artFlip) { apply { copy(artFlip = it) } }
        ReToggle(R.drawable.replay, "Drift", "A slow zoom and pan", look.drift) { apply { copy(drift = it) } }
    }
}

@Composable
private fun TitlePanel(
    look: AlbumLook,
    apply: (AlbumLook.() -> AlbumLook) -> Unit,
    live: (AlbumLook.() -> AlbumLook) -> Unit,
    onPick: () -> Unit,
    onArtistLogo: () -> Unit,
    onFind: () -> Unit,
    onCutIn: () -> Unit,
    onFrame: () -> Unit,
    onTrim: () -> Unit,
    onCutOut: () -> Unit,
) {
    val logo = look.mode == TitleMode.IMAGE && look.imageFile != null
    ReScroller {
        ReBig(R.drawable.re_title, "Plain", look.mode == TitleMode.DEFAULT) { apply { copy(mode = TitleMode.DEFAULT) } }
        ReBig(R.drawable.re_font, "Font", look.mode == TitleMode.FONT) { apply { copy(mode = TitleMode.FONT) } }
        if (look.imageFile != null) ReBig(R.drawable.re_burst, "Logo", logo) { apply { copy(mode = TitleMode.IMAGE) } }
        ReBig(R.drawable.image, if (look.imageFile == null) "Pick a logo" else "New logo", false, onClick = onPick)
        ReBig(R.drawable.search_outline, "Find a logo", false, onClick = onArtistLogo)
        ReBig(R.drawable.slow_motion_video, "Moving logo", false, onClick = onFind)
        ReBig(R.drawable.crop, "Cut-in", false, onClick = onCutIn)
    }
    if (look.mode == TitleMode.FONT) ReFontChips(look.font, allowApp = false) { apply { copy(font = it ?: TitleFont.DISPLAY.name) } }
    if (!logo) {
        ReGroup("Letters") {
            ReChoice(TitleFill.entries, look.titleFill, { it.label }) { apply { copy(titleFill = it) } }
            ReSlider("Glow", look.titleGlow, 0f..1f) { v -> live { copy(titleGlow = v) } }
            ReSlider("Shadow", look.titleShadow, 0f..1f) { v -> live { copy(titleShadow = v) } }
            ReSlider("Spacing", look.titleSpacing, -0.5f..1f) { v -> live { copy(titleSpacing = v) } }
            ReSlider("Stretch", look.titleWide, 0.6f..1.6f, usual = 1f) { v -> live { copy(titleWide = v) } }
            ReSlider("Line height", look.titleLine, 0.7f..1.5f, usual = 1f) { v -> live { copy(titleLine = v) } }
            ReToggle(R.drawable.re_title, "All capitals", on = look.titleCaps) { apply { copy(titleCaps = it) } }
        }
    }
    ReGroup("How it moves") {
        TitleMove.entries.chunked(4).forEach { line ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                ReChoice(line, look.titleMove, { it.label }) { apply { copy(titleMove = it) } }
            }
        }
    }
    ReGroup("Size and place", "Or drag and pinch it right on the page") {
        if (look.titleX != 0f || look.titleY != 0f) ReRow(R.drawable.undo, "Put it back in its place") { apply { copy(titleX = 0f, titleY = 0f) } }
        ReSlider("Size", look.size, 0.5f..2.4f, usual = 1f) { v -> live { copy(size = v) } }
        ReSlider("Tilt", look.titleTilt, -15f..15f) { v -> live { copy(titleTilt = v) } }
        ReChoice(TitleSide.entries, look.titleSide, { it.label }) { apply { copy(titleSide = it) } }
    }
    if (logo) {
        ReGroup("Blend in", "Make a logo's black, white or green see-through") {
            // the green screen cut-out needs android 13, so older phones skip it
            ReChoice(LogoBlend.entries.filter { it != LogoBlend.KEY_GREEN || greenKeyWorks }, look.logoBlend, { it.label }) { apply { copy(logoBlend = it) } }
            if (look.logoKind == MediaKind.IMAGE) ReRow(R.drawable.re_cut, "Cut out the background", "For a logo on one flat colour", onClick = onCutOut)
        }
        ReRow(R.drawable.crop, "Frame", "Crop it into a thin strip, like a game's cut-in", onClick = onFrame)
        if (look.logoKind == MediaKind.VIDEO) ReRow(R.drawable.timer, "Trim", "Loop just part of the clip", onClick = onTrim)
    }
}

@Composable
private fun StickerCard(
    s: ReSticker,
    palette: List<Int>,
    onWords: () -> Unit,
    onCopy: () -> Unit,
    onFront: () -> Unit,
    onDelete: () -> Unit,
    onAnyColour: () -> Unit,
    apply: (ReSticker.() -> ReSticker) -> Unit,
    live: (ReSticker.() -> ReSticker) -> Unit,
) {
    ReGroup("This sticker") {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (s.kind == StickerKind.WORDS) ReSmall(R.drawable.edit, "Change the words", onClick = onWords)
            ReSmall(R.drawable.content_copy, "Copy it", onClick = onCopy)
            ReSmall(R.drawable.re_front, "Bring it to the front", onClick = onFront)
            ReSmall(R.drawable.re_light, "Glow", on = s.glow) { apply { copy(glow = !glow) } }
            Spacer(Modifier.weight(1f))
            ReSmall(R.drawable.delete, "Delete", danger = true, onClick = onDelete)
        }
        if (s.kind == StickerKind.PICTURE) {
            ReChoice(StickerCut.entries, s.cut, { it.label }) { apply { copy(cut = it) } }
        } else {
            ReColors(s.color, "White", palette, onAny = onAnyColour) { c -> apply { copy(color = c ?: -1) } }
        }
        if (s.kind == StickerKind.WORDS) ReFontChips(s.font, allowApp = true) { apply { copy(font = it) } }
        ReSlider("Size", s.scale, 0.25f..5f, usual = 1f) { v -> live { copy(scale = v) } }
        ReSlider("Turn", s.angle, -180f..180f) { v -> live { copy(angle = v) } }
        ReSlider("See-through", 1f - s.clear, 0f..0.9f) { v -> live { copy(clear = 1f - v) } }
        ReChoice(StickerMove.entries, s.move, { it.label }) { apply { copy(move = it) } }
    }
}

// ---- the menu and the questions -----------------------------------------------------------------------------------

private class ReMenuItem(@param:DrawableRes val icon: Int, val text: String, val danger: Boolean = false, val enabled: Boolean = true, val onClick: () -> Unit)

@Composable
private fun ReMenu(open: Boolean, onClose: () -> Unit, items: List<ReMenuItem>) {
    if (open) Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClick = onClose))
    Box(Modifier.fillMaxSize().statusBarsPadding().padding(top = 54.dp, end = 16.dp), contentAlignment = Alignment.TopEnd) {
        val corner = androidx.compose.ui.graphics.TransformOrigin(0.8f, 0f)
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
