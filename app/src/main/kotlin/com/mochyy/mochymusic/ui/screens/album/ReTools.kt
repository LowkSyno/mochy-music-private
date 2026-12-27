// ReTools.kt
// what the ReEditor works with behind the scenes: the colours in a cover, styles made from them, styles you saved
// yourself, and a look as a code a friend can paste into theirs. the codes are the iPhone app's, so they work across both
package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.graphics.Bitmap
import android.util.Base64
import androidx.core.graphics.scale
import com.mochyy.mochymusic.ui.component.detail.ButtonFill
import com.mochyy.mochymusic.ui.component.detail.ArtShape
import com.mochyy.mochymusic.ui.component.detail.ButtonShape
import com.mochyy.mochymusic.ui.component.detail.ChipStyle
import com.mochyy.mochymusic.ui.component.detail.ThumbShape
import com.mochyy.mochymusic.ui.component.detail.CoverAir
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
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.longOrNull
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.zip.Deflater
import java.util.zip.Inflater
import kotlin.math.abs
import kotlin.random.Random

/** a look with nothing in it that belongs to one album */
internal fun AlbumLook.bare(): AlbumLook = AlbumLook().dressedIn(this)

// ---- colours ----------------------------------------------------------------------------------------------------

internal object RePalette {
    /** the colours of a cover, the most telling first, near-doubles left out */
    fun colors(bitmap: Bitmap, most: Int = 7): List<Int> {
        val side = 40
        val small = if (bitmap.width == side && bitmap.height == side) bitmap else bitmap.scale(side, side)
        val px = IntArray(side * side)
        small.getPixels(px, 0, side, 0, 0, side, side)
        class Pile { var r = 0; var g = 0; var b = 0; var count = 0 }
        val piles = HashMap<Int, Pile>()
        for (p in px) {
            val r = (p shr 16) and 0xFF
            val g = (p shr 8) and 0xFF
            val b = p and 0xFF
            val pile = piles.getOrPut((r / 32 shl 10) or (g / 32 shl 5) or (b / 32)) { Pile() }
            pile.r += r
            pile.g += g
            pile.b += b
            pile.count++
        }
        // a strong colour in a small spot is worth more than another shade of the background
        fun worth(p: Pile): Double {
            val r = p.r / p.count
            val g = p.g / p.count
            val b = p.b / p.count
            return p.count * (0.35 + (maxOf(r, g, b) - minOf(r, g, b)) / 255.0 * 2.2)
        }
        val out = ArrayList<Triple<Int, Int, Int>>()
        for (p in piles.values.sortedByDescending(::worth)) {
            val c = Triple(p.r / p.count, p.g / p.count, p.b / p.count)
            if (out.none { abs(it.first - c.first) + abs(it.second - c.second) + abs(it.third - c.third) < 90 }) out += c
            if (out.size == most) break
        }
        return out.map { (r, g, b) -> (0xFF shl 24) or (r shl 16) or (g shl 8) or b }
    }

    /** the one with the most colour in it */
    fun strongest(colors: List<Int>): Int? = colors.maxByOrNull { hsv(it).let { c -> c[1] * c[2] } }

    /** hue 0 to 1, strength, brightness */
    fun hsv(argb: Int): FloatArray = FloatArray(3).also {
        android.graphics.Color.colorToHSV(argb, it)
        it[0] /= 360f
    }

    fun of(h: Float, s: Float, v: Float): Int =
        android.graphics.Color.HSVToColor(floatArrayOf((h - kotlin.math.floor(h)) * 360f, s.coerceIn(0f, 1f), v.coerceIn(0f, 1f)))
}

