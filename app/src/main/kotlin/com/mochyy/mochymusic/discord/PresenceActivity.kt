// PresenceActivity.kt

package com.mochyy.mochymusic.discord

import android.net.Uri
import com.mochyy.mochymusic.core.updater.GithubRepoUrl
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import kotlin.math.abs

// one discord status worked out from the song and the user's settings, the discord page draws its preview from this same object so what the user sees there is what their friends see
data class PresenceActivity(
    val kind: PresenceKind,
    val name: String,
    val details: String?,
    /** where tapping the song name goes */
    val detailsUrl: String?,
    val state: String?,
    val largeImage: PresencePicture?,
    val largeText: String?,
    val smallImage: PresencePicture?,
    val smallText: String?,
    val startMs: Long?,
    val endMs: Long?,
    val buttons: List<Link>,
    /** beside the user's name in member and friend lists: the state line rather than the activity's name */
    val stateBesideName: Boolean = false,
) {
    data class Link(val label: String, val url: String)

    // whether sending this instead of the other would change anythign people can see, the times drift a little with every read of the player so only a jump like a seek counts
    fun looksLike(other: PresenceActivity?): Boolean {
        if (other == null) return false
        fun near(a: Long?, b: Long?) = (a == null && b == null) || (a != null && b != null && abs(a - b) < TimeSlackMs)
        return copy(startMs = null, endMs = null) == other.copy(startMs = null, endMs = null) &&
            near(startMs, other.startMs) && near(endMs, other.endMs)
    }

    /** The activity as Discord's gateway takes it, with the pictures already handed to Discord. */
    fun toJson(applicationId: String, largeAsset: String?, smallAsset: String?): JsonObject = buildJsonObject {
        put("name", name)
        put("type", kind.discordType)
        put("application_id", applicationId)
        details?.let { put("details", it) }
        detailsUrl?.let { put("details_url", it) }
        state?.let { put("state", it) }
        if (stateBesideName && state != null) put("status_display_type", DisplayState)
        if (startMs != null) {
            putJsonObject("timestamps") {
                put("start", startMs)
                endMs?.let { put("end", it) }
            }
        }
        // Discord only shows the small picture next to a big one
        if (largeAsset != null) {
            putJsonObject("assets") {
                put("large_image", largeAsset)
                largeText?.let { put("large_text", it) }
                if (smallAsset != null) {
                    put("small_image", smallAsset)
                    smallText?.let { put("small_text", it) }
                }
            }
        }
        if (buttons.isNotEmpty()) {
            put("buttons", buildJsonArray { buttons.forEach { add(JsonPrimitive(it.label)) } })
            putJsonObject("metadata") {
                put("button_urls", buildJsonArray { buttons.forEach { add(JsonPrimitive(it.url)) } })
            }
        }
    }

    companion object {
        private const val TimeSlackMs = 2_500L

        /** Discord's status display type for "show the state" */
        private const val DisplayState = 1

        fun build(track: NowPlaying, settings: PresenceSettings, nowMs: Long): PresenceActivity {
            val (start, end) = timesOf(track, settings.kind, nowMs)
            // each line of words leaves a little early, the time it takes to reach other people
            val wordsAt = nowMs + LiveLyrics.LeadMs
            fun text(template: String, maxLength: Int = 128) = PresenceText.line(template, track, maxLength, wordsAt)
            // a song without timed lyrics keeps its usual lines
            val spot = if (track.hasLiveLyrics) settings.lyricsSpot else LyricsSpot.OFF
            val sung = if (spot == LyricsSpot.OFF) null else text(PresenceText.Lyric)
            val usualState = text(settings.state)
            val usualLarge = text(settings.largeText)
            return PresenceActivity(
                kind = settings.kind,
                // the name is the one line Discord insists on
                name = text(settings.name) ?: PresenceText.AppName,
                details = text(settings.details),
                detailsUrl = PresenceButtonTarget.YOUTUBE_MUSIC.linkFor(track).takeIf { track.isYouTube },
                state = if (spot == LyricsSpot.UNDER_NAME) sung else usualState,
                largeImage = PresenceImages.pick(settings.largeImage, track, nowMs, settings.spin, settings.largeCustomImage, settings.canvasFps, settings.canvasSize) ?: PresencePicture.Logo,
                largeText = when (spot) {
                    LyricsSpot.OFF -> usualLarge
                    LyricsSpot.OWN_LINE -> sung
                    // the words took the artist's line, so the artist moves down when there's room
                    LyricsSpot.UNDER_NAME -> usualLarge ?: usualState
                },
                smallImage = PresenceImages.pick(settings.smallImage, track, nowMs, settings.spin, settings.smallCustomImage, settings.canvasFps, settings.canvasSize),
                smallText = text(settings.smallText),
                startMs = start,
                endMs = end,
                buttons = listOf(settings.button1, settings.button2).mapNotNull { button ->
                    text(button.text, maxLength = 32)
                        ?.let { Link(label = it, url = button.target.linkFor(track)) }
                },
                stateBesideName = spot == LyricsSpot.UNDER_NAME,
            )
        }

        // listening gets a bar from start to end and playing counts up like a game, a paused song gets neither or discord would carry on moving the bar
        private fun timesOf(track: NowPlaying, kind: PresenceKind, nowMs: Long): Pair<Long?, Long?> {
            if (!track.isPlaying || track.durationMs <= 0) return null to null
            val speed = track.speed.coerceAtLeast(0.1f)
            val start = nowMs - (track.positionAt(nowMs) / speed).toLong()
            val end = start + (track.durationMs / speed).toLong()
            return start to end.takeIf { kind == PresenceKind.LISTENING }
        }
    }
}

/** The page a button opens for [track]: the song itself where Mochy knows it, a search otherwise. */
fun PresenceButtonTarget.linkFor(track: NowPlaying): String {
    val query = Uri.encode("${track.title} ${track.artist}".trim())
    return when (this) {
        PresenceButtonTarget.YOUTUBE_MUSIC ->
            if (track.isYouTube) "https://music.youtube.com/watch?v=${track.mediaId}"
            else "https://music.youtube.com/search?q=$query"
        PresenceButtonTarget.SPOTIFY -> "https://open.spotify.com/search/$query"
        PresenceButtonTarget.APPLE_MUSIC -> "https://music.apple.com/search?term=$query"
        PresenceButtonTarget.TIDAL -> "https://listen.tidal.com/search?q=$query"
        PresenceButtonTarget.MOCHY -> GithubRepoUrl
    }
}
