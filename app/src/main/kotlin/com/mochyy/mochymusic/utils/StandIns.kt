// when youtube won't serve an upload (blocked in your country, taken down, members only) another upload of the same song by the same artist plays in its place, and is remembered so next time it starts straight away

package com.mochyy.mochymusic.utils

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.backend.NoPackAnswerException
import com.mochyy.mochymusic.module.catalog.BackendAudioStream
import kotlinx.coroutines.CancellationException
import timber.log.Timber
import java.io.IOException

object StandIns {
    enum class Refusal { Country, Gone, BotCheck, NoAnswer, Other }

    data class Wanted(val title: String, val artists: String, val seconds: Int)

    data class Played(val stream: BackendAudioStream, val videoId: String, val refusal: Refusal? = null, val throughProxy: Boolean = false)

    /** no upload of this song plays where the listener is */
    class BlockedHereException(cause: Throwable) : IOException("Blocked in your country", cause)

    private const val Kept = 500
    private const val Tries = 3
    private const val DayMs = 86_400_000L

    private var prefs: SharedPreferences? = null

    @Volatile private var quietUntil = 0L
    @Volatile private var freshGuestAt = 0L

    fun init(context: Context) {
        prefs = context.getSharedPreferences("stand_ins", Context.MODE_PRIVATE)
    }

    /** the upload that plays in place of [videoId], when one is known */
    fun of(videoId: String): String? {
        val (other, until) = prefs?.getString(videoId, null)?.split('|')?.takeIf { it.size == 2 } ?: return null
        return other.takeIf { (until.toLongOrNull() ?: 0L) > System.currentTimeMillis() }
    }

    private fun remember(videoId: String, other: String, days: Int) {
        val all = prefs ?: return
        all.edit {
            // the ones that run out first make room
            val extra = all.all.size - Kept
            if (extra >= 0) all.all.entries.sortedBy { (it.value as? String)?.substringAfter('|')?.toLongOrNull() ?: 0L }.take(extra + 20).forEach { remove(it.key) }
            putString(videoId, "$other|${System.currentTimeMillis() + days * DayMs}")
        }
    }

    private fun forget(videoId: String) {
        prefs?.edit { remove(videoId) }
    }

    fun refusalOf(error: Throwable): Refusal {
        val chain = generateSequence(error) { it.cause }.take(6).toList()
        val said = chain.mapNotNull { it.message }.joinToString(" ").lowercase()
        return when {
            chain.any { it is BlockedHereException } || CountryWords.any { it in said } -> Refusal.Country
            "bot" in said && "sign in" in said -> Refusal.BotCheck
            GoneWords.any { it in said } -> Refusal.Gone
            chain.any { it is NoPackAnswerException } -> Refusal.NoAnswer
            else -> Refusal.Other
        }
    }

    /**
     * Plays [videoId] with [ask], and when youtube turns it down goes looking for the same song elsewhere.
     * [borrowProxy] switches your own proxy on for this one song, false when there is none to use.
     */
    suspend fun play(
        videoId: String,
        wanted: suspend () -> Wanted?,
        borrowProxy: () -> Boolean = { false },
        ask: suspend (String) -> Result<BackendAudioStream>,
    ): Result<Played> {
        of(videoId)?.let { known ->
            ask(known).onSuccess { return Result.success(Played(it, known, Refusal.Country)) }
                .onFailure { if (refusalOf(it) in setOf(Refusal.Country, Refusal.Gone)) forget(videoId) }
        }
        var error = ask(videoId).fold({ return Result.success(Played(it, videoId)) }, { it })
        if (error is CancellationException) throw error
        var why = refusalOf(error)

        // youtube doubts this phone's guest session, so it gets a new one before anyone is asked to sign in
        if (why == Refusal.BotCheck && CatalogBackend.cookie == null && System.currentTimeMillis() - freshGuestAt > 5 * 60_000L) {
            freshGuestAt = System.currentTimeMillis()
            CatalogBackend.clearGuestSession()
            CatalogBackend.refreshVisitorData()
            error = ask(videoId).fold({ return Result.success(Played(it, videoId)) }, { it })
            why = refusalOf(error)
        }
        if (why == Refusal.Other || why == Refusal.BotCheck) return Result.failure(error)
        // nothing at all is coming back right now, so asking about every song three more times would only make it slower
        if (why == Refusal.NoAnswer && System.currentTimeMillis() < quietUntil) return Result.failure(error)

        val song = wanted()
        val others = if (song == null) emptyList() else runCatching {
            SongVersions.otherUploads(videoId, song.title, song.artists, song.seconds)
                // a longer copy, like a video with an intro, still beats silence
                .ifEmpty { SongVersions.otherUploads(videoId, song.title, song.artists, song.seconds, slackSeconds = 60) }
        }.getOrDefault(emptyList())
        for (other in others.take(Tries)) {
            val stream = ask(other.id).getOrNull() ?: continue
            Timber.tag("StandIns").i("%s is refused (%s), playing %s", videoId, why, other.id)
            remember(videoId, other.id, if (why == Refusal.NoAnswer) 1 else 30)
            return Result.success(Played(stream, other.id, why))
        }
        if (why == Refusal.NoAnswer && others.isNotEmpty()) quietUntil = System.currentTimeMillis() + 120_000L

        if (why == Refusal.Country) {
            if (borrowProxy()) {
                CatalogBackend.forceRefreshStream(videoId)
                ask(videoId).onSuccess { return Result.success(Played(it, videoId, why, throughProxy = true)) }
            }
            return Result.failure(BlockedHereException(error))
        }
        return Result.failure(error)
    }

    private val CountryWords = listOf(
        "country", "your region", "not available in your", "isn't available in your", "not made this video available", "geo-restrict", "georestrict", "blocked it in",
    )
    private val GoneWords = listOf(
        "video unavailable", "video is unavailable", "video is not available", "video isn't available", "no longer available", "has been removed",
        "been terminated", "private video", "video is private", "copyright", "premium", "confirm your age", "age-restricted", "inappropriate for some",
    )
}
