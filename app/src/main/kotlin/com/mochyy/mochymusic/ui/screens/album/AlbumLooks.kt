// AlbumLooks.kt

package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.detail.ButtonFill
import com.mochyy.mochymusic.ui.component.detail.ArtShape
import com.mochyy.mochymusic.ui.component.detail.ButtonShape
import com.mochyy.mochymusic.ui.component.detail.ChipStyle
import com.mochyy.mochymusic.ui.component.detail.ThumbShape
import com.mochyy.mochymusic.ui.component.detail.CoverAir
import com.mochyy.mochymusic.ui.component.detail.DetailDressing
import com.mochyy.mochymusic.ui.component.detail.DetailLook
import com.mochyy.mochymusic.ui.component.detail.RowStyle
import com.mochyy.mochymusic.ui.component.detail.TitleSide
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File

// how someone dressed up an album's page: its title as plain text, in a font of their choosing, or as a picture (a logo).
// kept in a small file of its own beside the app's data, not in the library database, so it never touches the songs

/** how the title is drawn */
@Serializable
enum class TitleMode { DEFAULT, FONT, IMAGE }

/** the lettering a title can be set in */
enum class TitleFont(val label: String) {
    DISPLAY("Display"),
    HEAVY("Heavy"),
    SERIF("Serif"),
    MONO("Mono"),
    SCRIPT("Script"),
    POSTER("Poster"),
    MARKER("Marker"),
    BRUSH("Brush"),
    WEDDING("Fancy"),
    FASHION("Fashion"),
    GOTHIC("Gothic"),
    DISCO("Disco"),
    ARCADE("Arcade"),
    FUTURE("Future"),
    GLITCH("Glitch"),
    PAINT("Paint"),
    BLOCK("Block"),
    ;

    val family: FontFamily
        get() = when (this) {
            DISPLAY -> FontFamily(Font(R.font.bbh_bartle_regular))
            HEAVY -> com.mochyy.mochymusic.ui.theme.InterFontFamily
            SERIF -> FontFamily.Serif
            MONO -> FontFamily.Monospace
            SCRIPT -> FontFamily.Cursive
            POSTER -> FontFamily(Font(R.font.re_bebas))
            MARKER -> FontFamily(Font(R.font.re_marker))
            BRUSH -> FontFamily(Font(R.font.re_pacifico))
            WEDDING -> FontFamily(Font(R.font.re_vibes))
            FASHION -> FontFamily(Font(R.font.re_abril))
            GOTHIC -> FontFamily(Font(R.font.re_gothic))
            DISCO -> FontFamily(Font(R.font.re_monoton))
            ARCADE -> FontFamily(Font(R.font.re_pixel))
            FUTURE -> FontFamily(Font(R.font.re_audiowide))
            GLITCH -> FontFamily(Font(R.font.re_glitch))
            PAINT -> FontFamily(Font(R.font.re_wet))
            BLOCK -> FontFamily(Font(R.font.re_shade))
        }

    val weight: FontWeight
        get() = when (this) {
            HEAVY -> FontWeight.Black
            SERIF -> FontWeight.Bold
            else -> FontWeight.Normal
        }
}

