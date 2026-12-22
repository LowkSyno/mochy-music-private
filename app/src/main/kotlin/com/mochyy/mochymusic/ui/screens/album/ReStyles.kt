// ReStyles.kt
// the ReEditor's ready-made looks, one tap each, and the copy and paste that carries a look to another album.
// a style or a pasted look changes colours, fonts and effects only: your artwork, logo, stickers and theme song stay
package com.mochyy.mochymusic.ui.screens.album

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.mochyy.mochymusic.ui.component.detail.ButtonFill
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
