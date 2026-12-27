// ReStyles.kt
// the ReEditor's ready-made looks, one tap each, and the copy and paste that carries a look to another album.
// a style or a pasted look changes colours, fonts and effects only: your artwork, logo, stickers and theme song stay
package com.mochyy.mochymusic.ui.screens.album

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.mochyy.mochymusic.ui.component.detail.ArtShape
import com.mochyy.mochymusic.ui.component.detail.ButtonFill
import com.mochyy.mochymusic.ui.component.detail.ChipStyle
import com.mochyy.mochymusic.ui.component.detail.ThumbShape
import com.mochyy.mochymusic.ui.component.detail.ButtonShape
import com.mochyy.mochymusic.ui.component.detail.CoverAir
import com.mochyy.mochymusic.ui.component.detail.RowStyle
import com.mochyy.mochymusic.ui.component.detail.TitleSide

internal data class ReStyle(
    val name: String,
    val background: Long?,
    val primary: Long?,
    val secondary: Long?,
    val tertiary: Long?,
    val lyrics: Long?,
    val titleFont: TitleFont? = null,
    val bodyFont: TitleFont? = null,
    val vignette: Float = 0f,
    val grain: Float = 0f,
    val tint: Long? = null,
    val tintAmount: Float = 0.5f,
    val drift: Boolean = false,
    val blend: Float = 0.5f,
    /** what only this style does, on top of the rest */
    val extra: (AlbumLook.() -> AlbumLook)? = null,
) {
    fun applyTo(l: AlbumLook): AlbumLook {
        // the title's size belongs to the style, except on a logo
        val worn = base(l).copy(size = 1f).let { extra?.invoke(it) ?: it }
        return if (l.mode == TitleMode.IMAGE) worn.copy(size = l.size) else worn
    }

    private fun base(l: AlbumLook): AlbumLook = l.copy(
        background = background?.toInt(),
        primary = primary?.toInt(),
        secondary = secondary?.toInt(),
        tertiary = tertiary?.toInt(),
        lyrics = lyrics?.toInt(),
        // a logo stays a logo; otherwise the style's title font, or the album's own title
        mode = when {
            l.mode == TitleMode.IMAGE -> TitleMode.IMAGE
            titleFont != null -> TitleMode.FONT
            else -> TitleMode.DEFAULT
        },
        font = titleFont?.name ?: l.font,
        bodyFont = bodyFont?.name,
        vignette = vignette,
        grain = grain,
        tint = tint?.toInt(),
        tintAmount = tintAmount,
        drift = drift,
        blend = blend,
        // nothing of the last style shines through
        light = 0f, contrast = 0f, saturation = 0f, warmth = 0f, blur = 0f, duoDark = null, duoLight = null,
        air = CoverAir.NONE, airAmount = 0.5f, background2 = null, aura = false,
        titleFill = TitleFill.PLAIN, titleColor2 = null, titleSide = TitleSide.LEFT, titleCaps = false,
        titleSpacing = 0f, titleGlow = 0f, titleTilt = 0f,
        buttonShape = ButtonShape.PILL, buttonFill = ButtonFill.SOLID, rowStyle = RowStyle.COVERS,
        artShape = ArtShape.FULL, artSize = 1f, titleX = 0f, titleY = 0f, titleWide = 1f, titleLine = 1f, titleShadow = 0f,
        titleMove = TitleMove.OFF, textSize = 1f, chipStyle = ChipStyle.GLASS, buttonSize = 1f,
        thumbShape = ThumbShape.SOFT, thumbSize = 1f, rowSpace = 0f, rowLines = false, bigPlay = false,
    )
}

