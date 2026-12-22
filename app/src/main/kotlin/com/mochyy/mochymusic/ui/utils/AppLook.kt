// AppLook.kt

package com.mochyy.mochymusic.ui.utils

import android.content.Context
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.datastore.preferences.core.MutablePreferences
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.AppLookBackupKey
import com.mochyy.mochymusic.constants.HomeStyle
import com.mochyy.mochymusic.constants.HomeStyleKey
import com.mochyy.mochymusic.constants.PlayerStyle
import com.mochyy.mochymusic.constants.PlayerStyleKey
import com.mochyy.mochymusic.constants.PlaylistStyle
import com.mochyy.mochymusic.constants.PlaylistStyleKey
import com.mochyy.mochymusic.constants.SimpleBarsKey
import com.mochyy.mochymusic.constants.SimpleLibraryKey
import com.mochyy.mochymusic.constants.SimpleSearchKey
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.flow.first

/**
 * The app's two looks: Re:Play's own, and a simple one. Each part of the app is switched by itself.
 * It changes the real settings, so what's picked in Customise and what's picked here always agree, keeps what each part
 * was before it went simple, and puts that back when it's switched to Re:Play again.
 */
object AppLook {
    enum class Area(@StringRes val title: Int, @StringRes val note: Int) {
        HOME(R.string.look_area_home, R.string.look_area_home_note),
        PLAYER(R.string.look_area_player, R.string.look_area_player_note),
        BARS(R.string.look_area_bars, R.string.look_area_bars_note),
        SEARCH(R.string.look_area_search, R.string.look_area_search_note),
        LIBRARY(R.string.look_area_library, R.string.look_area_library_note),
        PAGES(R.string.look_area_pages, R.string.look_area_pages_note),
        EFFECTS(R.string.look_area_effects, R.string.look_area_effects_note),
    }

    // the parts that are one of several styles, and the style that's the simple one
    private val styled: Map<Area, Pair<Preferences.Key<String>, String>> = mapOf(
        Area.HOME to Pair(HomeStyleKey, HomeStyle.SIMPLE.name),
        Area.PLAYER to Pair(PlayerStyleKey, PlayerStyle.PLAIN.name),
        Area.PAGES to Pair(PlaylistStyleKey, PlaylistStyle.SIMPLE.name),
    )

    // the parts that are simple or not
    private val switched: Map<Area, Preferences.Key<Boolean>> = mapOf(
        Area.BARS to SimpleBarsKey,
        Area.SEARCH to SimpleSearchKey,
        Area.LIBRARY to SimpleLibraryKey,
    )

    fun isSimple(prefs: Preferences, area: Area): Boolean = when (area) {
        Area.EFFECTS -> prefs[SmoothModeKey] == true
        else -> styled[area]?.let { (key, simple) -> prefs[key] == simple } ?: (prefs[switched.getValue(area)] == true)
    }

    suspend fun set(context: Context, area: Area, simple: Boolean) {
        context.dataStore.edit { apply(it, area, simple) }
    }

    /** every part at once */
    suspend fun setAll(context: Context, simple: Boolean) {
        context.dataStore.edit { applyAll(it, simple) }
    }

    internal fun applyAll(prefs: MutablePreferences, simple: Boolean) {
        Area.entries.forEach { area ->
            // smooth mode starts on by itself on an older phone: going back to re:play leaves it on there, it was never this switch's doing
            if (!simple && area == Area.EFFECTS && area.name !in backup(prefs)) return@forEach
            apply(prefs, area, simple)
        }
    }

    internal fun apply(prefs: MutablePreferences, area: Area, simple: Boolean) {
        if (isSimple(prefs, area) == simple) return
        val backup = backup(prefs)
        val style = styled[area]
        when {
            area == Area.EFFECTS -> {
                SmoothMode.apply(prefs, on = simple)
                if (simple) backup[area.name] = "" else backup.remove(area.name)
            }
            style != null -> {
                val (key, value) = style
                if (simple) {
                    // an empty one means it was never picked, so going back returns to the default
                    backup[area.name] = prefs[key].orEmpty()
                    prefs[key] = value
                } else {
                    val was = backup.remove(area.name)
                    if (was.isNullOrEmpty()) prefs.remove(key) else prefs[key] = was
                }
            }
            else -> prefs[switched.getValue(area)] = simple
        }
        if (backup.isEmpty()) prefs.remove(AppLookBackupKey)
        else prefs[AppLookBackupKey] = backup.entries.joinToString("\n") { "${it.key}=${it.value}" }
    }

    /** the simple pages used to be the Classic style: a phone that went simple back then moves on to the simple one */
    suspend fun moveOn(context: Context) {
        val prefs = context.dataStore.data.first()
        if (!wentSimpleAsClassic(prefs)) return
        context.dataStore.edit { if (wentSimpleAsClassic(it)) it[PlaylistStyleKey] = PlaylistStyle.SIMPLE.name }
    }

    // Classic picked by hand leaves nothing in the backup, so that one stays as it is
    internal fun wentSimpleAsClassic(prefs: Preferences): Boolean =
        prefs[PlaylistStyleKey] == PlaylistStyle.CLASSIC.name && Area.PAGES.name in backup(prefs)

    // what each simple part was before, a line each: HOME=LISTEN_NOW
    private fun backup(prefs: Preferences): MutableMap<String, String> =
        prefs[AppLookBackupKey].orEmpty().lines().filter { '=' in it }
            .associateTo(linkedMapOf()) { it.substringBefore('=') to it.substringAfter('=') }
}

/** the parts that are simple right now */
@Composable
fun rememberSimpleAreas(): Set<AppLook.Area> {
    val home by rememberPreference(HomeStyleKey, "")
    val player by rememberPreference(PlayerStyleKey, "")
    val pages by rememberPreference(PlaylistStyleKey, "")
    val bars by rememberPreference(SimpleBarsKey, false)
    val search by rememberPreference(SimpleSearchKey, false)
    val library by rememberPreference(SimpleLibraryKey, false)
    val effects by rememberPreference(SmoothModeKey, false)
    return buildSet {
        if (home == HomeStyle.SIMPLE.name) add(AppLook.Area.HOME)
        if (player == PlayerStyle.PLAIN.name) add(AppLook.Area.PLAYER)
        if (bars) add(AppLook.Area.BARS)
        if (search) add(AppLook.Area.SEARCH)
        if (library) add(AppLook.Area.LIBRARY)
        if (pages == PlaylistStyle.SIMPLE.name) add(AppLook.Area.PAGES)
        if (effects) add(AppLook.Area.EFFECTS)
    }
}