/** seven styles made from this album's own cover, so they always belong to it */
internal fun stylesFrom(colors: List<Int>): List<ReStyle> {
    val main = RePalette.strongest(colors) ?: return emptyList()
    val m = RePalette.hsv(main)
    // a black and white cover stays black and white
    val grey = m[1] < 0.16f
    val other = colors.map(RePalette::hsv).firstOrNull { abs(it[0] - m[0]) > 0.08f && it[1] > 0.25f } ?: floatArrayOf(m[0] + 0.08f, m[1], m[2])
    val h = m[0]
    val h2 = other[0]
    val s = if (grey) 0f else maxOf(m[1], 0.5f)
    val s2 = if (grey) 0f else maxOf(other[1], 0.5f)
    fun c(h: Float, s: Float, v: Float): Int = RePalette.of(h, s, v)
    fun l(h: Float, s: Float, v: Float): Long = c(h, s, v).toLong()
    val white = 0xFFFFFFFF
    return listOf(
        // the artwork running into a dark page of its own shade, with one soft tint of it for all the words and buttons
        ReStyle("Studio", l(h, s * 0.3f, 0.14f), l(h, s * 0.2f, 0.96f), l(h, s * 0.16f, 0.68f), l(h, s * 0.2f, 0.96f), l(h, s * 0.25f, 1f), blend = 0.85f) {
            copy(bigPlay = true)
        },
        ReStyle("Deep", l(h, s * 0.8f, 0.12f), white, l(h, s * 0.3f, 0.82f), l(h, s * 0.8f, 0.92f), l(h, s * 0.45f, 1f), vignette = 0.35f, blend = 0.7f) {
            copy(background2 = c(h2, s2 * 0.8f, 0.05f))
        },
        ReStyle(
            "Aurora", l(h, s * 0.85f, 0.16f), white, l(h2, s2 * 0.35f, 0.9f), l(h2, s2 * 0.8f, 0.95f), l(h2, s2 * 0.5f, 1f),
            titleFont = TitleFont.HEAVY, drift = true, blend = 0.8f,
        ) {
            copy(background2 = c(h2, s2 * 0.85f, 0.12f), aura = true, titleFill = TitleFill.GRADIENT, titleColor2 = c(h2, s2 * 0.6f, 1f))
        },
        ReStyle(
            "Duo", l(h, s * 0.9f, 0.1f), l(h2, s2 * 0.3f, 1f), l(h2, s2 * 0.35f, 0.8f), l(h2, s2 * 0.75f, 0.95f), l(h2, s2 * 0.45f, 1f),
            titleFont = TitleFont.DISPLAY, blend = 0.6f,
        ) {
            copy(duoDark = c(h, s * 0.9f, 0.14f), duoLight = c(h2, s2 * 0.55f, 1f), buttonShape = ButtonShape.SOFT)
        },
        ReStyle(
            "Pastel", l(h, s * 0.18f, 0.96f), l(h, s * 0.85f, 0.2f), l(h, s * 0.5f, 0.42f), l(h, s * 0.75f, 0.6f), l(h, s * 0.55f, 0.95f), blend = 0.85f,
        ) {
            copy(background2 = c(h2, s2 * 0.22f, 0.93f), light = 0.12f, saturation = -0.15f)
        },
        ReStyle(
            "Poster", l(h, if (grey) 0f else 0.85f, if (grey) 0.1f else 0.55f), white, white, white, l(h, s * 0.3f, 1f),
            titleFont = TitleFont.DISPLAY, blend = 0.25f,
        ) {
            copy(titleCaps = true, size = 1.2f, buttonShape = ButtonShape.SQUARE, rowStyle = RowStyle.NUMBERS, contrast = 0.25f)
        },
        ReStyle(
            "Dream", l(h, s * 0.6f, 0.2f), l(h, s * 0.12f, 1f), l(h, s * 0.25f, 0.85f), l(h, s * 0.45f, 1f), l(h, s * 0.3f, 1f),
            titleFont = TitleFont.SCRIPT, drift = true, blend = 1f,
        ) {
            copy(blur = 0.12f, light = 0.1f, titleGlow = 0.7f, air = CoverAir.DUST, titleSide = TitleSide.MIDDLE)
        },
    )
}