internal val ReStyles = listOf(
    ReStyle("Midnight", 0xFF0B0F1E, 0xFFFFFFFF, 0xFF9AA4C7, 0xFF6C8CFF, 0xFF9DB4FF, vignette = 0.5f, grain = 0.15f, blend = 0.7f),
    ReStyle("Neon", 0xFF0A0A0F, 0xFFFFFFFF, 0xFFFF7AD9, 0xFF00F0FF, 0xFFFF4FD8, titleFont = TitleFont.HEAVY, vignette = 0.45f, tint = 0xFFFF00CC, tintAmount = 0.28f),
    ReStyle("Paper", 0xFFF3EEE3, 0xFF1B1B1B, 0xFF5C574E, 0xFFB4532A, 0xFFB4532A, titleFont = TitleFont.SERIF, bodyFont = TitleFont.SERIF, grain = 0.4f, blend = 0.8f),
    ReStyle("Sunset", 0xFF2A0E14, 0xFFFFE9D6, 0xFFFFB38A, 0xFFFF6A3D, 0xFFFFA45C, tint = 0xFFFF5A36, tintAmount = 0.25f, vignette = 0.3f),
    ReStyle("Ocean", 0xFF04212B, 0xFFE6FBFF, 0xFF7FD3E6, 0xFF00C2D1, 0xFF5CE1E6, drift = true, blend = 0.75f),
    ReStyle("Mono", 0xFF0E0E0E, 0xFFFFFFFF, 0xFF9A9A9A, 0xFFFFFFFF, 0xFFFFFFFF, titleFont = TitleFont.MONO, tint = 0xFF808080, tintAmount = 1f, grain = 0.3f),
    ReStyle("Vapor", 0xFF1A0F2E, 0xFFFFF1FF, 0xFFC7A8FF, 0xFFFF71CE, 0xFF01CDFE, titleFont = TitleFont.SCRIPT, tint = 0xFFB967FF, tintAmount = 0.3f, drift = true),
    ReStyle("Gold", 0xFF14110A, 0xFFFFF4D6, 0xFFD8C08A, 0xFFE7B53C, 0xFFF2C14E, titleFont = TitleFont.SERIF, vignette = 0.6f),
    // keeps the album's own colours and just makes the artwork look shot on film
    ReStyle("Film", null, null, null, null, null, vignette = 0.55f, grain = 0.55f, tint = 0xFFC9A26B, tintAmount = 0.22f),
)

private val Magazine = listOf(
    ReStyle("Cover story", 0xFFEFE9DF, 0xFF16130F, 0xFF6A6257, 0xFFC8102E, 0xFFC8102E, titleFont = TitleFont.FASHION, bodyFont = TitleFont.SERIF, blend = 0.35f) {
        copy(size = 1.35f, titleLine = 0.9f, buttonShape = ButtonShape.SQUARE, chipStyle = ChipStyle.PLAIN, rowStyle = RowStyle.WORDS, rowLines = true)
    },
    ReStyle("Gallery", 0xFFF7F7F5, 0xFF111111, 0xFF77756F, 0xFF111111, 0xFFFFFFFF, blend = 0.3f) {
        copy(artShape = ArtShape.SQUARE, titleSide = TitleSide.MIDDLE, buttonShape = ButtonShape.SQUARE, chipStyle = ChipStyle.PLAIN, thumbShape = ThumbShape.SQUARE, rowLines = true)
    },
    ReStyle("Headline", 0xFFE8231A, 0xFFFFFFFF, 0xFFFFD9D6, 0xFFFFFFFF, 0xFFFFFFFF, titleFont = TitleFont.POSTER, blend = 0.3f) {
        copy(size = 1.8f, titleCaps = true, titleLine = 0.85f, buttonShape = ButtonShape.SQUARE, rowStyle = RowStyle.NUMBERS, chipStyle = ChipStyle.LINE, contrast = 0.2f)
    },
    ReStyle("Editorial", 0xFF111111, 0xFFFFFFFF, 0xFF9B9B9B, 0xFFFFFFFF, 0xFFFFFFFF, titleFont = TitleFont.FASHION, blend = 0.4f) {
        copy(saturation = -1f, contrast = 0.2f, size = 1.3f, buttonFill = ButtonFill.LINE, buttonShape = ButtonShape.SQUARE, chipStyle = ChipStyle.PLAIN, rowStyle = RowStyle.NUMBERS, rowSpace = 0.3f)
    },
    ReStyle("Frame", 0xFF1B1A18, 0xFFF4EDE0, 0xFFA59C8C, 0xFFD6B77A, 0xFFF0D59C, titleFont = TitleFont.SERIF) {
        copy(artShape = ArtShape.ARCH, titleSide = TitleSide.MIDDLE, chipStyle = ChipStyle.PLAIN, titleMove = TitleMove.RISE)
    },
)

