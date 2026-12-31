// OnlineSearchSuggestionViewModel.kt

package com.mochyy.mochymusic.viewmodels

import com.mochyy.mochymusic.R
import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.CatalogArtistRef
import com.mochyy.mochymusic.module.catalog.CatalogItem
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.module.catalog.filterExplicit
import com.mochyy.mochymusic.module.catalog.isAiGeneratedText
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
import com.mochyy.mochymusic.ui.screens.search.artistFor
import com.mochyy.mochymusic.ui.screens.search.rankedSongs
import com.mochyy.mochymusic.ui.screens.search.searchWords
import com.mochyy.mochymusic.utils.AiMusicFilter
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.withoutAi
import com.mochyy.mochymusic.utils.get
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.channelFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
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
    // cancel history and network work when the last search panel closes
    val viewState = query
        .flatMapLatest { query ->
            val matches = if (query.isEmpty()) channelFlow {
                // show history right away and give home a chance to finish before asking for its feed again
                if (UserRecommendationsCache.songs.value.isEmpty() &&
                    !com.mochyy.mochymusic.utils.OfflineMode.isOn &&
                    CatalogBackend.isAvailable.value
                ) {
                    launch(Dispatchers.IO) {
                        delay(250)
                        if (UserRecommendationsCache.songs.value.isNotEmpty() || com.mochyy.mochymusic.utils.OfflineMode.isOn) return@launch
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
                        recommendedSongs = userRecs.take(EmptyRecommendations),
                        isLoading = false,
                    )
                }.collect { send(it) }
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
                                ServiceHomeProvider.toPlayableSongItem(track, activeService.serviceId, matcher, context.getString(R.string.unknown))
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
                    delay(120)
                    val parsedUrl = MediaUrlParser.parse(query)
                    val parsedItem = if (parsedUrl != null) fetchParsedUrlItem(parsedUrl) else null

                    // a double or trailing space changes what youtube suggests, so it never sees one
                    val asked = query.trim().replace(Spaces, " ")
                    val hideExplicit = context.dataStore.get(HideExplicitKey, false)
                    val hideVideoSongs = context.dataStore.get(HideVideoSongsKey, false)
                    // the suggestions come in an order of their own and often miss the song that was named, so a real song search runs beside them
                    val (result, songMatches) = coroutineScope {
                        val suggested = async { if (parsedUrl != null) null else SearchAnswers.suggestions(asked) { CatalogBackend.searchSuggestions(asked).getOrNull() } }
                        val searched = async {
                            if (parsedUrl != null || asked.length < 2) emptyList()
                            else withTimeoutOrNull(SongSearchWaitMs) {
                                SearchAnswers.songs(asked) {
                                    CatalogBackend.search(asked, SearchFilter.FILTER_SONG).getOrNull()?.items?.filterIsInstance<SongItem>()?.take(20)
                                }
                            }.orEmpty()
                        }
                        suggested.await() to searched.await()
                    }
                    val hideAi = AiMusicFilter.isOn && !isAiGeneratedText(asked)
                    val rawItems = (listOfNotNull(parsedItem) +
                        result
                            ?.recommendedItems
                            ?.distinctBy { it.id }
                            ?.filter { it.id != parsedItem?.id }
                            .orEmpty().withoutAi(hideAi))
                        .filterExplicit(hideExplicit)
                        .filterVideoSongs(hideVideoSongs)

                    val yours = if (parsedUrl == null) librarySongs(database, asked) else emptyList()
                    val extraSongMatches = (songMatches.withoutAi(hideAi) + yours)
                        .filterExplicit(hideExplicit)
                        .filterVideoSongs(hideVideoSongs)
                    val known = database.knownArtists(rawItems.filterIsInstance<SongItem>() + extraSongMatches)

                    val preview = catalogPreview(
                        rawItems, extraSongMatches, UserRecommendationsCache.songs.value,
                        hideExplicit, hideVideoSongs, parsedUrl != null, asked, known,
                    )
                    val bare = preview.items.firstOrNull { it is ArtistItem && it.thumbnail.isNullOrBlank() } as? ArtistItem
                    // the results show right away, and the artist's picture joins them when it's found
                    val pictured = flow {
                        emit(preview)
                        // typing has stopped: the full results are fetched already, so pressing search opens them right away
                        if (parsedUrl == null && asked.length >= 3 && !com.mochyy.mochymusic.utils.DataSaver.isActive(context)) {
                            SearchAnswers.warmPage(asked)
                        }
                        if (bare != null && parsedUrl == null) artistPicture(database, bare.id)?.let { picture ->
                            emit(preview.copy(items = preview.items.map { if (it === bare) bare.copy(thumbnail = picture) else it }))
                        }
                    }

                    database
                        .searchHistory(query)
                        .map { it.take(3) }
                        .combine(pictured) { history, shown ->
                            shown.copy(
                                history = history,
                                suggestions = result
                                    ?.queries
                                    ?.filter { suggestionQuery ->
                                        history.none { it.query == suggestionQuery }
                                    }
                                    // a suggestion repeated twice gave two rows the same key and closed the app
                                    ?.distinct()
                                    .orEmpty(),
                            )
                        }
                }
            }
            matches.map { it.copy(forQuery = query) }
        }
        .flowOn(Dispatchers.IO)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(), SearchSuggestionViewState())

    private val artistPictures = java.util.concurrent.ConcurrentHashMap<String, String>()

    private suspend fun artistPicture(database: MusicDatabase, id: String): String? {
        artistPictures[id]?.let { return it }
        val saved = database.getArtistById(id)?.thumbnailUrl?.takeIf { it.isNotBlank() }
        val picture = saved ?: run {
            // only once typing has paused, so a fast typer doesn't ask for a page per letter
            delay(350)
            CatalogBackend.artist(id).getOrNull()?.artist?.thumbnail?.takeIf { it.isNotBlank() }
        }
        return picture?.also { artistPictures[id] = it }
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
    val forQuery: String = "",
)