/** everything mixed up, but never unreadable: one of the cover's styles or a classic, with a few lucky extras */
internal fun surpriseLook(colors: List<Int>, onto: AlbumLook, luck: Random = Random): AlbumLook {
    val style = (stylesFrom(colors) + ReStyleShelves.flatMap { it.second }).random(luck)
    val worn = style.applyTo(onto)
    // fonts that are hard to read or very wide only come with a style made for them
    val fonts = TitleFont.entries - setOf(TitleFont.ARCADE, TitleFont.GLITCH, TitleFont.PAINT, TitleFont.BLOCK, TitleFont.GOTHIC, TitleFont.DISCO)
    return worn.copy(
        font = if (worn.mode == TitleMode.FONT) fonts.random(luck).name else worn.font,
        air = if (luck.nextBoolean()) CoverAir.NONE else CoverAir.entries.random(luck),
        airAmount = 0.3f + 0.4f * luck.nextFloat(),
        aura = luck.nextBoolean(),
        titleSide = listOf(TitleSide.LEFT, TitleSide.LEFT, TitleSide.MIDDLE).random(luck),
        titleFill = TitleFill.entries.random(luck),
        buttonShape = ButtonShape.entries.random(luck),
        rowStyle = RowStyle.entries.random(luck),
        artShape = if (luck.nextInt(3) > 0) worn.artShape else ArtShape.entries.random(luck),
        thumbShape = ThumbShape.entries.random(luck),
        chipStyle = ChipStyle.entries.random(luck),
        titleMove = listOf(TitleMove.OFF, TitleMove.RISE, TitleMove.ZOOM, TitleMove.REVEAL, TitleMove.FOCUS).random(luck),
    )
}

/**
 * the one-tap makeover: tidier than a surprise. the colours come from the picture, then a font, a shape and a way in that
 * go together. [turn] walks through them, so tapping again always gives another one
 */
internal fun makeoverLook(colors: List<Int>, onto: AlbumLook, turn: Int): AlbumLook {
    val made = stylesFrom(colors).ifEmpty { ReStyleShelves.first().second }
    val worn = made[turn % made.size].applyTo(onto).copy(titleMove = TitleMove.RISE)
    fun AlbumLook.lettered(font: TitleFont, big: Float) =
        if (mode == TitleMode.IMAGE) this else copy(mode = TitleMode.FONT, font = font.name, size = big, titleFill = TitleFill.PLAIN)
    return when (turn % 8) {
        // the first one keeps it clean: the title as it is, a little bigger
        0 -> worn.copy(size = if (onto.mode == TitleMode.IMAGE) onto.size else 1.15f, mode = if (onto.mode == TitleMode.IMAGE) onto.mode else TitleMode.DEFAULT)
        7 -> worn.lettered(TitleFont.POSTER, 1.7f).copy(titleCaps = onto.mode != TitleMode.IMAGE, titleLine = 0.9f, aura = true)
        1 -> worn.lettered(TitleFont.FASHION, 1.3f).copy(titleSide = TitleSide.MIDDLE, artShape = ArtShape.CARD, chipStyle = ChipStyle.PLAIN, titleMove = TitleMove.FOCUS)
        2 -> worn.lettered(TitleFont.HEAVY, 1.2f).copy(fullPage = true, buttonFill = ButtonFill.GLASS, rowStyle = RowStyle.CARDS, titleMove = TitleMove.ZOOM)
        3 -> worn.lettered(TitleFont.SERIF, 1.2f).copy(titleSide = TitleSide.MIDDLE, artShape = ArtShape.ARCH, buttonShape = ButtonShape.SOFT, chipStyle = ChipStyle.LINE)
        4 -> worn.lettered(TitleFont.BRUSH, 1.2f).copy(titleSide = TitleSide.MIDDLE, artShape = ArtShape.CIRCLE, thumbShape = ThumbShape.ROUND, titleMove = TitleMove.REVEAL)
        5 -> worn.lettered(TitleFont.MARKER, 1.25f).copy(titleTilt = -3f, buttonShape = ButtonShape.SQUARE, chipStyle = ChipStyle.SOLID, grain = 0.25f)
        else -> worn.lettered(TitleFont.DISPLAY, 1f).copy(aura = true, rowStyle = RowStyle.NUMBERS, titleMove = TitleMove.REVEAL)
    }
}

/** a filter for the artwork: sets its light and colours in one tap and leaves the rest of the page alone */
internal data class ReFilter(
    val name: String,
    val light: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val warmth: Float = 0f,
    val blur: Float = 0f,
    val vignette: Float = 0f,
    val grain: Float = 0f,
    val dark: Long? = null,
    val bright: Long? = null,
) {
    fun applyTo(l: AlbumLook): AlbumLook = l.copy(
        light = light, contrast = contrast, saturation = saturation, warmth = warmth, blur = blur, vignette = vignette, grain = grain,
        duoDark = dark?.toInt(), duoLight = bright?.toInt(), tint = null,
    )
}