private val Loud = listOf(
    ReStyle("Street", 0xFF101010, 0xFFFFE600, 0xFFD9D9D9, 0xFFFFE600, 0xFFFFE600, titleFont = TitleFont.MARKER, vignette = 0.4f, grain = 0.35f) {
        copy(size = 1.25f, titleTilt = -4f, buttonShape = ButtonShape.SQUARE, chipStyle = ChipStyle.SOLID, titleMove = TitleMove.ZOOM)
    },
    ReStyle("Arcade", 0xFF0B0524, 0xFF5CFFB1, 0xFFB49CFF, 0xFFFF3D8B, 0xFF5CFFB1, titleFont = TitleFont.ARCADE, vignette = 0.5f) {
        copy(size = 0.75f, titleLine = 1.3f, titleGlow = 0.5f, buttonShape = ButtonShape.SQUARE, thumbShape = ThumbShape.SQUARE, chipStyle = ChipStyle.LINE, titleMove = TitleMove.REVEAL)
    },
    ReStyle("Disco", 0xFF1C0A2B, 0xFFFFD36B, 0xFFE7B8FF, 0xFFFF4FA3, 0xFFFFD36B, titleFont = TitleFont.DISCO, drift = true) {
        copy(titleGlow = 0.6f, aura = true, background2 = 0xFF3A0E3F.toInt(), artShape = ArtShape.CIRCLE, titleSide = TitleSide.MIDDLE)
    },
    ReStyle("Glitch", 0xFF070709, 0xFFFFFFFF, 0xFF8BF3FF, 0xFFFF2E63, 0xFF08D9D6, titleFont = TitleFont.GLITCH, grain = 0.4f) {
        copy(titleShadow = 0.5f, titleColor2 = 0xFFFF2E63.toInt(), contrast = 0.3f, buttonShape = ButtonShape.SQUARE, titleMove = TitleMove.REVEAL)
    },
    ReStyle("Bubblegum", 0xFFFFC7DE, 0xFF7A0F44, 0xFFA3476F, 0xFFFF3E8A, 0xFFFF9CC5, titleFont = TitleFont.BRUSH, blend = 0.85f) {
        copy(background2 = 0xFFFFE9B8.toInt(), light = 0.1f, artShape = ArtShape.HEART, titleSide = TitleSide.MIDDLE, thumbShape = ThumbShape.ROUND, chipStyle = ChipStyle.SOLID)
    },
    ReStyle("Block party", 0xFF0F3BFF, 0xFFFFFFFF, 0xFFCFDAFF, 0xFFFFD400, 0xFFFFD400, titleFont = TitleFont.BLOCK, blend = 0.3f) {
        copy(titleCaps = true, size = 0.95f, buttonShape = ButtonShape.SOFT, rowStyle = RowStyle.CARDS, chipStyle = ChipStyle.SOLID)
    },
    ReStyle("Drip", 0xFF08150B, 0xFF7CFF4F, 0xFFA9C7AE, 0xFF7CFF4F, 0xFF7CFF4F, titleFont = TitleFont.PAINT, vignette = 0.5f) {
        copy(size = 1.15f, titleGlow = 0.35f, saturation = -0.4f)
    },
)