@Serializable
data class AlbumLook(
    val mode: TitleMode = TitleMode.DEFAULT,
    /** a built-in [TitleFont] name, or "file:<name>" for a font someone added from their files */
    val font: String = TitleFont.DISPLAY.name,
    /** the picked picture, copied into the app's own folder */
    val imageFile: String? = null,
    /** how big the title is, 1 being its normal size */
    val size: Float = 1f,

    // ---- the ReEditor ----
    /** what the title picture is: a still, a moving gif, or a short video (a cut-in) */
    val logoKind: MediaKind = MediaKind.IMAGE,
    /** the page's own artwork from the phone, in place of the album's cover */
    val artFile: String? = null,
    val artKind: MediaKind = MediaKind.IMAGE,
    /** the album's moving cover, when it has one and no artwork of your own is set */
    val motion: Boolean = true,
    /** how far the artwork melts into the page colour: 0 a short fade at the bottom, 1 a long soft one */
    val blend: Float = 0.5f,
    /** colours as ARGB, null following the artwork: the title, the smaller text, the buttons, the lyrics and the page */
    val primary: Int? = null,
    val secondary: Int? = null,
    val tertiary: Int? = null,
    val lyrics: Int? = null,
    val background: Int? = null,
    /** the font for the rest of the page's text, same keys as [font]; null keeps the app's */
    val bodyFont: String? = null,
    /** the font the lyrics use while a song from this album plays, same keys as [font]; null keeps the one from settings */
    val lyricsFont: String? = null,
    /** a song that starts when the page opens */
    val themeSongId: String? = null,
    val themeSongTitle: String? = null,
    /** start the theme song even over something already playing; off, it only starts when nothing is */
    val themeOverMusic: Boolean = false,
    /** a moving logo or artwork plays its own sound too */
    val clipSound: Boolean = false,

    // ---- effects on the artwork ----
    val vignette: Float = 0f,
    val grain: Float = 0f,
    /** a colour laid over the artwork's colours, ARGB */
    val tint: Int? = null,
    val tintAmount: Float = 0.5f,
    /** a slow zoom and pan over the artwork */
    val drift: Boolean = false,
    /** see [LogoBlend]; works on still, moving and video logos alike */
    val logoBlend: LogoBlend = LogoBlend.NONE,
    /** a video logo plays only this stretch of itself, in ms; an end of 0 runs to the end */
    val logoClipStart: Long = 0L,
    val logoClipEnd: Long = 0L,
    /** a song's moving background (its canvas loop) used as the artwork, as a link; played and kept like the player's */
    val artLoop: String? = null,
    val artLoopSong: String? = null,
    /** the artwork stays put behind the whole page, the songs scrolling over it, instead of sitting in a band at the top */
    val fullPage: Boolean = false,
    /** the artwork crops to fill its space; off (the default), the whole picture shows, whatever its shape, on a soft blurred copy of itself */
    val artFill: Boolean = false,
    /** a logo framed into a cut-in strip, like the small moving strips game soundtracks get: the strip's shape (width ÷
     *  height), 0 keeps the logo's own shape */
    val logoShape: Float = 0f,
    /** how much of the line a framed strip takes */
    val logoWidth: Float = 0.8f,
    /** how far into the logo a framed strip zooms, and which part of it shows (0 to 1 across, 0 to 1 down) */
    val logoZoom: Float = 1f,
    val logoFocusX: Float = 0.5f,
    val logoFocusY: Float = 0.5f,

    // ---- ReEditor 2.0 ----
    /** where the artwork sits: zoomed in, and moved by a part of its frame (-0.5 to 0.5) */
    val artZoom: Float = 1f,
    val artX: Float = 0f,
    val artY: Float = 0f,
    /** the artwork's light and colour, all 0 when untouched (-1 to 1; the blur 0 to 1) */
    val light: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val warmth: Float = 0f,
    val blur: Float = 0f,
    /** two colours in place of the artwork's own: one for the dark parts, one for the bright ones */
    val duoDark: Int? = null,
    val duoLight: Int? = null,
    val air: CoverAir = CoverAir.NONE,
    val airAmount: Float = 0.5f,
    /** the page fades into this further down, and [aura] lets slow light in the page's colours move behind the songs */
    val background2: Int? = null,
    val aura: Boolean = false,
    val titleFill: TitleFill = TitleFill.PLAIN,
    /** the second colour of a faded title */
    val titleColor2: Int? = null,
    val titleSide: TitleSide = TitleSide.LEFT,
    val titleCaps: Boolean = false,
    val titleSpacing: Float = 0f,
    val titleGlow: Float = 0f,
    /** in degrees, -15 to 15 */
    val titleTilt: Float = 0f,
    val buttonShape: ButtonShape = ButtonShape.PILL,
    val buttonFill: ButtonFill = ButtonFill.SOLID,
    val rowStyle: RowStyle = RowStyle.COVERS,
    val hideStars: Boolean = false,
    val hideChips: Boolean = false,
    val stickers: List<ReSticker> = emptyList(),

    // ---- ReEditor 3.0 ----
    /** the artwork cut to a shape on a soft copy of itself, and how big the shape is */
    val artShape: ArtShape = ArtShape.FULL,
    val artSize: Float = 1f,
    val artFlip: Boolean = false,
    /** the title moved off its usual place, by a part of the artwork's width and height */
    val titleX: Float = 0f,
    val titleY: Float = 0f,
    /** the letters pulled wide or pressed narrow, the room between lines, and a hard shadow under them */
    val titleWide: Float = 1f,
    val titleLine: Float = 1f,
    val titleShadow: Float = 0f,
    val titleMove: TitleMove = TitleMove.OFF,
    /** how big the rest of the page's text is */
    val textSize: Float = 1f,
    val hideArtist: Boolean = false,
    /** an artist page's round photo */
    val hideAvatar: Boolean = false,
    val chipStyle: ChipStyle = ChipStyle.GLASS,
    val buttonSize: Float = 1f,
    val thumbShape: ThumbShape = ThumbShape.SOFT,
    val thumbSize: Float = 1f,
    /** more room between the songs, 0 to 1, and a thin line under each */
    val rowSpace: Float = 0f,
    val rowLines: Boolean = false,
    val hideHearts: Boolean = false,
    val hideRowArtist: Boolean = false,
    val drawing: List<ReStroke> = emptyList(),
    /** a big round play at the far right, the small buttons at the left */
    val bigPlay: Boolean = false,
) {
    /** the artwork effects for the page, null when there are none */
    val coverFx: com.mochyy.mochymusic.ui.component.detail.CoverFx?
        get() = com.mochyy.mochymusic.ui.component.detail.CoverFx(
            vignette = vignette,
            grain = grain,
            tint = tint?.let { androidx.compose.ui.graphics.Color(it) },
            tintAmount = tintAmount,
            drift = drift,
            light = light,
            contrast = contrast,
            saturation = saturation,
            warmth = warmth,
            blur = blur,
            duoDark = duoDark?.let { androidx.compose.ui.graphics.Color(it) },
            duoLight = duoLight?.let { androidx.compose.ui.graphics.Color(it) },
            zoom = artZoom,
            x = artX,
            y = artY,
            air = air,
            airAmount = airAmount,
            shape = artShape,
            shapeSize = artSize,
            flip = artFlip,
        ).takeUnless { it.none }

    /** the page's buttons, song list and title side */
    val detail: DetailLook
        get() = DetailLook(
            shape = buttonShape,
            fill = buttonFill,
            rows = rowStyle,
            side = titleSide,
            hideStars = hideStars,
            hideChips = hideChips,
            pickedTint = tertiary != null,
            titleX = titleX,
            titleY = titleY,
            textSize = textSize,
            hideCreator = hideArtist,
            chips = chipStyle,
            buttonSize = buttonSize,
            thumb = thumbShape,
            thumbSize = thumbSize,
            rowSpace = rowSpace,
            rowLines = rowLines,
            hideHearts = hideHearts,
            hideRowArtist = hideRowArtist,
            bigPlay = bigPlay,
        )

    /** the second page colour, the slow light and the stickers; null when the page has none of them */
    val dressing: DetailDressing?
        get() {
            if (background2 == null && !aura && stickers.isEmpty() && drawing.isEmpty()) return null
            val glow = if (!aura) emptyList() else {
                listOfNotNull(tertiary, background2, lyrics, primary).take(3).map { androidx.compose.ui.graphics.Color(it) }
                    .ifEmpty { listOf(androidx.compose.ui.graphics.Color.White) }
            }
            val stuck = stickers
            val drawn = drawing
            return DetailDressing(
                second = background2?.let { androidx.compose.ui.graphics.Color(it) },
                aura = glow,
                stickers = if (stuck.isEmpty() && drawn.isEmpty()) null else { mod ->
                    if (drawn.isNotEmpty()) ReDrawing(drawn, mod)
                    if (stuck.isNotEmpty()) ReStickers(stuck, mod)
                },
            )
        }

    /** the plain title is drawn by the page itself until one of these changes it */
    val lettered: Boolean
        get() = restyled || size != 1f || titleTilt != 0f || titleX != 0f || titleY != 0f || titleMove != TitleMove.OFF

    /** the letters themselves are changed, which an artist's own drawn logo can't wear */
    val restyled: Boolean
        get() = titleFill != TitleFill.PLAIN || titleCaps || titleSpacing != 0f || titleGlow > 0f || titleWide != 1f || titleLine != 1f || titleShadow > 0f

    /** every file of this album's own that the look uses */
    val files: Set<String>
        get() = setOfNotNull(imageFile, artFile) + stickers.filter { it.kind == StickerKind.PICTURE }.map { it.value }

    /** this album wearing [c]'s colours, fonts and effects, keeping its own artwork, logo, stickers and theme song */
    fun dressedIn(c: AlbumLook): AlbumLook {
        val logo = mode == TitleMode.IMAGE
        return c.copy(
            artFile = artFile, artKind = artKind, artLoop = artLoop, artLoopSong = artLoopSong, artFill = artFill, motion = motion,
            artZoom = artZoom, artX = artX, artY = artY,
            imageFile = imageFile, logoKind = logoKind, logoBlend = logoBlend,
            logoClipStart = logoClipStart, logoClipEnd = logoClipEnd,
            logoShape = logoShape, logoWidth = logoWidth, logoZoom = logoZoom, logoFocusX = logoFocusX, logoFocusY = logoFocusY,
            themeSongId = themeSongId, themeSongTitle = themeSongTitle, themeOverMusic = themeOverMusic, clipSound = clipSound,
            stickers = stickers, drawing = drawing, artFlip = artFlip,
            mode = if (logo) TitleMode.IMAGE else if (c.mode == TitleMode.IMAGE) TitleMode.DEFAULT else c.mode,
            font = if (logo) font else c.font,
            size = if (logo) size else if (c.mode == TitleMode.IMAGE) 1f else c.size,
        )
    }

    val titleFont: TitleFont get() = TitleFont.entries.firstOrNull { it.name == font } ?: TitleFont.DISPLAY

    /** anything the page needs to change colour or font for */
    val dressed: Boolean get() = background2 != null || artFile != null || artLoop != null || fullPage || primary != null || secondary != null || tertiary != null || background != null || bodyFont != null
}