internal val ReFilters = listOf(
    ReFilter("None"),
    ReFilter("Vivid", contrast = 0.2f, saturation = 0.5f),
    ReFilter("Noir", contrast = 0.4f, saturation = -1f, vignette = 0.45f),
    ReFilter("Faded", light = 0.14f, contrast = -0.4f, saturation = -0.25f),
    ReFilter("Golden", light = 0.05f, saturation = 0.1f, warmth = 0.75f),
    ReFilter("Cold", contrast = 0.12f, saturation = -0.15f, warmth = -0.7f),
    ReFilter("Film", contrast = -0.12f, warmth = 0.3f, vignette = 0.45f, grain = 0.55f),
    ReFilter("Haze", light = 0.16f, contrast = -0.1f, saturation = 0.15f, blur = 0.14f),
    ReFilter("Night", light = -0.35f, contrast = 0.2f, warmth = -0.35f, vignette = 0.6f),
    ReFilter("Blueprint", dark = 0xFF0A1B5C, bright = 0xFFC4E4FF),
    ReFilter("Acid", dark = 0xFF1D0040, bright = 0xFFD8FF42),
    ReFilter("Rose", dark = 0xFF330620, bright = 0xFFFFC2D9),
    ReFilter("Ember", dark = 0xFF170306, bright = 0xFFFF7A4F),
    ReFilter("Mint", dark = 0xFF022B2B, bright = 0xFFBFFFE4),
)

// ---- your own styles --------------------------------------------------------------------------------------------

/** a style you saved yourself, to put on any album */
@Serializable
data class ReSavedStyle(val id: String = UUID.randomUUID().toString(), val name: String, val look: AlbumLook)

object ReMyStyles {
    private const val FileName = "re_styles.json"
    private const val Most = 60
    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()
    private val _all = MutableStateFlow<List<ReSavedStyle>>(emptyList())
    val all: StateFlow<List<ReSavedStyle>> = _all.asStateFlow()
    @Volatile private var loaded = false

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val file = File(context.applicationContext.filesDir, FileName)
        scope.launch {
            lock.withLock {
                val stored = runCatching { json.decodeFromString<List<ReSavedStyle>>(file.readText()) }.getOrNull().orEmpty()
                // one saved before the file was read stays
                _all.update { now -> now + stored.filter { s -> now.none { it.id == s.id } } }
            }
        }
    }

    fun save(context: Context, look: AlbumLook, name: String) {
        val clean = name.trim().take(24)
        _all.update { (listOf(ReSavedStyle(name = clean.ifEmpty { "Style ${it.size + 1}" }, look = look.bare())) + it).take(Most) }
        store(context)
    }

    fun remove(context: Context, style: ReSavedStyle) {
        _all.update { all -> all.filter { it.id != style.id } }
        store(context)
    }

    private fun store(context: Context) {
        val file = File(context.applicationContext.filesDir, FileName)
        scope.launch { lock.withLock { runCatching { file.writeText(json.encodeToString(_all.value)) } } }
    }
}

// ---- a look as a code -------------------------------------------------------------------------------------------

/**
 * a look as a line of text a friend can paste into their own ReEditor, on android or iPhone. only colours, fonts and
 * effects go in: never pictures, clips or stickers
 */
internal object ReCode {
    private const val Start = "RELOOK1."
    private const val MostText = 6000
    private const val MostBytes = 60_000

    fun text(look: AlbumLook): String {
        val usual = fields(AlbumLook())
        // only what was changed, so the code stays short
        val changed = JsonObject(fields(look.bare()).filter { (key, value) -> usual[key] != value })
        val deflater = Deflater(Deflater.BEST_COMPRESSION, true)
        deflater.setInput(changed.toString().toByteArray())
        deflater.finish()
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(1024)
        while (!deflater.finished()) out.write(buffer, 0, deflater.deflate(buffer))
        deflater.end()
        return Start + Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }

    /**
     * reads a code out of a message. it comes from outside the app, so its size is capped, numbers are pulled back into
     * range, and only the fields named here are looked at, none of which can point at a file or a link
     */
    fun look(text: String): AlbumLook? = runCatching {
        val at = text.indexOf(Start)
        if (at < 0) return null
        val code = text.substring(at + Start.length).takeWhile { !it.isWhitespace() }
        if (code.isEmpty() || code.length > MostText) return null
        val found = unpack(Base64.decode(code, Base64.DEFAULT)) ?: return null
        read(Json.parseToJsonElement(found).jsonObject)
    }.getOrNull()

