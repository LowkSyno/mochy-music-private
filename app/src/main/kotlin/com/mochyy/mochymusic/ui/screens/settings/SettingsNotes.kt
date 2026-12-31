// SettingsNotes.kt
// what every setting does in one plain sentence, looked up by the same key search uses, so the row on its page and
// the search result always say the same thing
package com.mochyy.mochymusic.ui.screens.settings

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.component.SettingsItem

internal val SettingsNotes: Map<String, Int> = mapOf(
    "App style" to R.string.settings_note_app_style,
    "Customisation" to R.string.settings_note_themes,
    "Now playing" to R.string.settings_note_player,
    "Lock screen" to R.string.settings_note_lock,
    "Load the whole song" to R.string.playback_whole_song_note,
    "Audio Quality" to R.string.settings_note_quality,
    "Audio Lab" to R.string.settings_note_effects,
    "Playback" to R.string.settings_note_playback,
    "Import & sync" to R.string.settings_note_import,
    "Integrations" to R.string.settings_note_accounts,
    "Storage" to R.string.settings_note_storage,
    "Device integration" to R.string.settings_note_devices,
    "App behaviour" to R.string.settings_note_general,
    "Proxy" to R.string.settings_note_proxy,
    "Security & privacy" to R.string.settings_note_security,
    "App Manager" to R.string.settings_note_sources,
    "Modules" to R.string.settings_note_modules,
    "Module store" to R.string.settings_note_module_store,
    "Experimental" to R.string.settings_note_experimental,
    "Larp mode" to R.string.settings_note_larp,
    "App language" to R.string.settings_note_language,
    "Haptic sensitivity" to R.string.settings_note_haptic_strength,
    "Disable App Updates notice" to R.string.settings_note_updates,
    "Offline mode" to R.string.settings_note_offline,
    "Data saver" to R.string.settings_note_data_saver,
    "Data saver only on mobile data" to R.string.settings_note_data_saver_mobile,
    "Albums from liked songs" to R.string.settings_note_liked_albums,
    "Pause search history" to R.string.settings_note_searches,
    "Count plays on YouTube views" to R.string.settings_note_yt_plays,
    "Artists you marked as AI" to R.string.settings_note_ai_artists,
    "Override lyrics sorting" to R.string.settings_note_lyrics_sources,
    "Keep playing even when closed" to R.string.settings_note_keep_playing,
    "Play alongside other apps" to R.string.settings_note_mix,
    "Resume on Bluetooth connection" to R.string.settings_note_bluetooth,
    "Pause when muted" to R.string.settings_note_muted,
    "Save Player's last state" to R.string.settings_note_last_state,
    "Keep shuffle on" to R.string.settings_note_shuffle,
    "Skip Silence" to R.string.settings_note_silence,
    "Up next from" to R.string.settings_note_up_next,
    "Don't skip on failure" to R.string.settings_note_skip_failed,
    "Transition crossfade" to R.string.settings_note_transition,
    "Audio Pass output usb dac" to R.string.settings_note_audio_pass,
    "Audio format badge" to R.string.settings_note_format_badge,
    "Show sample rate" to R.string.settings_note_sample_rate,
    "Lyrics font" to R.string.settings_note_lyrics_font,
    "Translations from YouTube" to R.string.settings_note_yt_translations,
    "Sync lyrics to music videos" to R.string.settings_note_lyrics_video,
    "Romanisation as the main line" to R.string.settings_note_romanised,
    "High quality bloom" to R.string.settings_note_bloom,
    "Tinted lyrics" to R.string.settings_note_tinted,
    "Floating lyrics overlay bubble" to R.string.settings_note_floating,
    "Lyrics in the notification" to R.string.settings_note_notification,
    "Lyrics on the island" to R.string.settings_note_island,
    "Show island lines early" to R.string.settings_note_island_lead,
    "Always enable Youtube background" to R.string.settings_note_video_all,
    "Timestamp matching" to R.string.settings_note_video_time,
    "Disable auto-playing YouTube video" to R.string.settings_note_video_auto,
    "Enable animated canvas" to R.string.settings_note_canvas,
    "Canvas order" to R.string.settings_note_canvas_order,
    "Canvas on Wi-Fi only" to R.string.settings_note_canvas_wifi,
    "Sharpest animated covers" to R.string.settings_note_canvas_best,
    "Keep animated covers" to R.string.settings_note_canvas_keep,
    "Use only studio version" to R.string.settings_note_studio,
    "Play low quality first to replace loading lossless file" to R.string.settings_note_fast_start,
    "Provider wait" to R.string.settings_note_provider_wait,
    "Passcode lock" to R.string.security_passcode_lock_desc,
    "Hide from screenshots" to R.string.disable_screenshot_desc,
    "Block audio recording" to R.string.security_block_audio_desc,
    "Allow HTTP" to R.string.settings_note_http,
    "Local network & Tailscale" to R.string.settings_note_lan,
    "Unlock landscape" to R.string.settings_note_landscape,
    "Crossmix test tools" to R.string.settings_note_crossmix_tools,
    "Show where songs play from" to R.string.settings_note_source_banner,
    "Stream backend" to R.string.settings_note_backend,
    "Force playback" to R.string.settings_note_force_playback,
    "Pretend to be a fork" to R.string.settings_note_fork,
    "Force 1500 px YouTube blur" to R.string.settings_note_yt_blur,
    "Force show monthly recap" to R.string.settings_note_recap,
    "Rewarp" to R.string.settings_note_rewrap,
    "Big disc cover styles" to R.string.settings_note_big_disc,
    "Music haptics" to R.string.settings_note_music_haptics,
    "Cipher" to R.string.settings_note_cipher,
    "Playback diagnostics" to R.string.settings_note_diagnostics,
    "Repeat initial setup" to R.string.settings_note_setup,
    "Lyrics animation style" to R.string.settings_note_lyrics_animation,
    "Hide Top Bar status bar player" to R.string.settings_note_top_bar,
    "Hide Bottom Bar navigation bar player" to R.string.settings_note_bottom_bar,
)

@StringRes
internal fun settingNote(key: String?): Int? = key?.let(SettingsNotes::get)

/** the rows with their sentence filled in; one that already explains itself keeps its own */
@Composable
internal fun List<SettingsItem>.explained(): List<SettingsItem> = map { item ->
    val note = if (item.note == null) settingNote(item.highlightKey) else null
    if (note == null) item else item.copy(note = stringResource(note))
}