/** how the title's letters are filled */
@Serializable
enum class TitleFill(val label: String) { PLAIN("Plain"), GRADIENT("Fade"), OUTLINE("Outline"), SHINE("Shine") }

/** how the title comes in or keeps moving */
@Serializable
enum class TitleMove(val label: String) { OFF("Still"), RISE("Rise"), ZOOM("Zoom"), REVEAL("Reveal"), FOCUS("Focus"), FLOAT("Float"), BREATHE("Breathe") }

/** what kind of file a picked artwork or logo is */
@Serializable
enum class MediaKind { IMAGE, GIF, VIDEO }

/** how a logo melts into the page: as it is, with its black made see-through, or with its white made see-through */
// "No green" keys out a green screen, so a cut-in filmed on green sits on the page with nothing round it (android 13 and up)
enum class LogoBlend(val label: String) { NONE("Off"), DROP_BLACK("No black"), DROP_WHITE("No white"), KEY_GREEN("No green") }

object AlbumLooks {
    private const val FileName = "album_looks.json"
    private const val PicturesFolder = "album_titles"
    /** a picked picture is shrunk to at most this wide, plenty for a title and light on storage */
    private const val MaxPictureWidth = 1200
    /** a moving artwork or cut-in is a short clip; anything past this is turned away instead of filling the phone */
    private const val MaxClipBytes = 60L * 1024 * 1024

    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()
    private val _all = MutableStateFlow<Map<String, AlbumLook>>(emptyMap())
    val all: StateFlow<Map<String, AlbumLook>> = _all.asStateFlow()
    @Volatile private var loaded = false