    private fun unpack(bytes: ByteArray): String? {
        val inflater = Inflater(true)
        try {
            inflater.setInput(bytes)
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(4096)
            while (!inflater.finished()) {
                val n = inflater.inflate(buffer)
                if (n == 0 && (inflater.needsInput() || inflater.needsDictionary())) break
                out.write(buffer, 0, n)
                if (out.size() > MostBytes) return null
            }
            return out.toString("UTF-8")
        } finally {
            inflater.end()
        }
    }

    private fun num(v: Float) = JsonPrimitive((Math.round(v * 1000.0) / 1000.0))
    private fun name(e: Enum<*>) = JsonPrimitive(e.name.lowercase())

    // the iPhone app's names for the same things
    private fun fields(l: AlbumLook): Map<String, JsonElement> = buildMap {
        put("mode", JsonPrimitive(if (l.mode == TitleMode.FONT) "font" else "normal"))
        if (l.mode == TitleMode.FONT) put("titleFontKey", JsonPrimitive(l.font))
        fun color(key: String, v: Int?) { if (v != null) put(key, JsonPrimitive(v.toLong() and 0xFFFFFFFFL)) }
        color("primary", l.primary)
        color("secondary", l.secondary)
        color("tertiary", l.tertiary)
        color("lyrics", l.lyrics)
        color("background", l.background)
        color("background2", l.background2)
        color("tint", l.tint)
        color("duoDark", l.duoDark)
        color("duoLight", l.duoLight)
        color("titleColor2", l.titleColor2)
        l.bodyFont?.let { put("bodyFont", JsonPrimitive(it)) }
        l.lyricsFont?.let { put("lyricsFont", JsonPrimitive(it)) }
        put("size", num(l.size))
        put("blend", num(l.blend))
        put("vignette", num(l.vignette))
        put("grain", num(l.grain))
        put("tintAmount", num(l.tintAmount))
        put("light", num(l.light))
        put("contrast", num(l.contrast))
        put("saturation", num(l.saturation))
        put("warmth", num(l.warmth))
        put("blur", num(l.blur))
        put("airAmount", num(l.airAmount))
        put("titleSpacing", num(l.titleSpacing))
        put("titleGlow", num(l.titleGlow))
        put("titleTilt", num(l.titleTilt))
        put("drift", JsonPrimitive(l.drift))
        put("fullPage", JsonPrimitive(l.fullPage))
        put("aura", JsonPrimitive(l.aura))
        put("titleCaps", JsonPrimitive(l.titleCaps))
        put("hideStars", JsonPrimitive(l.hideStars))
        put("hideChips", JsonPrimitive(l.hideChips))
        put("air", name(l.air))
        put("titleFill", name(l.titleFill))
        put("titleSide", name(l.titleSide))
        put("buttonShape", name(l.buttonShape))
        put("buttonFill", name(l.buttonFill))
        put("rowStyle", name(l.rowStyle))
        put("artShape", name(l.artShape))
        put("artSize", num(l.artSize))
        put("titleX", num(l.titleX))
        put("titleY", num(l.titleY))
        put("titleWide", num(l.titleWide))
        put("titleLine", num(l.titleLine))
        put("titleShadow", num(l.titleShadow))
        put("titleMove", name(l.titleMove))
        put("textSize", num(l.textSize))
        put("hideArtist", JsonPrimitive(l.hideArtist))
        put("hideAvatar", JsonPrimitive(l.hideAvatar))
        put("chipStyle", name(l.chipStyle))
        put("buttonSize", num(l.buttonSize))
        put("thumbShape", name(l.thumbShape))
        put("thumbSize", num(l.thumbSize))
        put("rowSpace", num(l.rowSpace))
        put("rowLines", JsonPrimitive(l.rowLines))
        put("hideHearts", JsonPrimitive(l.hideHearts))
        put("hideRowArtist", JsonPrimitive(l.hideRowArtist))
        put("bigPlay", JsonPrimitive(l.bigPlay))
    }

