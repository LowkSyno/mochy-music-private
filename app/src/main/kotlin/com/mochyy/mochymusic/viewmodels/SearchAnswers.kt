// keeps the last few searches for some minutes, so typing back to one or opening its results doesn't ask youtube the same thing twice

package com.mochyy.mochymusic.viewmodels

import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.module.catalog.SearchSuggestions
import com.mochyy.mochymusic.module.catalog.SearchSummaryPage
import com.mochyy.mochymusic.module.catalog.SongItem
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** the newest [most] answers, each good for [goodForMs] */
internal class KeptAnswers<T : Any>(
    private val most: Int = 30,
    private val goodForMs: Long = 10 * 60_000L,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private class Kept<T>(val answer: T, val at: Long)
    private val all = LinkedHashMap<String, Kept<T>>()

    @Synchronized
    operator fun get(key: String): T? {
        val kept = all[key] ?: return null
        if (now() - kept.at < goodForMs) return kept.answer
        all.remove(key)
        return null
    }

    @Synchronized
    fun put(key: String, answer: T) {
        all.remove(key)
        all[key] = Kept(answer, now())
        while (all.size > most) all.remove(all.keys.first())
    }

    /** takes [answer] out, unless a newer one is there by now */
    @Synchronized
    fun drop(key: String, answer: T) {
        if (all[key]?.answer === answer) all.remove(key)
    }
}

internal object SearchAnswers {
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private val suggested = KeptAnswers<SearchSuggestions>()
    private val songs = KeptAnswers<List<SongItem>>()
    private val pages = KeptAnswers<Deferred<Result<SearchSummaryPage>>>(most = 12)

    // another catalog or account answers differently
    private fun key(query: String) = "${CatalogBackend.activeProviderName.value}|${CatalogBackend.cookie.hashCode()}|${query.trim().lowercase()}"

    suspend fun suggestions(query: String, ask: suspend () -> SearchSuggestions?): SearchSuggestions? =
        suggested[key(query)] ?: ask()?.also { suggested.put(key(query), it) }

    suspend fun songs(query: String, ask: suspend () -> List<SongItem>?): List<SongItem>? =
        songs[key(query)] ?: ask()?.takeIf { it.isNotEmpty() }?.also { songs.put(key(query), it) }

    /** the full results of a search; one that's on its way already is waited for instead of asked again */
    suspend fun page(query: String): Result<SearchSummaryPage> {
        val asked = load(query)
        return asked.await().onFailure { pages.drop(key(query), asked) }
    }

    /** fetches the full results ahead */
    fun warmPage(query: String) {
        val asked = load(query)
        scope.launch { asked.await().onFailure { pages.drop(key(query), asked) } }
    }

    @Synchronized
    private fun load(query: String): Deferred<Result<SearchSummaryPage>> =
        pages[key(query)] ?: scope.async {
            CatalogBackend.searchSummary(query).takeIf { it.isSuccess || com.mochyy.mochymusic.utils.OfflineMode.isOn }
                // one quiet retry, a dropped answer on mobile data is the usual cause
                ?: run { delay(400); CatalogBackend.searchSummary(query) }
        }.also { pages.put(key(query), it) }
}
