// OnlineSearchSuggestionViewModel.kt

package com.mochyy.mochymusic.viewmodels

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.module.catalog.CatalogItem
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.module.catalog.filterExplicit
import com.mochyy.mochymusic.module.catalog.filterVideoSongs
import com.mochyy.mochymusic.module.catalog.MediaUrlParser
import com.mochyy.mochymusic.constants.HideExplicitKey
import com.mochyy.mochymusic.constants.HideVideoSongsKey
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.db.entities.SearchHistory
import com.mochyy.mochymusic.importer.ImportMatches
import com.mochyy.mochymusic.importer.ImportSource
import com.mochyy.mochymusic.importer.TrackMatcher
import com.mochyy.mochymusic.module.ServiceIds
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class OnlineSearchSuggestionViewModel
@Inject
constructor(
    @ApplicationContext val context: Context,
    database: MusicDatabase,
) : ViewModel() {
    val query = MutableStateFlow("")
    private val _viewState = MutableStateFlow(SearchSuggestionViewState())
    val viewState = _viewState.asStateFlow()

    init {
        viewModelScope.launch {
            query
                .flatMapLatest { query ->
                    if (query.isEmpty()) {
                        // If Home hasn't populated the user recommendation cache yet, lazily warm it from the active pack
                        if (UserRecommendationsCache.songs.value.isEmpty() &&
                            !com.mochyy.mochymusic.utils.OfflineMode.isOn &&
                            CatalogBackend.isAvailable.value
                        ) {
                            viewModelScope.launch(Dispatchers.IO) {
                                val hideExplicit = context.dataStore.get(HideExplicitKey, false)
                                val hideVideoSongs = context.dataStore.get(HideVideoSongsKey, false)
                                val homeSongs = CatalogBackend.home().getOrNull()?.sections
                                    ?.filterNot { it.isSpeedDial }
                                    ?.flatMap { it.items.filterIsInstance<SongItem>() }
                                    ?.distinctBy { it.id }
                                    ?.filterExplicit(hideExplicit)
                                    ?.filterVideoSongs(hideVideoSongs)
                                    ?.take(12)
                                    .orEmpty()
                                if (homeSongs.isNotEmpty() && UserRecommendationsCache.songs.value.isEmpty()) {
                                    UserRecommendationsCache.songs.value = homeSongs
                                }
                            }
                        }
                        combine(
                            database.searchHistory(),
                            UserRecommendationsCache.songs,
                        ) { history, userRecs ->
                            SearchSuggestionViewState(
                                history = history,
                                recommendedSongs = userRecs.take(8),
                                isLoading = false,
                            )
                        }
                    } else {
                        val activeService = if (!com.mochyy.mochymusic.utils.OfflineMode.isOn) {
                            ServiceHomeProvider.activeSearchModule()
                        } else null

                        if (activeService != null) {
                            // Active service module (Spotify, Apple Music, etc.) directly powers live search suggestions
                            delay(180)
                            val searchRes = withContext(Dispatchers.IO) {
                                runCatching { activeService.search(query, limit = 8) }.getOrNull()
                            }
                            val queries = buildList {
                                searchRes?.artists?.take(3)?.forEach { add(it.name) }
                                searchRes?.tracks?.take(4)?.forEach { add("${it.title} ${it.artist}".trim()) }
                                searchRes?.albums?.take(2)?.forEach { add(it.name) }
                            }.distinct().take(6)

                            val importSource = when (activeService.serviceId) {
                                ServiceIds.SPOTIFY -> ImportSource.SPOTIFY
                                ServiceIds.APPLE_MUSIC -> ImportSource.APPLE_MUSIC
                                ServiceIds.NAVIDROME -> ImportSource.NAVIDROME
                                else -> ImportSource.OTHER
                            }
                            val matcher = if (CatalogBackend.isAvailable.value) {
                                TrackMatcher(ImportMatches.get(context), importSource)
                            } else null
                            val matchedItems = withContext(Dispatchers.IO) {
                                try {
                                    searchRes?.tracks?.take(4)?.map { track ->
                                        ServiceHomeProvider.toPlayableSongItem(track, activeService.serviceId, matcher)
                                    }.orEmpty().distinctBy { it.id }
                                } finally {
                                    matcher?.flush()
                                }
                            }
                            database
                                .searchHistory(query)
                                .map { it.take(3) }
                                .map { history ->
                                    SearchSuggestionViewState(
                                        history = history,
                                        suggestions = queries.filter { q -> history.none { it.query.equals(q, ignoreCase = true) } },
                                        items = matchedItems,
                                        isFromLink = false,
                                    )
                                }
                        } else if (com.mochyy.mochymusic.utils.OfflineMode.isOn || !CatalogBackend.isAvailable.value || com.mochyy.mochymusic.modules.graph.AppRoutes.searchSources().isEmpty()) {
                            // local-only mode: search only the device library with zero network requests
                            combine(
                                database.searchHistory(query).map { it.take(3) },
                                database.searchSongs(query, OfflinePreviewSize),
                                database.searchAlbums(query, OfflinePreviewSize),
                                database.searchArtists(query, OfflinePreviewSize),
                                database.searchPlaylists(query, OfflinePreviewSize),
                            ) { history, songs, albums, artists, playlists ->
                                SearchSuggestionViewState(
                                    history = history,
                                    items = com.mochyy.mochymusic.ui.screens.library.searchLibrary(
                                        query, songs, artists, albums, playlists,
                                    ),
                                )
                            }
                        } else {
                            // waits for a short pause in typing, so each key doesn't send two searches
                            delay(200)
                            val parsedUrl = MediaUrlParser.parse(query)
                            val parsedItem = if (parsedUrl != null) fetchParsedUrlItem(parsedUrl) else null
                            val hideExplicit = context.dataStore.get(HideExplicitKey, false)
                            val hideVideoSongs = context.dataStore.get(HideVideoSongsKey, false)

                            // Re:Play: the quick suggestions only carry one or two songs, so a real song search runs
                            // next to them every time. Before, the rest of the list was filled with home page picks
                            // that had nothing to do with what was typed
                            val (result, songSearch) = if (parsedUrl != null) null to emptyList() else coroutineScope {
                                val suggestions = async(Dispatchers.IO) { CatalogBackend.searchSuggestions(query).getOrNull() }
                                val songs = async(Dispatchers.IO) {
                                    CatalogBackend.search(query, SearchFilter.FILTER_SONG).getOrNull()?.items
                                        ?.filterIsInstance<SongItem>()
                                        .orEmpty()
                                }
                                suggestions.await() to songs.await()
                            }

                            val rawItems = (listOfNotNull(parsedItem) +
                                result
                                    ?.recommendedItems
                                    ?.distinctBy { it.id }
                                    ?.filter { it.id != parsedItem?.id }
                                    .orEmpty())
                                .filterExplicit(hideExplicit)
                                .filterVideoSongs(hideVideoSongs)

                            val suggestedSongs = rawItems.filterIsInstance<SongItem>()
                            val allMatchedSongs = (suggestedSongs + songSearch.filterExplicit(hideExplicit).filterVideoSongs(hideVideoSongs))
                                .distinctBy { it.id }
                            val topMatches = allMatchedSongs.take(2)
                            val recSongs = allMatchedSongs.drop(2).take(10)
                            // songs all sit in the two lists above, this keeps artists, albums and playlists
                            val nonSongItems = rawItems.filterNot { it is SongItem }

                            database
                                .searchHistory(query)
                                .map { it.take(3) }
                                .map { history ->
                                    SearchSuggestionViewState(
                                        history = history,
                                        suggestions =
                                        result
                                            ?.queries
                                            ?.filter { suggestionQuery ->
                                                history.none { it.query == suggestionQuery }
                                            }
                                            // a suggestion repeated twice gave two rows the same key and closed the app
                                            ?.distinct()
                                            .orEmpty(),
                                        topMatches = topMatches,
                                        recommendedSongs = recSongs,
                                        items = nonSongItems,
                                        isFromLink = parsedUrl != null,
                                        isLoading = false,
                                    )
                                }
                        }
                    }
                }.collect {
                    _viewState.value = it
                }
        }
    }

    private suspend fun fetchParsedUrlItem(parsedUrl: MediaUrlParser.ParsedUrl): CatalogItem? {
        return try {
            when (parsedUrl) {
                is MediaUrlParser.ParsedUrl.Track -> CatalogBackend.queue(listOf(parsedUrl.id)).getOrNull()?.firstOrNull()
                is MediaUrlParser.ParsedUrl.Artist -> CatalogBackend.artist(parsedUrl.id).getOrNull()?.artist
                is MediaUrlParser.ParsedUrl.Album -> CatalogBackend.album(parsedUrl.id, withSongs = false).getOrNull()?.album
                is MediaUrlParser.ParsedUrl.Playlist -> CatalogBackend.playlist(parsedUrl.id).getOrNull()?.playlist
            }
        } catch (_: Exception) {
            null
        }
    }
}

data class SearchSuggestionViewState(
    val history: List<SearchHistory> = emptyList(),
    val suggestions: List<String> = emptyList(),
    val topMatches: List<SongItem> = emptyList(),
    val recommendedSongs: List<SongItem> = emptyList(),
    val items: List<CatalogItem> = emptyList(),
    val isFromLink: Boolean = false,
    val isLoading: Boolean = false,
)

/** how many of each kind offline search shows */
private const val OfflinePreviewSize = 8
