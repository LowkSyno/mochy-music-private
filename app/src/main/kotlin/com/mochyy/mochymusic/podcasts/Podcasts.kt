// what re:play remembers about podcasts: the shows you follow, how far you got in each episode, and your listening speed
// kept in its own small file next to the database, never in it, so podcasts stay out of stats, blends and wrapped

package com.mochyy.mochymusic.podcasts

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import timber.log.Timber
import java.io.File

object Podcasts {
    @Serializable
    data class Episode(
        val id: String,
        val showId: String? = null,
        val showTitle: String = "",
        val title: String = "",
        val thumbnail: String? = null,
        val durationMs: Long = 0,
        val positionMs: Long = 0,
        val played: Boolean = false,
        val touchedAt: Long = 0,
    ) {
        /** 0..1 of the way through, 1 once played */
        val progress: Float
            get() = when {
                played -> 1f
                durationMs <= 0 -> 0f
                else -> (positionMs.toFloat() / durationMs).coerceIn(0f, 1f)
            }
    }

    @Serializable
    data class Data(
        val follows: List<PodcastShow> = emptyList(),
        val episodes: Map<String, Episode> = emptyMap(),
        val speed: Float = 1f,
    )

    /** the speeds the pill steps through */
    val Speeds = listOf(1f, 1.25f, 1.5f, 2f)
    /** this far through counts as played, the outro and ads after it don't matter */
    const val PlayedAt = 0.95f
    // older than the newest this many episodes are forgotten, so the file never grows without end
    private const val KeepEpisodes = 800
    private const val SaveDelayMs = 700L

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = false }
    private val state = MutableStateFlow(Data())
    val data: StateFlow<Data> = state.asStateFlow()
    val speed: Flow<Float> = state.map { it.speed }.distinctUntilChanged()

    private val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var file: File? = null
    private var saveJob: Job? = null

    /** reads the saved file once, early, so the player knows its podcasts from the first song */
    @Synchronized
    fun init(context: Context) {
        if (file != null) return
        val f = File(context.applicationContext.filesDir, "podcasts.json")
        file = f
        runCatching { if (f.exists()) state.value = json.decodeFromString(Data.serializer(), f.readText()) }
            .onFailure { Timber.w(it, "podcasts file unreadable, starting fresh") }
    }

    fun isEpisode(id: String?): Boolean = id != null && state.value.episodes.containsKey(id)

    fun episode(id: String?): Episode? = id?.let { state.value.episodes[it] }

    fun isFollowing(showId: String): Boolean = state.value.follows.any { it.id == showId }

    /** marks these as podcast episodes before they play, keeping whatever progress they already had */
    fun remember(show: PodcastShow, episodes: List<PodcastEpisode>) {
        if (episodes.isEmpty()) return
        val now = System.currentTimeMillis()
        state.update { data ->
            val merged = data.episodes.toMutableMap()
            episodes.forEach { e ->
                val old = merged[e.videoId]
                merged[e.videoId] = Episode(
                    id = e.videoId,
                    showId = show.id,
                    showTitle = show.title,
                    title = e.title,
                    thumbnail = e.thumbnail ?: old?.thumbnail,
                    durationMs = e.durationSec?.let { it * 1000L }?.takeIf { it > 0 } ?: old?.durationMs ?: 0,
                    positionMs = old?.positionMs ?: 0,
                    played = old?.played ?: false,
                    touchedAt = old?.touchedAt ?: now,
                )
            }
            data.copy(episodes = trimmed(merged))
        }
        save()
    }

    /** where the player is in an episode, a duration of 0 keeps the one already known */
    fun savePosition(id: String, positionMs: Long, durationMs: Long) {
        var changed = false
        state.update { data ->
            val old = data.episodes[id] ?: return@update data
            val next = withProgress(old, positionMs, durationMs, System.currentTimeMillis())
            if (next == old) return@update data
            changed = true
            data.copy(episodes = data.episodes + (id to next))
        }
        if (changed) save()
    }

    fun setPlayed(id: String, played: Boolean) {
        state.update { data ->
            val old = data.episodes[id] ?: return@update data
            data.copy(
                episodes = data.episodes + (id to old.copy(
                    played = played,
                    positionMs = if (played) old.positionMs else 0,
                    touchedAt = System.currentTimeMillis(),
                )),
            )
        }
        save()
    }

    fun toggleFollow(show: PodcastShow) {
        state.update { data ->
            if (data.follows.any { it.id == show.id }) data.copy(follows = data.follows.filterNot { it.id == show.id })
            else data.copy(follows = listOf(show) + data.follows)
        }
        save()
    }

    fun setSpeed(value: Float) {
        state.update { it.copy(speed = value.coerceIn(0.5f, 3f)) }
        save()
    }

    /** the next speed after this one on the pill, back to 1× after the last */
    fun nextSpeed(current: Float): Float {
        val at = Speeds.indexOfFirst { kotlin.math.abs(it - current) < 0.01f }
        return Speeds[(at + 1).mod(Speeds.size)]
    }

    internal fun withProgress(old: Episode, positionMs: Long, durationMs: Long, now: Long): Episode {
        val duration = durationMs.takeIf { it > 0 } ?: old.durationMs
        val position = positionMs.coerceAtLeast(0)
        val done = duration > 0 && position >= duration * PlayedAt
        // a second here or there isn't worth a write
        if (!done && duration == old.durationMs && kotlin.math.abs(position - old.positionMs) < 1_000) return old
        return old.copy(
            durationMs = duration,
            positionMs = position,
            played = old.played || done,
            touchedAt = now,
        )
    }

    private fun trimmed(map: Map<String, Episode>): Map<String, Episode> =
        if (map.size <= KeepEpisodes) map
        else map.values.sortedByDescending { it.touchedAt }.take(KeepEpisodes).associateBy { it.id }

    // one write a moment after the last change, not one per tick
    @Synchronized
    private fun save() {
        val target = file ?: return
        saveJob?.cancel()
        saveJob = io.launch {
            delay(SaveDelayMs)
            runCatching {
                val tmp = File(target.parentFile, target.name + ".tmp")
                tmp.writeText(json.encodeToString(Data.serializer(), state.value))
                if (!tmp.renameTo(target)) {
                    target.writeText(tmp.readText())
                    tmp.delete()
                }
            }.onFailure { Timber.w(it, "podcasts file not saved") }
        }
    }
}
