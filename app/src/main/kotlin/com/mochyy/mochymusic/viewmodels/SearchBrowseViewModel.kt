// what search shows before anything is typed: past searches with a picture, what's hot, your artists, the charts and a random playlist

package com.mochyy.mochymusic.viewmodels

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.constants.HideExplicitKey
import com.mochyy.mochymusic.constants.HideVideoSongsKey
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.db.entities.SearchHistory
import com.mochyy.mochymusic.module.catalog.ChartsPage
import com.mochyy.mochymusic.module.catalog.MoodAndGenres
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.filterExplicit
import com.mochyy.mochymusic.module.catalog.filterVideoSongs
import com.mochyy.mochymusic.ui.screens.search.RecentSearches
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

/** a past search, with a cover when it was somebody or something you opened */
data class PastSearch(val entry: SearchHistory, val cover: String?)

@HiltViewModel
class SearchBrowseViewModel
@Inject
constructor(
    @ApplicationContext private val context: Context,
    private val database: MusicDatabase,
) : ViewModel() {
    private val cache by lazy { HomeFeedCache(context) }

    /** home's own what's hot, as it last found it; search never goes looking by itself */
    val hot = MutableStateFlow<HotShelf?>(null)
    val surprising = MutableStateFlow(false)

    /** the biggest chart there is today, opened by the charts tile */
    val chart = MutableStateFlow<PlaylistItem?>(null)
    private var askedChart = false

    val past = combine(database.searchHistory(), RecentSearches.items(context), hot) { history, opened, shelf ->
        val faces = HashMap<String, String>()
        shelf?.stars.orEmpty().forEach { star -> star.artist.thumbnail?.let { faces[star.artist.title.lowercase()] = it } }
        // the newest thing opened under a name wins
        opened.orEmpty().asReversed().forEach { item -> item.thumbnailUrl?.let { faces[item.title.lowercase()] = it } }
        history.distinctBy { it.query }.take(8).map { PastSearch(it, faces[it.query.trim().lowercase()]) }
    }.flowOn(Dispatchers.IO).stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    /** each time search is opened: home may have found something newer */
    fun refresh() {
        viewModelScope.launch(Dispatchers.IO) {
            cache.loadHot()?.let { hot.value = it }
            if (!askedChart && CatalogBackend.isAvailable.value) {
                askedChart = true
                loadChart()
            }
        }
    }

    private suspend fun loadChart(): PlaylistItem? {
        val sections = CatalogBackend.getChartsPage().getOrNull()?.sections.orEmpty()
            .sortedByDescending { it.chartType == ChartsPage.ChartType.TOP }
        val found = sections.flatMap { it.items }.filterIsInstance<PlaylistItem>().firstOrNull()
        if (found == null) askedChart = false else chart.value = found
        return found
    }

    fun openChart(open: (PlaylistItem) -> Unit, failed: () -> Unit) {
        chart.value?.let(open) ?: viewModelScope.launch {
            val found = withContext(Dispatchers.IO) { loadChart() }
            if (found != null) open(found) else failed()
        }
    }

    fun forget(past: PastSearch) {
        database.query { delete(past.entry) }
    }

    fun forgetAll() {
        database.query { clearSearchHistory() }
    }

    /** a playlist out of any mood, shuffled: [found] gets its name, its songs and the mood */
    fun surprise(moods: List<MoodAndGenres>, found: (String, List<SongItem>, String) -> Unit, nothing: () -> Unit) {
        if (surprising.value) return
        surprising.value = true
        viewModelScope.launch {
            try {
                val hideExplicit = context.dataStore.get(HideExplicitKey, false)
                val hideVideos = context.dataStore.get(HideVideoSongsKey, false)
                val tiles = moods.flatMap { it.items }.filterNot { it.endpoint.browseId.startsWith(SERVICE_CATEGORY_PREFIX) }.shuffled()
                for (tile in tiles.take(3)) {
                    val lists = withContext(Dispatchers.IO) { CatalogBackend.browse(tile.endpoint.browseId, tile.endpoint.params) }
                        .getOrNull()?.items.orEmpty().flatMap { it.items }.filterIsInstance<PlaylistItem>()
                    val list = lists.randomOrNull() ?: continue
                    val songs = withContext(Dispatchers.IO) { CatalogBackend.playlist(list.id) }.getOrNull()?.songs.orEmpty()
                        .filterExplicit(hideExplicit).filterVideoSongs(hideVideos)
                    if (songs.size < 5) continue
                    found(list.title, songs.shuffled(), tile.title)
                    return@launch
                }
                nothing()
            } finally {
                surprising.value = false
            }
        }
    }
}