private val Calm = listOf(
    ReStyle("Love letter", 0xFF2A0D14, 0xFFFFE8E4, 0xFFD9A3A0, 0xFFE0607A, 0xFFFFB3BE, titleFont = TitleFont.WEDDING, blend = 0.85f) {
        copy(size = 1.4f, titleSide = TitleSide.MIDDLE, artShape = ArtShape.CIRCLE, chipStyle = ChipStyle.PLAIN, titleMove = TitleMove.FOCUS)
    },
    ReStyle("Morning", 0xFFFFF3E2, 0xFF3B2A1A, 0xFF8A725C, 0xFFE58B4A, 0xFFFFC38F, bodyFont = TitleFont.SERIF, titleFont = TitleFont.SERIF, blend = 0.9f) {
        copy(warmth = 0.35f, light = 0.08f, background2 = 0xFFFBDDBE.toInt(), rowSpace = 0.3f)
    },
    ReStyle("Forest", 0xFF0D1A12, 0xFFEAF5E9, 0xFF93B39A, 0xFF5FA777, 0xFFA6E3B3, blend = 0.8f, vignette = 0.35f) {
        copy(background2 = 0xFF060D09.toInt(), air = CoverAir.DUST, airAmount = 0.4f)
    },
    ReStyle("Rainy", 0xFF141B22, 0xFFE4EDF5, 0xFF8FA1B3, 0xFF7FA6C9, 0xFFB8D8F2, blend = 0.85f) {
        copy(air = CoverAir.RAIN, saturation = -0.35f, warmth = -0.3f, titleMove = TitleMove.FOCUS)
    },
    ReStyle("Snowed in", 0xFF1A2230, 0xFFFFFFFF, 0xFFB7C5DA, 0xFFA9C8F5, 0xFFDDEBFF, blend = 0.85f) {
        copy(air = CoverAir.SNOW, warmth = -0.2f, artShape = ArtShape.CARD, titleSide = TitleSide.MIDDLE)
    },
    ReStyle("Glass", null, 0xFFFFFFFF, 0xCCFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF) {
        copy(artShape = ArtShape.CARD, buttonFill = ButtonFill.GLASS, rowStyle = RowStyle.CARDS, titleSide = TitleSide.MIDDLE)
    },
)

private val Dark = listOf(
    ReStyle("Cathedral", 0xFF0A0A0B, 0xFFEDE6D8, 0xFF8E8678, 0xFF8B0F1A, 0xFFEDE6D8, titleFont = TitleFont.GOTHIC, vignette = 0.6f, grain = 0.3f) {
        copy(size = 1.3f, saturation = -0.6f, artShape = ArtShape.ARCH, titleSide = TitleSide.MIDDLE, buttonShape = ButtonShape.SQUARE)
    },
    ReStyle("Blackout", 0xFF000000, 0xFFFFFFFF, 0xFF7D7D7D, 0xFFFFFFFF, 0xFFFFFFFF, titleFont = TitleFont.POSTER, blend = 0.5f) {
        copy(size = 1.5f, titleCaps = true, rowStyle = RowStyle.WORDS, buttonFill = ButtonFill.LINE, chipStyle = ChipStyle.PLAIN)
    },
    ReStyle("Night drive", 0xFF060818, 0xFFFFFFFF, 0xFF8EA0D8, 0xFFFF3B6B, 0xFFFF7A9C, titleFont = TitleFont.FUTURE, vignette = 0.45f, tint = 0xFF4B3BFF, tintAmount = 0.22f) {
        copy(size = 0.95f, background2 = 0xFF1B0A2E.toInt(), aura = true, artShape = ArtShape.WIDE)
    },
    ReStyle("Blood moon", 0xFF120304, 0xFFFFE2DA, 0xFFB56A60, 0xFFE0261B, 0xFFFF6A5A, titleFont = TitleFont.HEAVY, vignette = 0.6f) {
        copy(duoDark = 0xFF120103.toInt(), duoLight = 0xFFFF5B45.toInt(), titleSpacing = -0.2f)
    },
    ReStyle("Ghost", 0xFF101214, 0xFFE9EEF2, 0xFF7F8A93, 0xFFE9EEF2, 0xFFE9EEF2) {
        copy(titleFill = TitleFill.OUTLINE, size = 1.35f, blur = 0.08f, saturation = -0.7f, titleMove = TitleMove.FOCUS, buttonFill = ButtonFill.GLASS)
    },
)

/** every ready-made style, by mood */
internal val ReStyleShelves: List<Pair<String, List<ReStyle>>> = listOf("Magazine" to Magazine, "Loud" to Loud, "Calm" to Calm, "Dark" to Dark, "Classics" to ReStyles)

/** a look copied from one album, waiting to be pasted on another; it lives until the app closes */
internal object ReClipboard {
    var look by mutableStateOf<AlbumLook?>(null)
        private set

    // files belong to the album they were picked for, so only the colours, fonts, effects and sizes travel
    fun copy(l: AlbumLook) {
        look = l.bare()
    }

    fun pasteOnto(target: AlbumLook): AlbumLook? = look?.let { target.dressedIn(it) }
}
