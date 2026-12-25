// the christmas drop, like the iphone app's: icons and banners offered from december 1 to january 7, and whatever was put on in that time stays

package com.mochyy.mochymusic.utils

import android.content.Context
import android.os.Build
import androidx.annotation.DrawableRes
import androidx.annotation.RawRes
import androidx.annotation.StringRes
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import com.mochyy.mochymusic.R
import java.time.LocalDate

/** [name] is saved for the ones that were kept, so it must never change */
enum class ChristmasBanner(@RawRes val loop: Int, @DrawableRes val still: Int, @StringRes val label: Int) {
    SnowyNight(R.raw.xmas_banner_snowy_night, R.drawable.xmas_still_snowy_night, R.string.xmas_banner_snowy_night),
    FairyLights(R.raw.xmas_banner_fairy_lights, R.drawable.xmas_still_fairy_lights, R.string.xmas_banner_fairy_lights),
    NorthernLights(R.raw.xmas_banner_northern_lights, R.drawable.xmas_still_northern_lights, R.string.xmas_banner_northern_lights),
    CandyCane(R.raw.xmas_banner_candy_cane, R.drawable.xmas_still_candy_cane, R.string.xmas_banner_candy_cane),
}

object ChristmasDrop {
    /** null until it's first read */
    private var kept: Set<String>? by mutableStateOf(null)

    fun liveOn(day: LocalDate): Boolean = day.monthValue == 12 || (day.monthValue == 1 && day.dayOfMonth <= 7)

    val live: Boolean get() = liveOn(LocalDate.now())

    fun icons(context: Context): List<AppIcon> {
        // launcher icons only switch on android 8+
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return emptyList()
        val all = AppIcon.presets.filter { it.family == AppIconFamily.Christmas }
        return if (live) all else all.filter { it.name in kept(context) }
    }

    fun banners(context: Context): List<ChristmasBanner> =
        if (live) ChristmasBanner.entries else ChristmasBanner.entries.filter { bannerId(it) in kept(context) }

    @StringRes
    fun note(): Int = if (live) R.string.christmas_note_live else R.string.christmas_note_kept

    fun bannerId(banner: ChristmasBanner) = "Banner${banner.name}"

    /** remembers that [id] was put on, so it's still offered after the drop is over */
    fun keep(context: Context, id: String?) {
        if (id == null || id in kept(context)) return
        val all = kept(context) + id
        kept = all
        prefs(context).edit { putStringSet(Key, all) }
    }

    private fun kept(context: Context): Set<String> =
        kept ?: prefs(context).getStringSet(Key, null).orEmpty().toSet()

    private fun prefs(context: Context) = context.getSharedPreferences("christmas", Context.MODE_PRIVATE)

    private const val Key = "kept"
}