    /** reads the file once, the first time an album page opens */
    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val app = context.applicationContext
        scope.launch {
            lock.withLock {
                val stored = runCatching {
                    json.decodeFromString<Map<String, AlbumLook>>(file(app).readText())
                }.getOrNull().orEmpty()
                // anything set before the file was read stays
                _all.update { stored + it }
            }
        }
    }

    /** sets an album's look; null puts it back to normal and deletes its picture */
    fun set(context: Context, albumId: String, look: AlbumLook?) = replace(context, albumId, look)

    /** copies a picture from the phone into the app's folder, shrunk, and gives back where it went */
    suspend fun keepPicture(context: Context, albumId: String, uri: Uri): String? = withContext(Dispatchers.IO) {
        runCatching {
            val app = context.applicationContext
            val bitmap = decode(app, uri) ?: return@runCatching null
            val scaled = if (bitmap.width > MaxPictureWidth) {
                Bitmap.createScaledBitmap(bitmap, MaxPictureWidth, bitmap.height * MaxPictureWidth / bitmap.width, true)
            } else bitmap
            val folder = File(app.filesDir, PicturesFolder).apply { mkdirs() }
            // a new name each time, so the picture on screen is never served from an old cached copy
            val safeId = albumId.replace(Regex("[^A-Za-z0-9_-]"), "_")
            val out = File(folder, "${safeId}_${System.currentTimeMillis()}.png")
            out.outputStream().use { scaled.compress(Bitmap.CompressFormat.PNG, 100, it) }
            out.absolutePath
        }.getOrNull()
    }

    /**
     * copies a picked artwork or logo into the app's folder: a still is shrunk like a title picture, a gif or a video is
     * kept as it is (videos up to [MaxClipBytes]); null when it couldn't be read or is too big
     */
    /**
     * a still logo with its background cut out: the colour in its corners (a flat black, white or any one colour)
     * turns see-through, with a soft edge so letters don't get jaggy. saved as a new png next to the old one
     */
    suspend fun cutOut(context: Context, albumId: String, path: String): String? = withContext(Dispatchers.IO) {
        runCatching {
            val src = android.graphics.BitmapFactory.decodeFile(path) ?: return@runCatching null
            val w = src.width
            val h = src.height
            val px = IntArray(w * h)
            src.getPixels(px, 0, w, 0, 0, w, h)
            // the background is what the four corners agree on
            val corners = intArrayOf(px[0], px[w - 1], px[(h - 1) * w], px[h * w - 1])
            val kr = corners.sumOf { (it shr 16) and 0xFF } / 4
            val kg = corners.sumOf { (it shr 8) and 0xFF } / 4
            val kb = corners.sumOf { it and 0xFF } / 4
            val near = 34.0
            val far = 110.0
            for (i in px.indices) {
                val c = px[i]
                val a = (c ushr 24) and 0xFF
                if (a == 0) continue
                val dr = ((c shr 16) and 0xFF) - kr
                val dg = ((c shr 8) and 0xFF) - kg
                val db = (c and 0xFF) - kb
                val d = kotlin.math.sqrt((dr * dr + dg * dg + db * db).toDouble())
                val keep = ((d - near) / (far - near)).coerceIn(0.0, 1.0)
                px[i] = ((a * keep).toInt() shl 24) or (c and 0xFFFFFF)
            }
            val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            out.setPixels(px, 0, w, 0, 0, w, h)
            saveBitmap(context, albumId, out)
        }.getOrNull()
    }

    /** saves a bitmap (a logo found online, a cut-out) into the album pictures folder as a png */
    suspend fun saveBitmap(context: Context, albumId: String, bitmap: Bitmap): String? = withContext(Dispatchers.IO) {
        runCatching {
            val folder = File(context.applicationContext.filesDir, PicturesFolder).apply { mkdirs() }
            val safeId = albumId.replace(Regex("[^A-Za-z0-9_-]"), "_")
            val out = File(folder, "${safeId}_${System.currentTimeMillis()}.png")
            out.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
            out.absolutePath
        }.getOrNull()
    }

    suspend fun keepMedia(context: Context, albumId: String, uri: Uri, kind: MediaKind, maxWidth: Int = 1600): String? = withContext(Dispatchers.IO) {
        runCatching {
            val app = context.applicationContext
            val folder = File(app.filesDir, PicturesFolder).apply { mkdirs() }
            val safeId = albumId.replace(Regex("[^A-Za-z0-9_-]"), "_")
            val stamp = System.currentTimeMillis()
            when (kind) {
                MediaKind.IMAGE -> {
                    val bitmap = decode(app, uri) ?: return@runCatching null
                    val scaled = if (bitmap.width > maxWidth) {
                        Bitmap.createScaledBitmap(bitmap, maxWidth, bitmap.height * maxWidth / bitmap.width, true)
                    } else bitmap
                    val out = File(folder, "${safeId}_$stamp.png")
                    out.outputStream().use { scaled.compress(Bitmap.CompressFormat.PNG, 100, it) }
                    out.absolutePath
                }
                MediaKind.GIF, MediaKind.VIDEO -> {
                    val size = app.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
                    if (size > MaxClipBytes) return@runCatching null
                    val out = File(folder, "${safeId}_$stamp.${if (kind == MediaKind.GIF) "gif" else "mp4"}")
                    app.contentResolver.openInputStream(uri)?.use { input ->
                        out.outputStream().use { output ->
                            // stops early on a file that turns out bigger than it said
                            val buffer = ByteArray(64 * 1024)
                            var total = 0L
                            while (true) {
                                val n = input.read(buffer)
                                if (n < 0) break
                                total += n
                                if (total > MaxClipBytes) {
                                    output.close()
                                    out.delete()
                                    return@runCatching null
                                }
                                output.write(buffer, 0, n)
                            }
                        }
                    } ?: return@runCatching null
                    out.absolutePath
                }
            }
        }.getOrNull()
    }

    /** what kind of file the phone says [uri] is */
    fun kindOf(context: Context, uri: Uri): MediaKind {
        val type = context.contentResolver.getType(uri).orEmpty()
        return when {
            type.startsWith("video/") -> MediaKind.VIDEO
            // a webp may move or not; the gif path draws a still one just fine
            type == "image/gif" || type == "image/webp" -> MediaKind.GIF
            else -> MediaKind.IMAGE
        }
    }

    /** a saved look, swapping the old artwork and logo files for new ones; files no longer used are deleted */
    fun replace(context: Context, albumId: String, look: AlbumLook?) {
        val keep = look?.files.orEmpty()
        _all.value[albumId]?.files.orEmpty().filter { it !in keep }.forEach { File(it).delete() }
        _all.update { if (look == null) it - albumId else it + (albumId to look) }
        save(context.applicationContext)
    }

    private fun decode(context: Context, uri: Uri): Bitmap? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else {
            @Suppress("DEPRECATION")
            android.provider.MediaStore.Images.Media.getBitmap(context.contentResolver, uri)
        }

    private fun save(context: Context) {
        val snapshot = _all.value
        scope.launch {
            lock.withLock {
                runCatching { file(context).writeText(json.encodeToString(snapshot)) }
            }
        }
    }

    private fun file(context: Context) = File(context.filesDir, FileName)
}
