// SmoothMode.kt

package com.mochyy.mochymusic.ui.utils

import android.content.Context
import androidx.datastore.preferences.core.MutablePreferences
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import com.mochyy.mochymusic.constants.BlurQuality
import com.mochyy.mochymusic.constants.BlurQualityKey
import com.mochyy.mochymusic.constants.ElementBlurKey
import com.mochyy.mochymusic.constants.EnableProgressiveBlurKey
import com.mochyy.mochymusic.constants.HeroMotionKey
import com.mochyy.mochymusic.constants.ImmersiveCoverMotionKey
import com.mochyy.mochymusic.constants.ImmersiveMotionMediaKey
import com.mochyy.mochymusic.constants.ImmersiveRealGlassKey
import com.mochyy.mochymusic.constants.LiquidChromeKey
import com.mochyy.mochymusic.constants.SmoothModeBackupKey
import com.mochyy.mochymusic.constants.SmoothModeCheckedKey
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.ui.component.StrongDevice
import com.mochyy.mochymusic.utils.dataStore
import kotlinx.coroutines.flow.first
import org.json.JSONObject

/**
 * Smooth mode: one switch that turns the costly looks down so a mid or older phone keeps up.
 * It changes the real settings (so each one can still be flipped by hand), keeps what they were,
 * and puts them back when it's turned off.
 */
object SmoothMode {
    // each heavy look and the value it takes in smooth mode
    private val boolLite: List<Pair<Preferences.Key<Boolean>, Boolean>> = listOf(
        Pair(LiquidChromeKey, false), // the lens shader on the nav bar and mini player
        Pair(ImmersiveRealGlassKey, false), // live glass in the immersive player
        Pair(EnableProgressiveBlurKey, false), // stacked blur bands become one flat pane
        Pair(ElementBlurKey, false), // a blur per lyric line and per page wipe
        Pair(ImmersiveMotionMediaKey, false),
        Pair(ImmersiveCoverMotionKey, false),
        Pair(HeroMotionKey, false),
        Pair(com.mochyy.mochymusic.constants.AmbientLightKey, false), // a blended glow over every page
    )

    /** turns smooth mode on or off, keeping or putting back what the looks were */
    suspend fun set(context: Context, on: Boolean) {
        context.dataStore.edit { prefs -> apply(prefs, on) }
    }

    internal fun apply(prefs: MutablePreferences, on: Boolean) {
        val wasOn = prefs[SmoothModeKey] == true
        if (on == wasOn) return
        if (on) {
            // what each look was, absent ones left out so turning off goes back to the default
            val backup = JSONObject()
            boolLite.forEach { (key, _) -> prefs[key]?.let { backup.put(key.name, it) } }
            prefs[BlurQualityKey]?.let { backup.put(BlurQualityKey.name, it) }
            prefs[SmoothModeBackupKey] = backup.toString()
            boolLite.forEach { (key, lite) -> prefs[key] = lite }
            prefs[BlurQualityKey] = BlurQuality.LOW.name
        } else {
            val backup = runCatching { JSONObject(prefs[SmoothModeBackupKey] ?: "{}") }.getOrDefault(JSONObject())
            boolLite.forEach { (key, _) ->
                if (backup.has(key.name)) prefs[key] = backup.optBoolean(key.name) else prefs.remove(key)
            }
            if (backup.has(BlurQualityKey.name)) prefs[BlurQualityKey] = backup.optString(BlurQualityKey.name) else prefs.remove(BlurQualityKey)
            prefs.remove(SmoothModeBackupKey)
        }
        prefs[SmoothModeKey] = on
    }

    /** on the first start, a phone that isn't flagship-class starts in smooth mode. Returns true when it was just turned on */
    suspend fun autoApplyOnce(context: Context): Boolean {
        if (context.dataStore.data.first()[SmoothModeCheckedKey] == true) return false
        var turnedOn = false
        context.dataStore.edit { prefs ->
            if (prefs[SmoothModeCheckedKey] == true) return@edit
            prefs[SmoothModeCheckedKey] = true
            if (!StrongDevice && prefs[SmoothModeKey] != true) {
                apply(prefs, on = true)
                turnedOn = true
            }
        }
        return turnedOn
    }
}