    private fun read(o: JsonObject): AlbumLook {
        val d = AlbumLook()
        fun one(key: String) = o[key] as? JsonPrimitive
        fun fit(key: String, usual: Float, low: Float, high: Float): Float {
            val v = one(key)?.doubleOrNull ?: return usual
            return if (v.isFinite()) v.toFloat().coerceIn(low, high) else usual
        }
        // always solid: a see-through page would show nothing
        fun color(key: String): Int? = one(key)?.longOrNull?.let { (it or 0xFF000000L).toInt() }
        fun yes(key: String) = one(key)?.booleanOrNull ?: false
        // a font someone added themselves isn't on this phone
        fun font(key: String) = one(key)?.contentOrNull?.let { k -> TitleFont.entries.firstOrNull { it.name.equals(k, ignoreCase = true) }?.name }
        fun <E : Enum<E>> pick(key: String, all: List<E>, usual: E): E =
            one(key)?.contentOrNull?.let { k -> all.firstOrNull { it.name.equals(k, ignoreCase = true) } } ?: usual
        // an iPhone that never opened the font list sends only its built-in font's name; one it added itself isn't here
        val title = if (one("titleFontKey") != null) font("titleFontKey") else font("font") ?: d.font
        return d.copy(
            mode = if (one("mode")?.contentOrNull == "font" && title != null) TitleMode.FONT else TitleMode.DEFAULT,
            font = title ?: d.font,
            primary = color("primary"), secondary = color("secondary"), tertiary = color("tertiary"), lyrics = color("lyrics"),
            background = color("background"), background2 = color("background2"), tint = color("tint"),
            duoDark = color("duoDark"), duoLight = color("duoLight"), titleColor2 = color("titleColor2"),
            bodyFont = font("bodyFont"), lyricsFont = font("lyricsFont"),
            size = fit("size", d.size, 0.5f, 2.4f), blend = fit("blend", d.blend, 0f, 1f),
            vignette = fit("vignette", 0f, 0f, 1f), grain = fit("grain", 0f, 0f, 1f), tintAmount = fit("tintAmount", d.tintAmount, 0f, 1f),
            light = fit("light", 0f, -1f, 1f), contrast = fit("contrast", 0f, -1f, 1f), saturation = fit("saturation", 0f, -1f, 1f),
            warmth = fit("warmth", 0f, -1f, 1f), blur = fit("blur", 0f, 0f, 1f), airAmount = fit("airAmount", d.airAmount, 0f, 1f),
            titleSpacing = fit("titleSpacing", 0f, -0.5f, 1f), titleGlow = fit("titleGlow", 0f, 0f, 1f), titleTilt = fit("titleTilt", 0f, -15f, 15f),
            drift = yes("drift"), fullPage = yes("fullPage"), aura = yes("aura"), titleCaps = yes("titleCaps"),
            hideStars = yes("hideStars"), hideChips = yes("hideChips"),
            air = pick("air", CoverAir.entries, d.air), titleFill = pick("titleFill", TitleFill.entries, d.titleFill),
            titleSide = pick("titleSide", TitleSide.entries, d.titleSide), buttonShape = pick("buttonShape", ButtonShape.entries, d.buttonShape),
            buttonFill = pick("buttonFill", ButtonFill.entries, d.buttonFill), rowStyle = pick("rowStyle", RowStyle.entries, d.rowStyle),
            artShape = pick("artShape", ArtShape.entries, d.artShape), artSize = fit("artSize", 1f, 0.6f, 1.35f),
            titleX = fit("titleX", 0f, -0.6f, 0.6f), titleY = fit("titleY", 0f, -0.75f, 0.15f),
            titleWide = fit("titleWide", 1f, 0.6f, 1.6f), titleLine = fit("titleLine", 1f, 0.7f, 1.5f), titleShadow = fit("titleShadow", 0f, 0f, 1f),
            titleMove = pick("titleMove", TitleMove.entries, d.titleMove), textSize = fit("textSize", 1f, 0.8f, 1.35f),
            hideArtist = yes("hideArtist"), hideAvatar = yes("hideAvatar"), chipStyle = pick("chipStyle", ChipStyle.entries, d.chipStyle),
            buttonSize = fit("buttonSize", 1f, 0.8f, 1.25f), thumbShape = pick("thumbShape", ThumbShape.entries, d.thumbShape),
            thumbSize = fit("thumbSize", 1f, 0.7f, 1.6f), rowSpace = fit("rowSpace", 0f, 0f, 1f), rowLines = yes("rowLines"),
            hideHearts = yes("hideHearts"), hideRowArtist = yes("hideRowArtist"), bigPlay = yes("bigPlay"),
        )
    }
}
