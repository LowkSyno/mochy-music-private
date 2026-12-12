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
        /** the show's square cover, what the player and home show */
        val cover: String? = null,
        val durationMs: Long = 0,
        val positionMs: Long = 0,
        val played: Boolean = false,
        val touchedAt: Long = 0,
        /** when it last played, for continue listening */
        val lastPlayedAt: Long = 0,
        val chapters: List<Chapter> = emptyList(),
    ) {
        val inProgress: Boolean get() = !played && positionMs >= ContinueFromMs

        /** whole minutes left, at least 1 */
        val minutesLeft: Long get() = ((durationMs - positionMs) / 60_000).coerceAtLeast(1)

        /** 0..1 of the way through, 1 once played */
        val progress: Float
            get() = when {
                played -> 1f
                durationMs <= 0 -> 0f
                else -> (positionMs.toFloat() / durationMs).coerceIn(0f, 1f)
            }
    }

    /** a recent episode of a show you follow, as last checked */
    @Serializable
    data class Fresh(
        val id: String,
        val showId: String,
        val title: String,
        val thumbnail: String? = null,
        val durationSec: Int? = null,
        /** roughly when it came out, from youtube's "3d ago" */
        val publishedAt: Long = 0,
        val chapters: List<Chapter> = emptyList(),
    )

    @Serializable
    data class Data(
        val follows: List<PodcastShow> = emptyList(),
        val episodes: Map<String, Episode> = emptyMap(),
        val speed: Float = 1f,
        /** each followed show's newest few episodes */
        val fresh: Map<String, List<Fresh>> = emptyMap(),
        /** when each followed show was last checked */
        val checkedAt: Map<String, Long> = emptyMap(),
    )

    /** an episode this far in shows up in continue listening */
    const val ContinueFromMs = 15_000L
    /** an episode out this recently gets the NEW pill */
    const val NewForMs = 7L * 24 * 60 * 60 * 1000
    // a followed show is asked again after this long
    private const val CheckEveryMs = 3L * 60 * 60 * 1000
    private const val FreshPerShow = 5
    private const val DayMs = 24L * 60 * 60 * 1000

    /** how a sent episode's show is marked in the song's artist line, so a friend's app knows it's a podcast */
    const val SentMark = "🎙 "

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

    // an episode started at a chosen spot (a chapter) skips the resume jump once
    @Volatile
    private var exactStart: String? = null

    fun startExactly(id: String) {
        exactStart = id
    }

    internal fun consumeExactStart(id: String): Boolean {
        if (exactStart != id) return false
        exactStart = null
        return true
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
                    cover = show.thumbnail ?: old?.cover,
                    durationMs = e.durationSec?.let { it * 1000L }?.takeIf { it > 0 } ?: old?.durationMs ?: 0,
                    positionMs = old?.positionMs ?: 0,
                    played = old?.played ?: false,
                    touchedAt = old?.touchedAt ?: now,
                    lastPlayedAt = old?.lastPlayedAt ?: 0,
                    chapters = e.chapters.ifEmpty { old?.chapters.orEmpty() },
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

    /** an episode a friend sent, known only by its name and its show's */
    fun rememberSent(id: String, title: String, showTitle: String, art: String?) {
        if (isEpisode(id)) return
        state.update { data ->
            data.copy(
                episodes = trimmed(data.episodes + (id to Episode(
                    id = id, showTitle = showTitle, title = title, thumbnail = art, cover = art,
                    touchedAt = System.currentTimeMillis(),
                ))),
            )
        }
        save()
    }

    /** follows or unfollows; a page already loaded hands over its episodes so the shelf and home fill at once */
    fun toggleFollow(show: PodcastShow, latest: List<PodcastEpisode> = emptyList()) {
        val now = System.currentTimeMillis()
        state.update { data ->
            if (data.follows.any { it.id == show.id }) {
                data.copy(
                    follows = data.follows.filterNot { it.id == show.id },
                    fresh = data.fresh - show.id,
                    checkedAt = data.checkedAt - show.id,
                )
            } else {
                val fresh = freshOf(show, latest, now)
                data.copy(
                    follows = listOf(show) + data.follows,
                    fresh = if (fresh.isEmpty()) data.fresh else data.fresh + (show.id to fresh),
                    checkedAt = if (fresh.isEmpty()) data.checkedAt else data.checkedAt + (show.id to now),
                )
            }
        }
        save()
    }

    /** a followed show's page was just loaded: keeps its newest episodes without asking again */
    fun noteLatest(show: PodcastShow, latest: List<PodcastEpisode>) {
        if (!isFollowing(show.id) || latest.isEmpty()) return
        val now = System.currentTimeMillis()
        state.update { data ->
            data.copy(
                // the follow keeps its newest name and cover too
                follows = data.follows.map { if (it.id == show.id) show else it },
                fresh = data.fresh + (show.id to freshOf(show, latest, now)),
                checkedAt = data.checkedAt + (show.id to now),
            )
        }
        save()
    }

    private val refreshing = java.util.concurrent.atomic.AtomicBoolean(false)

    /** asks youtube for the newest episodes of every followed show not checked in a while, one show at a time */
    suspend fun refreshFollows(force: Boolean = false) {
        if (!refreshing.compareAndSet(false, true)) return
        try {
            val now = System.currentTimeMillis()
            val due = state.value.follows.filter { force || now - (state.value.checkedAt[it.id] ?: 0) > CheckEveryMs }
            for (show in due) {
                val page = PodcastApi.show(show.id).getOrNull() ?: continue
                noteLatest(page.show.copy(id = show.id), page.episodes)
                delay(400)
            }
        } finally {
            refreshing.set(false)
        }
    }

    private fun freshOf(show: PodcastShow, latest: List<PodcastEpisode>, now: Long): List<Fresh> =
        latest.take(FreshPerShow).mapIndexed { index, e ->
            Fresh(
                id = e.videoId,
                showId = show.id,
                title = e.title,
                thumbnail = e.thumbnail,
                durationSec = e.durationSec,
                // an age youtube didn't give counts as old (never NEW), kept in the page's order
                publishedAt = PodcastParse.ageDays(e.date)?.let { now - it * DayMs } ?: (now - (index + 1) * 30 * DayMs),
                chapters = e.chapters,
            )
        }

    /** half-heard episodes, the last one played first */
    fun continueListening(data: Data): List<Episode> =
        data.episodes.values.filter { it.inProgress }.sortedByDescending { it.lastPlayedAt.takeIf { at -> at > 0 } ?: it.touchedAt }

    /** the newest unplayed episodes across the shows you follow, newest first */
    fun newEpisodes(data: Data, perShow: Int = 2): List<Pair<PodcastShow, Fresh>> {
        val shows = data.follows.associateBy { it.id }
        return data.fresh.flatMap { (showId, list) ->
            val show = shows[showId] ?: return@flatMap emptyList()
            list.filter { data.episodes[it.id]?.let { e -> !e.played && !e.inProgress } ?: true }
                .take(perShow)
                .map { show to it }
        }.sortedByDescending { it.second.publishedAt }
    }

    fun isNew(fresh: Fresh, now: Long = System.currentTimeMillis()): Boolean = now - fresh.publishedAt <= NewForMs

    /** a followed show with an episode out this week that you haven't played */
    fun hasNew(data: Data, showId: String, now: Long = System.currentTimeMillis()): Boolean =
        data.fresh[showId].orEmpty().any { isNew(it, now) && data.episodes[it.id]?.played != true }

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
            lastPlayedAt = now,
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