/** how many of each kind offline search shows */
private const val OfflinePreviewSize = 8

/** Build separate lists so a song appears once even when the home feed repeats it. */
internal fun catalogPreview(
    items: List<CatalogItem>,
    extraSongs: List<SongItem>,
    homeSongs: List<SongItem>,
    hideExplicit: Boolean,
    hideVideoSongs: Boolean,
    fromLink: Boolean,
    query: String = "",
    known: Set<String> = emptySet(),
): SearchSuggestionViewState {
    val suggested = items.filterIsInstance<SongItem>()
    val songs = if (fromLink || query.isBlank()) (suggested + extraSongs).distinctBy { it.id }
    // the song search goes first: on a tie it has the best known song on top, the suggestions don't
    else rankedSongs(extraSongs + suggested, query, known)
    val top = songs.take(TopMatchCount)
    val recommendations = (songs.drop(TopMatchCount) + if (query.isBlank() || songs.isEmpty()) homeSongs else emptyList())
        .distinctBy { it.id }
        .filter { it.id != top.firstOrNull()?.id }
        .filterExplicit(hideExplicit)
        .filterVideoSongs(hideVideoSongs)
        .take(TypingRecommendations)
    val others = items.filterNot { it is SongItem }.toMutableList()
    // a pasted link shows what it points to and nothing invented beside it
    if (!fromLink) artistFor(query, others.filterIsInstance<ArtistItem>(), top.firstOrNull())?.let { artist ->
        others.removeAll { it.id == artist.id }
        others.add(0, artist)
    }
    return SearchSuggestionViewState(
        topMatches = top, recommendedSongs = recommendations, items = others,
        isFromLink = fromLink, isLoading = false,
    )
}

/** the artists of [songs] you already play, by lowercase name */
internal suspend fun MusicDatabase.knownArtists(songs: List<SongItem>): Set<String> {
    val names = songs.flatMap { song -> song.artists.map { it.name.trim() } }.filter { it.isNotEmpty() }.distinct().take(200)
    if (names.isEmpty()) return emptySet()
    return withContext(Dispatchers.IO) { runCatching { artistsYouPlay(names) }.getOrDefault(emptyList()) }
        .mapTo(HashSet()) { it.trim().lowercase() }
}

/** songs you keep with every typed word in their name or credits */
private suspend fun librarySongs(database: MusicDatabase, query: String): List<SongItem> {
    val words = searchWords(query)
    // "dont" isn't in the database as it's typed, so a word that is there word for word looks the songs up
    val longest = words.filter { it in query.lowercase() }.maxByOrNull { it.length }?.takeIf { it.length >= 3 } ?: return emptyList()
    return database.searchSongs(longest, 60).first()
        .filterNot { it.song.isLocal }
        .filter { song -> searchWords(song.title + " " + song.artists.joinToString(" ") { it.name }).let { named -> words.all { word -> named.any { it.startsWith(word) } } } }
        .map { song ->
            SongItem(
                id = song.id,
                title = song.title,
                artists = song.artists.map { CatalogArtistRef(it.name, it.id.takeIf { id -> id.startsWith("UC") }) },
                duration = song.song.duration.takeIf { it > 0 },
                thumbnail = song.thumbnailUrl?.takeIf { it.isNotBlank() } ?: "https://i.ytimg.com/vi/${song.id}/hqdefault.jpg",
                explicit = song.song.explicit,
            )
        }
}

private val Spaces = Regex("\\s+")
private const val SongSearchWaitMs = 2_500L
private const val TopMatchCount = 1
private const val TypingRecommendations = 3
private const val EmptyRecommendations = 5
