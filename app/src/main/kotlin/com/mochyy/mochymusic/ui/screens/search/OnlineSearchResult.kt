// OnlineSearchResult.kt

package com.mochyy.mochymusic.ui.screens.search

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.WindowInsets
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.Ink
import com.mochyy.mochymusic.ui.theme.Paper
import com.mochyy.mochymusic.ui.theme.themed
import com.mochyy.mochymusic.ui.utils.stableStatusBars
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.unit.Dp
import com.mochyy.mochymusic.ui.utils.isWideLayout
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.ui.unit.sp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import android.os.Build
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.backend.ServiceLinkResolver
import com.mochyy.mochymusic.module.IntegrationAlbum
import com.mochyy.mochymusic.module.IntegrationArtist
import com.mochyy.mochymusic.module.IntegrationPlaylist
import com.mochyy.mochymusic.module.IntegrationSearchResult
import com.mochyy.mochymusic.module.IntegrationTrack
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_ALBUM
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_ARTIST
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_COMMUNITY_PLAYLIST
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_FEATURED_PLAYLIST
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_SONG
import com.mochyy.mochymusic.module.catalog.SearchFilter.Companion.FILTER_VIDEO
import com.mochyy.mochymusic.module.catalog.AlbumItem
import com.mochyy.mochymusic.module.catalog.ArtistItem
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.SearchSummary
import com.mochyy.mochymusic.module.catalog.CatalogItem
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalPlayerAwareWindowInsets
import com.mochyy.mochymusic.LocalPlayerConnection
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.PauseSearchHistoryKey
import com.mochyy.mochymusic.constants.ProfilePicUriKey
import com.mochyy.mochymusic.db.entities.SearchHistory
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.extensions.togglePlayPause
import com.mochyy.mochymusic.models.toMediaMetadata
import com.mochyy.mochymusic.playback.queues.YouTubeQueue
import com.mochyy.mochymusic.ui.component.GlassState
import com.mochyy.mochymusic.ui.component.rememberRevealSeenState
import com.mochyy.mochymusic.ui.component.revealOnAppear
import com.mochyy.mochymusic.ui.component.LocalMenuState
import com.mochyy.mochymusic.ui.screens.profiles.rememberProfilePopupAnchor
import com.mochyy.mochymusic.ui.component.RoundedHighlight
import com.mochyy.mochymusic.ui.component.SongSwipeBox
import com.mochyy.mochymusic.ui.component.librarySwipeAction
import com.mochyy.mochymusic.ui.component.queueSwipeAction
import com.mochyy.mochymusic.ui.component.glassRoot
import com.mochyy.mochymusic.ui.menu.YouTubeAlbumMenu
import com.mochyy.mochymusic.ui.menu.YouTubeArtistMenu
import com.mochyy.mochymusic.ui.menu.YouTubePlaylistMenu
import com.mochyy.mochymusic.ui.menu.YouTubeSongMenu
import com.mochyy.mochymusic.ui.component.TopToaster
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.viewmodels.OnlineSearchViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import com.mochyy.mochymusic.ui.component.navigateToTab
import com.mochyy.mochymusic.ui.component.RemoteFocus

private sealed interface SearchCategory {
    val labelRes: Int
    data class Catalog(override val labelRes: Int, val filter: com.mochyy.mochymusic.module.catalog.SearchFilter?) : SearchCategory
    data object MochyUsers : SearchCategory {
        override val labelRes: Int = R.string.search_category_users
    }

    /** songs you already keep that match */
    data object Yours : SearchCategory {
        override val labelRes: Int = R.string.search_yours
    }

    val icon: Int
        get() = when (this) {
            MochyUsers -> R.drawable.group_filled
            Yours -> R.drawable.ic_heart
            is Catalog -> when (filter) {
                null -> R.drawable.sparks
                FILTER_SONG -> R.drawable.music_note
                FILTER_ARTIST -> R.drawable.person
                FILTER_VIDEO -> R.drawable.slow_motion_video
                FILTER_ALBUM -> R.drawable.album
                FILTER_COMMUNITY_PLAYLIST -> R.drawable.queue_music
                FILTER_FEATURED_PLAYLIST -> R.drawable.star
                else -> R.drawable.mic
            }
        }
}

private val SearchCategories: List<SearchCategory> = listOf(
    SearchCategory.Catalog(R.string.search_category_all, null),
    SearchCategory.Catalog(R.string.search_category_music, FILTER_SONG),
    SearchCategory.Catalog(R.string.search_category_artist, FILTER_ARTIST),
    SearchCategory.Yours,
    SearchCategory.MochyUsers,
    SearchCategory.Catalog(R.string.search_category_video, FILTER_VIDEO),
    // re:play podcasts
    SearchCategory.Catalog(R.string.search_category_podcasts, com.mochyy.mochymusic.podcasts.PodcastSearchFilter),
    SearchCategory.Catalog(R.string.search_category_album, FILTER_ALBUM),
    SearchCategory.Catalog(R.string.search_category_playlist, FILTER_COMMUNITY_PLAYLIST),
    SearchCategory.Catalog(R.string.search_category_featured, FILTER_FEATURED_PLAYLIST),
)

private val ServiceSearchCategories: List<SearchCategory> = listOf(
    SearchCategory.Catalog(R.string.search_category_all, null),
    SearchCategory.Catalog(R.string.search_category_music, FILTER_SONG),
    SearchCategory.Catalog(R.string.search_category_artist, FILTER_ARTIST),
    SearchCategory.MochyUsers,
    SearchCategory.Catalog(R.string.search_category_album, FILTER_ALBUM),
    SearchCategory.Catalog(R.string.search_category_playlist, FILTER_COMMUNITY_PLAYLIST),
)

@Composable
fun OnlineSearchResult(
    navController: NavController,
    viewModel: OnlineSearchViewModel = hiltViewModel(),
    pureBlack: Boolean = false,
) {
    val database = LocalDatabase.current
    val menuState = LocalMenuState.current
    val playerConnection = LocalPlayerConnection.current ?: return
    val haptic = LocalHapticFeedback.current
    val focusManager = LocalFocusManager.current
    val coroutineScope = rememberCoroutineScope()
    val pauseSearchHistory by rememberPreference(PauseSearchHistoryKey, defaultValue = false)
    val profilePicStr by rememberPreference(ProfilePicUriKey, defaultValue = "")

    val isPlaying by playerConnection.isEffectivelyPlaying.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()

    val searchFilter by viewModel.filter.collectAsState()
    var showingUsers by rememberSaveable(viewModel.query) { mutableStateOf(viewModel.query.trim().startsWith("@")) }
    var showingYours by rememberSaveable(viewModel.query) { mutableStateOf(false) }
    val mine by viewModel.mine.collectAsState()
    val openFilter: (com.mochyy.mochymusic.module.catalog.SearchFilter) -> Unit = {
        showingUsers = false
        showingYours = false
        viewModel.filter.value = it
    }
    val web = viewModel.webProvider
    val activeServiceName = web?.second ?: viewModel.activeServiceName
    val catalogAvailable by CatalogBackend.isAvailable.collectAsState()
    val summary = viewModel.summaryPage
    val serviceResult = viewModel.serviceResult
    val activeCategories = if (activeServiceName != null) ServiceSearchCategories else SearchCategories
    val summaryFailed = viewModel.summaryFailed
    val itemsPage by remember(searchFilter) {
        derivedStateOf { searchFilter?.value?.let { viewModel.viewStateMap[it] } }
    }
    val filterFailed by remember(searchFilter) {
        derivedStateOf { searchFilter?.value?.let { viewModel.failedFilters[it] == true } ?: false }
    }

    var query by rememberSaveable(stateSaver = TextFieldValue.Saver) {
        mutableStateOf(TextFieldValue(viewModel.query, TextRange(viewModel.query.length)))
    }
    var searchActive by rememberSaveable { mutableStateOf(false) }
    val suggestionViewModel: com.mochyy.mochymusic.viewmodels.OnlineSearchSuggestionViewModel = hiltViewModel()
    val suggestionState = if (searchActive && web == null) suggestionViewModel.viewState.collectAsState().value
        else com.mochyy.mochymusic.viewmodels.SearchSuggestionViewState()
    val peopleViewModel: com.mochyy.mochymusic.viewmodels.PeopleSearchViewModel = hiltViewModel()
    val peopleState by peopleViewModel.state.collectAsState()
    val activeListState = rememberLazyListState()
    com.mochyy.mochymusic.ui.component.RingFollows(activeListState)

    val listState = rememberLazyListState()
    com.mochyy.mochymusic.ui.component.RingFollows(listState)
    val glassState = remember { GlassState() }
    val collapse = rememberCollapseProgress(listState)
    val searchActiveProgress = androidx.compose.animation.core.animateFloatAsState(
        targetValue = if (searchActive) 1f else 0f,
        animationSpec = com.mochyy.mochymusic.ui.utils.MochyMotion.Morph,
        label = "resultSearchActive",
    )
    val headerMorph = remember(viewModel.query) { androidx.compose.animation.core.Animatable(0f) }
    LaunchedEffect(viewModel.query) {
        headerMorph.snapTo(0f)
        headerMorph.animateTo(1f, com.mochyy.mochymusic.ui.utils.MochyMotion.Morph)
    }
    val progressProvider = remember(collapse, searchActiveProgress) {
        { maxOf(collapse.value, searchActiveProgress.value) }
    }

    LaunchedEffect(searchActive, query.text, viewModel.query, web, showingUsers) {
        peopleViewModel.limit.value = if (searchActive) 5 else 20
        peopleViewModel.includeSelf.value = !searchActive
        peopleViewModel.query.value = if (web != null || (!showingUsers && !searchActive)) "" else if (searchActive) query.text else viewModel.query
        if (searchActive) {
            suggestionViewModel.query.value = query.text
        }
    }

    val selectedIndex = remember(showingUsers, showingYours, searchFilter, activeCategories) {
        if (showingYours) {
            activeCategories.indexOfFirst { it is SearchCategory.Yours }.coerceAtLeast(0)
        } else if (showingUsers) {
            activeCategories.indexOfFirst { it is SearchCategory.MochyUsers }.coerceAtLeast(0)
        } else {
            activeCategories.indexOfFirst { it is SearchCategory.Catalog && it.filter?.value == searchFilter?.value }.coerceAtLeast(0)
        }
    }

    LaunchedEffect(searchFilter, showingUsers, showingYours, viewModel.selectedSource) { listState.scrollToItem(0) }

    LaunchedEffect(listState, itemsPage) {
        snapshotFlow {
            val info = listState.layoutInfo
            val last = info.visibleItemsInfo.lastOrNull()?.index ?: 0
            last >= info.totalItemsCount - 4
        }.collect { nearEnd ->
            val podcasts = searchFilter == com.mochyy.mochymusic.podcasts.PodcastSearchFilter
            if (nearEnd && (itemsPage?.continuation != null || podcasts)) viewModel.loadMore()
        }
    }

    BackHandler {
        if (searchActive) {
            searchActive = false
            query = TextFieldValue(viewModel.query, TextRange(viewModel.query.length))
            focusManager.clearFocus()
        } else {
            navController.navigateUp()
        }
    }

    val submit: (String) -> Unit = remember(navController, pauseSearchHistory, viewModel.selectedSource) {
        { raw ->
            val text = raw.trim()
            searchActive = false
            focusManager.clearFocus()
            if (text.isNotEmpty() && text != viewModel.query) {
                navController.navigate(searchRoute(text, viewModel.selectedSource)) {
                    popUpTo(searchRoute(viewModel.query, viewModel.originalProvider)) {
                        inclusive = true
                    }
                }
                if (!pauseSearchHistory) {
                    coroutineScope.launch(Dispatchers.IO) {
                        database.query { insert(SearchHistory(query = text)) }
                    }
                }
            }
        }
    }

    val recentContext = androidx.compose.ui.platform.LocalContext.current
    val onItemClick: (CatalogItem) -> Unit = { item ->
        // kept for the search page's recent searches
        RecentSearches.add(recentContext, item)
        when (item) {
            is SongItem -> {
                if (item.id == mediaMetadata?.id) {
                    playerConnection.player.togglePlayPause()
                } else {
                    playerConnection.playQueue(YouTubeQueue.radio(item.toMediaMetadata()))
                }
            }

            is AlbumItem -> navController.navigate("album/${item.id}")
            is ArtistItem -> navController.navigate("artist/${item.id}")
            is PlaylistItem -> navController.navigate("online_playlist/${item.id}")
        }
    }

    val onItemLongClick: (CatalogItem) -> Unit = { item ->
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        menuState.show {
            when (item) {
                is SongItem -> YouTubeSongMenu(item, navController, menuState::dismiss)
                is AlbumItem -> YouTubeAlbumMenu(item, navController, menuState::dismiss)
                is ArtistItem -> YouTubeArtistMenu(item, menuState::dismiss)
                is PlaylistItem -> YouTubePlaylistMenu(
                    playlist = item,
                    coroutineScope = coroutineScope,
                    onDismiss = menuState::dismiss,
                )
            }
        }
    }

    val bottomInset = LocalPlayerAwareWindowInsets.current.asPaddingValues().calculateBottomPadding()
    // on its side the field is in the pane at the left (SearchSidePane): only the kinds of result sit over the list
    val landscape = com.mochyy.mochymusic.ui.utils.isLandscapeLayout()
    val statusTop = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()

    val top = remember(summary, viewModel.query) {
        summary?.let { pickTopResult(it.summaries.flatMap { section -> section.items }, viewModel.query) }
    }

    // the top artist's biggest songs load while you look, so they're in the card and play straight away
    LaunchedEffect(top) {
        if (top is ArtistItem) {
            kotlinx.coroutines.delay(500)
            viewModel.loadTopArtist(top.id)
        }
    }
    val playSongs: (String, List<SongItem>, Int) -> Unit = { title, songs, at ->
        playerConnection.playQueue(com.mochyy.mochymusic.playback.queues.ListQueue(title = title, items = songs.map { it.toMediaItem() }, startIndex = at))
    }
    val playAll: (CatalogItem, Boolean) -> Unit = { item, shuffled ->
        RecentSearches.add(recentContext, item)
        coroutineScope.launch {
            val songs = viewModel.songsOf(item)
            if (songs.isEmpty()) TopToaster.error("Couldn't load ${item.title}")
            else playSongs(item.title, if (shuffled) songs.shuffled() else songs, 0)
        }
    }

    val obscured = com.mochyy.mochymusic.LocalAppContentObscured.current
    val screenWidthDp = with(androidx.compose.ui.platform.LocalDensity.current) {
        androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.width.toDp()
    }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(SearchColors.page(pureBlack))
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                // recorded while scrolling too, so the bar's blur never drops out mid-scroll
                .glassRoot(glassState, isActive = { progressProvider() > 0.01f && !obscured.value })
        ) {
            // wide screens show the results two to a row, so the rows aren't mostly empty space
            val columns = if (screenWidthDp >= 600.dp) 2 else 1
            val cards = if (screenWidthDp >= 840.dp) 5 else if (screenWidthDp >= 600.dp) 4 else 2
            if (top != null && !showingUsers && !showingYours && web == null && activeServiceName == null) SearchTint(top.thumbnail)
            // fresh pill-to-row morph state per category so tapping a category pill smoothly morphs its rows in
            val revealSeen = remember(showingUsers, showingYours, searchFilter?.value, viewModel.selectedSource) {
                com.mochyy.mochymusic.ui.component.RevealSeenState()
            }
            val rowsHeight = (if (viewModel.sources.size > 1) 42.dp else 0.dp) + (if (web == null) 42.dp else 0.dp)
            val fixedTop = if (landscape) statusTop + SearchTopClearance + rowsHeight else
                searchActiveTopPadding() + (if (rowsHeight > 0.dp) rowsHeight + 4.dp else 0.dp)
            val expanded = if (landscape) 8.dp else searchTopBarHeight() - searchActiveTopPadding()
            if (web != null) {
                ProviderResults(web.first, viewModel.query, fixedTop, bottomInset, listState = listState, extra = expanded)
            } else LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(
                    top = fixedTop + expanded,
                    bottom = bottomInset + 24.dp,
                ),
            ) {
                if (showingYours) {
                    if (mine.isEmpty()) {
                        item(key = "yours_empty") {
                            SearchNothing("Nothing you keep matches this yet", null, R.drawable.ic_heart)
                        }
                    } else {
                        val start: (Int, Boolean) -> Unit = { at, shuffled ->
                            val items = (if (shuffled) mine.shuffled() else mine).map { it.toMediaItem() }
                            playerConnection.playQueue(com.mochyy.mochymusic.playback.queues.ListQueue(title = viewModel.query, items = items, startIndex = at))
                        }
                        item(key = "yours_play") { SearchPlayButtons(onPlay = { start(0, false) }, onShuffle = { start(0, true) }) }
                        itemsIndexed(mine, key = { _, song -> "yours_${song.id}" }, contentType = { _, _ -> "resultRow" }) { index, song ->
                            KeptRow(song, mediaMetadata?.id, onClick = {
                                if (song.id == mediaMetadata?.id) playerConnection.player.togglePlayPause() else start(index, false)
                            }, navController)
                        }
                    }
                } else if (showingUsers) {
                    when {
                        peopleState.loading -> item(key = "users_loading") {
                            SearchPillLoader()
                        }
                        peopleState.unofficial -> item(key = "users_unofficial") {
                            SearchStatusMessage(message = stringResource(R.string.socials_unofficial))
                        }
                        peopleState.signedOut -> item(key = "users_signed_out") {
                            SearchStatusMessage(
                                message = stringResource(R.string.search_users_sign_in),
                                actionLabel = stringResource(R.string.search_users_sign_in_action),
                                onAction = { navController.navigate(com.mochyy.mochymusic.ui.screens.social.SocialRoutes.Socials) },
                            )
                        }
                        peopleState.tooShort -> item(key = "users_short") {
                            SearchStatusMessage(message = stringResource(R.string.search_users_min_chars))
                        }
                        peopleState.offline -> item(key = "users_offline") {
                            SearchStatusMessage(
                                message = stringResource(R.string.socials_offline),
                                actionLabel = stringResource(R.string.retry),
                                onAction = peopleViewModel::retry,
                            )
                        }
                        peopleState.people.isEmpty() -> item(key = "users_empty") {
                            SearchStatusMessage(message = stringResource(R.string.search_users_empty))
                        }
                        else -> {
                            items(
                                items = peopleState.people.distinctBy { it.id },
                                key = { "mochy_user_result_${it.id}" },
                                contentType = { "mochyUser" },
                            ) { person ->
                                Column(Modifier.pillMorphIn("user_${person.id}", revealSeen, cascade = true)) {
                                    com.mochyy.mochymusic.ui.screens.social.PersonRow(
                                        person = person,
                                        isMe = peopleState.myId != null && person.id == peopleState.myId,
                                        onOpen = {
                                            navController.navigate(com.mochyy.mochymusic.ui.screens.social.SocialRoutes.profile(person.handle))
                                        },
                                        onFollow = { peopleViewModel.toggleFollow(person) },
                                        textColor = SearchColors.Primary,
                                        softColor = SearchColors.Secondary,
                                    )
                                    SearchRule(horizontalPadding = SearchHorizontalPadding)
                                }
                            }
                        }
                    }
                } else if (activeServiceName != null) {
                    val result = serviceResult
                    if (viewModel.serviceSearching && result == null) {
                        item(key = "service_loading") {
                            SearchSkeleton(big = searchFilter == null)
                        }
                    } else if (result == null || (result.tracks.isEmpty() && result.artists.isEmpty() && result.albums.isEmpty() && result.playlists.isEmpty())) {
                        item(key = "service_empty") {
                            Box(
                                modifier = Modifier.fillMaxWidth().height(220.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = stringResource(R.string.search_no_results),
                                    style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp),
                                    color = SearchColors.Secondary,
                                )
                            }
                        }
                    } else {
                        val showTracks = searchFilter == null || searchFilter == FILTER_SONG
                        val showArtists = searchFilter == null || searchFilter == FILTER_ARTIST
                        val showAlbums = searchFilter == null || searchFilter == FILTER_ALBUM
                        val showPlaylists = searchFilter == null || searchFilter == FILTER_COMMUNITY_PLAYLIST

                        // Native Top Result card on "All" tab
                        if (searchFilter == null) {
                            val topTrack = result.tracks.firstOrNull()
                            val topArtist = result.artists.firstOrNull()?.takeIf {
                                it.name.equals(viewModel.query.trim(), ignoreCase = true)
                            }
                            if (topArtist != null) {
                                item(key = "svc_top_header") {
                                    SearchSectionHeader(title = stringResource(R.string.search_top_results), ruleAbove = false)
                                }
                                item(key = "svc_top_card") {
                                    ServiceTopResultCard(
                                        title = topArtist.name,
                                        subtitle = listOfNotNull("Artist", topArtist.genres.firstOrNull(), activeServiceName).joinToString(" · "),
                                        artworkUrl = topArtist.artworkUrl,
                                        circle = true,
                                        onClick = { viewModel.startArtistRadio(topArtist, playerConnection) },
                                        onSecondaryAction = { submit(topArtist.name) },
                                    )
                                    Spacer(modifier = Modifier.height(16.dp))
                                }
                            } else if (topTrack != null) {
                                item(key = "svc_top_header") {
                                    SearchSectionHeader(title = stringResource(R.string.search_top_results), ruleAbove = false)
                                }
                                item(key = "svc_top_card") {
                                    ServiceTopResultCard(
                                        title = topTrack.title,
                                        subtitle = listOfNotNull(topTrack.artist.takeIf { it.isNotBlank() }, activeServiceName).joinToString(" · "),
                                        artworkUrl = topTrack.artworkUrl,
                                        circle = false,
                                        onClick = { viewModel.playServiceTrack(topTrack, playerConnection) },
                                        onSecondaryAction = { viewModel.startServiceRadio(topTrack, playerConnection) },
                                    )
                                    Spacer(modifier = Modifier.height(16.dp))
                                }
                            }
                        }

                        var renderedAny = searchFilter == null && (result.tracks.isNotEmpty() || result.artists.isNotEmpty())
                        if (showTracks && result.tracks.isNotEmpty()) {
                            val tracksToShow = if (searchFilter == null) result.tracks.take(4) else result.tracks
                            item(key = "svc_tracks_header") {
                                SearchSectionHeader(
                                    title = stringResource(R.string.search_category_music),
                                    ruleAbove = renderedAny,
                                )
                            }
                            renderedAny = true
                            items(
                                items = tracksToShow.distinctBy { t -> t.id ?: "${t.title}_${t.artist}" },
                                key = { t -> "svc_track_${t.id ?: "${t.title}_${t.artist}"}" },
                            ) { track ->
                                ServiceSearchTrackRow(
                                    track = track,
                                    busy = viewModel.serviceBusyTrackKey == viewModel.trackKey(track),
                                    onPlay = { viewModel.playServiceTrack(track, playerConnection) },
                                    onRadio = { viewModel.startServiceRadio(track, playerConnection) },
                                    onCopyLink = {
                                        val url = track.shareUrl ?: return@ServiceSearchTrackRow
                                        if (ServiceLinkResolver.copyToClipboard(recentContext, track.title, url)) {
                                            TopToaster.show(
                                                recentContext.getString(R.string.song_share_service_link_copied, activeServiceName),
                                                thumbnail = track.artworkUrl,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                        if (showArtists && result.artists.isNotEmpty()) {
                            val artistsToShow = if (searchFilter == null) result.artists.take(6) else result.artists
                            item(key = "svc_artists_header") {
                                SearchSectionHeader(title = stringResource(R.string.search_category_artist), ruleAbove = renderedAny)
                            }
                            renderedAny = true
                            items(
                                items = artistsToShow.distinctBy { it.id },
                                key = { a -> "svc_artist_${a.id}" },
                            ) { artist ->
                                ServiceSearchMetaRow(
                                    title = artist.name,
                                    subtitle = artist.genres.take(2).joinToString(" · ").ifBlank { activeServiceName },
                                    artworkUrl = artist.artworkUrl,
                                    circle = true,
                                    shareUrl = artist.shareUrl,
                                    onClick = { submit(artist.name) },
                                    onRadio = { viewModel.startArtistRadio(artist, playerConnection) },
                                    onCopyLink = { url ->
                                        if (ServiceLinkResolver.copyToClipboard(recentContext, artist.name, url)) {
                                            TopToaster.show(
                                                recentContext.getString(R.string.song_share_service_link_copied, activeServiceName),
                                                thumbnail = artist.artworkUrl,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                        if (showAlbums && result.albums.isNotEmpty()) {
                            val albumsToShow = if (searchFilter == null) result.albums.take(3) else result.albums
                            item(key = "svc_albums_header") {
                                SearchSectionHeader(title = stringResource(R.string.search_category_album), ruleAbove = renderedAny)
                            }
                            renderedAny = true
                            items(
                                items = albumsToShow.distinctBy { it.id },
                                key = { a -> "svc_album_${a.id}" },
                            ) { album ->
                                ServiceSearchMetaRow(
                                    title = album.name,
                                    subtitle = listOfNotNull(album.artist.takeIf { it.isNotBlank() }, album.releaseYear).joinToString(" · "),
                                    artworkUrl = album.artworkUrl,
                                    circle = false,
                                    shareUrl = album.shareUrl,
                                    onClick = { submit("${album.name} ${album.artist}".trim()) },
                                    onCopyLink = { url ->
                                        if (ServiceLinkResolver.copyToClipboard(recentContext, album.name, url)) {
                                            TopToaster.show(
                                                recentContext.getString(R.string.song_share_service_link_copied, activeServiceName),
                                                thumbnail = album.artworkUrl,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                        if (showPlaylists && result.playlists.isNotEmpty()) {
                            val playlistsToShow = if (searchFilter == null) result.playlists.take(6) else result.playlists
                            item(key = "svc_playlists_header") {
                                SearchSectionHeader(title = stringResource(R.string.search_category_playlist), ruleAbove = renderedAny)
                            }
                            items(
                                items = playlistsToShow.distinctBy { it.id },
                                key = { p -> "svc_playlist_${p.id}" },
                            ) { playlist ->
                                ServiceSearchMetaRow(
                                    title = playlist.name,
                                    subtitle = listOfNotNull(playlist.ownerName, playlist.trackCount?.let { "$it tracks" }).joinToString(" · "),
                                    artworkUrl = playlist.artworkUrl,
                                    circle = false,
                                    shareUrl = playlist.shareUrl,
                                    onClick = {
                                        playlist.shareUrl?.let { url ->
                                            if (ServiceLinkResolver.copyToClipboard(recentContext, playlist.name, url)) {
                                                TopToaster.show(
                                                    recentContext.getString(R.string.song_share_service_link_copied, activeServiceName),
                                                    thumbnail = playlist.artworkUrl,
                                                )
                                            }
                                        }
                                    },
                                    onCopyLink = { url ->
                                        if (ServiceLinkResolver.copyToClipboard(recentContext, playlist.name, url)) {
                                            TopToaster.show(
                                                recentContext.getString(R.string.song_share_service_link_copied, activeServiceName),
                                                thumbnail = playlist.artworkUrl,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                    }
                } else if (!catalogAvailable) {
                    item(key = "byos_online_search_notice") {
                        com.mochyy.mochymusic.ui.screens.ByosOfflineBanner(
                            onOpenModules = {
                                navController.navigate(com.mochyy.mochymusic.ui.screens.settings.modules.ModulesRoute)
                            },
                            modifier = Modifier.padding(horizontal = SearchHorizontalPadding, vertical = 16.dp),
                        )
                    }
                } else if (searchFilter == null) {

                    val page = summary
                    if (page == null) {
                        if (summaryFailed) {
                            item(key = "summary_error") {
                                SearchStatusMessage(
                                    message = stringResource(R.string.error_unknown),
                                    actionLabel = stringResource(R.string.retry),
                                    onAction = viewModel::retry,
                                )
                            }
                        } else {
                            item(key = "loading") {
                                SearchSkeleton(big = true)
                            }
                        }
                    } else {
                        val found = rankedSections(page.summaries, viewModel.query, top?.id).flatMap { it.items }.distinctBy { it.id }.filter { it.id != top?.id }
                        val songs = found.filterIsInstance<SongItem>().filterNot { it.isVideoSong }
                        val videos = found.filterIsInstance<SongItem>().filter { it.isVideoSong }
                        val artists = found.filterIsInstance<ArtistItem>()
                        val albums = found.filterIsInstance<AlbumItem>()
                        val playlists = found.filterIsInstance<PlaylistItem>()
                        val wide = (screenWidthDp * 0.84f).coerceAtMost(400.dp)

                        if (top != null) {
                            item(key = "top_card") {
                                Column(Modifier.pillMorphIn("top_card_${top.id}", revealSeen, cascade = true).padding(bottom = 30.dp)) {
                                    val biggest = if (top is ArtistItem) viewModel.topArtistSongs else emptyList()
                                    SearchHeroCard(
                                        hero = heroOf(top),
                                        songs = biggest,
                                        currentId = mediaMetadata?.id,
                                        isPlaying = isPlaying,
                                        onOpen = { onItemClick(top) },
                                        onMenu = { onItemLongClick(top) },
                                        onPlay = { if (top is SongItem) onItemClick(top) else playAll(top, false) },
                                        second = if (top is SongItem) R.drawable.playlist_play to stringResource(R.string.play_next)
                                        else R.drawable.shuffle to stringResource(R.string.shuffle),
                                        onSecond = {
                                            if (top is SongItem) {
                                                playerConnection.playNext(top.toMediaItem())
                                                TopToaster.show("Playing next: ${top.title}", thumbnail = top.thumbnail)
                                            } else {
                                                playAll(top, true)
                                            }
                                        },
                                        onPlaySong = { at -> playSongs(top.title, biggest, at) },
                                    )
                                }
                            }
                        }

                        var renderedSection = false
                        fun row(key: String, title: Int, onMore: (() -> Unit)?, content: @Composable () -> Unit) {
                            renderedSection = true
                            item(key = "summary_$key") {
                                Column(Modifier.pillMorphIn("summary_$key", revealSeen, cascade = true).padding(bottom = 30.dp)) {
                                    SearchHeading(stringResource(title), onAction = onMore)
                                    content()
                                }
                            }
                        }

                        // songs four at a time, the next four a swipe away, the ones that really match first
                        if (songs.isNotEmpty()) row("songs", R.string.search_songs, { openFilter(FILTER_SONG) }) {
                            val pages = remember(songs) { songs.take(16).chunked(4) }
                            val state = rememberLazyListState()
                            LazyRow(
                                state = state,
                                flingBehavior = rememberSnapFlingBehavior(state, SnapPosition.Start),
                                contentPadding = PaddingValues(horizontal = SearchHorizontalPadding - 8.dp),
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                items(pages, key = { it.first().id }) { four ->
                                    Column(Modifier.width(if (pages.size == 1) screenWidthDp - 32.dp else wide)) {
                                        four.forEach { song ->
                                            ResultRow(
                                                item = song,
                                                isActive = mediaMetadata?.id == song.id,
                                                onClick = { onItemClick(song) },
                                                onLongClick = { onItemLongClick(song) },
                                                onMenu = { onItemLongClick(song) },
                                                horizontalPadding = 8.dp,
                                                // sideways turns the page here
                                                plain = true,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        if (artists.isNotEmpty()) row("artists", R.string.search_artists, { openFilter(FILTER_ARTIST) }) {
                            SearchSideways {
                                items(artists, key = { it.id }) { SearchArtistBubble(it, 100.dp, onClick = { onItemClick(it) }) }
                            }
                        }
                        if (albums.isNotEmpty()) row("albums", R.string.search_albums, { openFilter(FILTER_ALBUM) }) {
                            SearchSideways {
                                items(albums, key = { it.id }) {
                                    SearchListCard(it, { onItemClick(it) }, { onItemLongClick(it) }, Modifier.width(154.dp))
                                }
                            }
                        }
                        if (videos.isNotEmpty()) row("videos", R.string.search_videos, { openFilter(FILTER_VIDEO) }) {
                            SearchSideways {
                                items(videos, key = { it.id }) {
                                    SearchVideoCard(it, it.id == mediaMetadata?.id && isPlaying, { onItemClick(it) }, { onItemLongClick(it) }, Modifier.width(236.dp))
                                }
                            }
                        }
                        if (playlists.isNotEmpty()) row("playlists", R.string.search_playlists, { openFilter(FILTER_COMMUNITY_PLAYLIST) }) {
                            SearchSideways {
                                items(playlists, key = { it.id }) {
                                    SearchListCard(it, { onItemClick(it) }, { onItemLongClick(it) }, Modifier.width(154.dp))
                                }
                            }
                        }
                        if (peopleState.people.isNotEmpty()) row(
                            "users", R.string.search_category_users,
                            if (peopleState.people.size > 3) ({ showingUsers = true }) else null,
                        ) {
                            peopleState.people.distinctBy { it.id }.take(3).forEach { person ->
                                com.mochyy.mochymusic.ui.screens.social.PersonRow(
                                    person = person,
                                    isMe = peopleState.myId != null && person.id == peopleState.myId,
                                    onOpen = {
                                        navController.navigate(com.mochyy.mochymusic.ui.screens.social.SocialRoutes.profile(person.handle))
                                    },
                                    onFollow = { peopleViewModel.toggleFollow(person) },
                                    textColor = SearchColors.Primary,
                                    softColor = SearchColors.Secondary,
                                )
                            }
                        }
                        if (mine.isNotEmpty()) row("yours", R.string.search_in_library, if (mine.size > 3) ({ showingYours = true }) else null) {
                            mine.take(3).forEachIndexed { index, song ->
                                KeptRow(song, mediaMetadata?.id, onClick = {
                                    if (song.id == mediaMetadata?.id) playerConnection.player.togglePlayPause()
                                    // songs that only share a word with the search don't belong together, so it's this one's radio; a file or no connection has none
                                    else playerConnection.playQueue(
                                        if (song.id.startsWith("LOCAL_") || com.mochyy.mochymusic.utils.OfflineMode.isOn) {
                                            com.mochyy.mochymusic.playback.queues.ListQueue(title = viewModel.query, items = mine.map { it.toMediaItem() }, startIndex = index)
                                        } else {
                                            YouTubeQueue.radio(song.toMediaMetadata())
                                        },
                                    )
                                }, navController)
                            }
                        }
                        if (top == null && !renderedSection) {
                            item(key = "summary_empty") {
                                SearchNothing("Nothing found for “${viewModel.query}”", "Check the spelling, try fewer words, or type a line of the lyrics.")
                            }
                        }
                    }
                } else if (searchFilter == com.mochyy.mochymusic.podcasts.PodcastSearchFilter) {
                    val shows = viewModel.podcastShows
                    when {
                        shows == null && viewModel.podcastFailed -> item(key = "podcast_error") {
                            SearchStatusMessage(
                                message = stringResource(R.string.error_unknown),
                                actionLabel = stringResource(R.string.retry),
                                onAction = viewModel::retry,
                            )
                        }
                        shows == null -> item(key = "podcast_loading") {
                            Box(
                                modifier = Modifier.fillMaxWidth().height(220.dp),
                                contentAlignment = Alignment.TopCenter,
                            ) {
                                SearchSkeleton(big = false)
                            }
                        }
                        shows.isEmpty() -> item(key = "podcast_empty") {
                            SearchStatusMessage(message = stringResource(R.string.search_no_results))
                        }
                        else -> items(items = shows, key = { "podcast_${it.id}" }, contentType = { "podcastRow" }) { show ->
                            PodcastShowRow(
                                show = show,
                                onClick = { navController.navigate(com.mochyy.mochymusic.ui.screens.podcast.podcastRoute(show.id)) },
                            )
                        }
                    }
                } else {
                    val page = itemsPage
                    if (page == null) {
                        if (filterFailed) {
                            item(key = "filter_error") {
                                SearchStatusMessage(
                                    message = stringResource(R.string.error_unknown),
                                    actionLabel = stringResource(R.string.retry),
                                    onAction = viewModel::retry,
                                )
                            }
                        } else {
                            item(key = "filter_loading") {
                                SearchSkeleton(big = false)
                            }
                        }
                    } else if (page.items.isEmpty()) {
                        item(key = "filter_empty") {
                            SearchStatusMessage(message = stringResource(R.string.search_no_results))
                        }
                    } else {
                        val songsHere = page.items.filterIsInstance<SongItem>()
                        if (searchFilter == FILTER_SONG && songsHere.isNotEmpty()) item(key = "filter_play") {
                            SearchPlayButtons(
                                onPlay = { playSongs(viewModel.query, songsHere, 0) },
                                onShuffle = { playSongs(viewModel.query, songsHere.shuffled(), 0) },
                            )
                        }
                        val across = when (searchFilter) {
                            FILTER_ARTIST -> if (screenWidthDp >= 600.dp) 5 else 3
                            FILTER_ALBUM, FILTER_COMMUNITY_PLAYLIST, FILTER_FEATURED_PLAYLIST -> cards
                            else -> columns
                        }
                        items(
                            items = page.items.chunked(across),
                            key = { chunk -> "c${across}_${chunk.first().id}" },
                            contentType = { "resultRow_$across" },
                        ) { rowItems ->
                            Box(Modifier.pillMorphIn("filtered_${rowItems.first().id}", revealSeen, cascade = true)) {
                                if (searchFilter == FILTER_SONG) {
                                    ResultRowChunk(
                                        items = rowItems,
                                        columns = columns,
                                        mediaMetadataId = mediaMetadata?.id,
                                        onItemClick = onItemClick,
                                        onItemLongClick = onItemLongClick,
                                    )
                                } else {
                                    Row(
                                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                                        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 20.dp),
                                    ) {
                                        rowItems.forEach { item ->
                                            when (item) {
                                                is ArtistItem -> SearchArtistBubble(item, ((screenWidthDp - 40.dp) / across - 26.dp).coerceAtMost(120.dp), { onItemClick(item) }, Modifier.weight(1f))
                                                is SongItem -> SearchVideoCard(
                                                    item, item.id == mediaMetadata?.id && isPlaying,
                                                    { onItemClick(item) }, { onItemLongClick(item) }, Modifier.weight(1f), big = true,
                                                )
                                                else -> SearchListCard(item, { onItemClick(item) }, { onItemLongClick(item) }, Modifier.weight(1f))
                                            }
                                        }
                                        repeat(across - rowItems.size) { Spacer(Modifier.weight(1f)) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        val selectCategory: (Int) -> Unit = { index ->
            when (val picked = activeCategories.getOrNull(index)) {
                is SearchCategory.MochyUsers -> {
                    showingYours = false
                    showingUsers = true
                }
                is SearchCategory.Yours -> {
                    showingUsers = false
                    showingYours = true
                }
                is SearchCategory.Catalog -> {
                    showingUsers = false
                    showingYours = false
                    viewModel.filter.value = picked.filter
                }
                null -> Unit
            }
        }

        if (landscape) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(
                        Brush.verticalGradient(
                            0f to SearchColors.page(pureBlack),
                            0.7f to SearchColors.page(pureBlack).copy(alpha = 0.9f),
                            1f to Color.Transparent,
                        )
                    )
                    .padding(top = statusTop + SearchTopClearance - 4.dp, bottom = 14.dp),
            ) {
                SearchHeaderRows(viewModel, activeCategories, selectedIndex, selectCategory)
            }
        } else {
            val showActiveOverlay by remember { derivedStateOf { searchActiveProgress.value > 0.005f } }
            if (showActiveOverlay) {
                val density = androidx.compose.ui.platform.LocalDensity.current
                val titleTravelPx = remember(density) { with(density) { SearchTitleBlockHeight.toPx() } }
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .graphicsLayer { alpha = searchActiveProgress.value.coerceIn(0f, 1f) }
                        .background(SearchColors.page(pureBlack)),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .graphicsLayer {
                                val p = searchActiveProgress.value.coerceIn(0f, 1f)
                                translationY = (1f - p) * titleTravelPx
                                scaleX = 0.94f + 0.06f * p
                                scaleY = 0.96f + 0.04f * p
                                transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 0f)
                            }
                    ) {
                        if (web != null) ProviderResults(web.first, query.text, searchActiveTopPadding(), bottomInset, typing = true)
                        else SearchActiveContent(
                            listState = activeListState,
                            query = query.text,
                            state = suggestionState,
                            onFill = { text -> query = TextFieldValue(text, TextRange(text.length)) },
                            onSubmit = submit,
                            onDeleteHistory = { entry ->
                                coroutineScope.launch(Dispatchers.IO) {
                                    database.query { delete(entry) }
                                }
                            },
                            navController = navController,
                            topPadding = searchActiveTopPadding(),
                            people = peopleState.people,
                            myId = peopleState.myId,
                            onToggleFollow = peopleViewModel::toggleFollow,
                        )
                    }
                }
            }
            SearchGlassTopBar(
                glassState = glassState,
                progressProvider = progressProvider,
                pureBlack = pureBlack,
                title = stringResource(R.string.search),
                trailing = {
                    val (anchorMod, openPopup) = rememberProfilePopupAnchor(
                        anchorId = "search_result",
                        navController = navController,
                        popupSheets = menuState,
                        showEditHome = false,
                    )
                    SearchAvatar(
                        imageUrl = profilePicStr.ifBlank { null },
                        onClick = openPopup,
                        modifier = anchorMod,
                    )
                },
                below = if (searchActive || (web != null && viewModel.sources.size == 1)) null else {
                    {
                        val density = androidx.compose.ui.platform.LocalDensity.current
                        val dropPx = remember(density) { with(density) { 14.dp.toPx() } }
                        Box(
                            modifier = Modifier.graphicsLayer {
                                val p = headerMorph.value.coerceIn(0f, 1f)
                                alpha = p
                                translationY = -(1f - p) * dropPx
                                scaleY = 0.88f + 0.12f * p
                                transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 0f)
                            },
                        ) {
                            SearchHeaderRows(viewModel, activeCategories, selectedIndex, selectCategory)
                        }
                    }
                },
            ) {
                SearchField(
                    value = query,
                    onValueChange = {
                        query = it
                        searchActive = true
                    },
                    onSearch = submit,
                    focused = searchActive,
                    busy = if (searchActive) web == null && query.text.isNotEmpty() && suggestionState.forQuery != query.text
                    else if (showingUsers || showingYours || web != null) false
                    else if (activeServiceName != null) viewModel.serviceSearching
                    else if (!catalogAvailable) false
                    else if (searchFilter == null) summary == null && !summaryFailed
                    else searchFilter != com.mochyy.mochymusic.podcasts.PodcastSearchFilter && itemsPage == null && !filterFailed,
                    onFocusChanged = { focused ->
                        if (focused) searchActive = true
                    },
                    placeholder = if (activeServiceName != null) {
                        stringResource(R.string.search_service_placeholder, activeServiceName)
                    } else {
                        stringResource(R.string.search_placeholder_tracks_albums)
                    },
                    leading = {
                        Icon(
                            painter = painterResource(R.drawable.arrow_back),
                            contentDescription = null,
                            tint = SearchColors.Secondary,
                            modifier = Modifier
                                .size(20.dp)
                                .clickable(
                                    interactionSource = remember { MutableInteractionSource() },
                                    indication = RemoteFocus,
                                ) {
                                    if (searchActive) {
                                        searchActive = false
                                        query = TextFieldValue(viewModel.query, TextRange(viewModel.query.length))
                                        focusManager.clearFocus()
                                    } else {
                                        navController.navigateUp()
                                    }
                                },
                        )
                    },
                    trailing = if (query.text.isNotEmpty()) {
                        {
                            Icon(
                                painter = painterResource(R.drawable.close),
                                contentDescription = null,
                                tint = SearchColors.Secondary,
                                modifier = Modifier
                                    .size(18.dp)
                                    .clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = RemoteFocus,
                                    ) {
                                        query = TextFieldValue("")
                                        searchActive = true
                                    },
                            )
                        }
                    } else null,
                )
            }
        }
    }
}

// youtube's own first pick, unless another result matches the typed words clearly better; taking the first song anywhere showed songs nobody searched for
private fun pickTopResult(items: List<CatalogItem>, query: String): CatalogItem? {
    if (items.isEmpty()) return null
    val words = searchWords(query)
    if (words.isEmpty()) return items.first()
    val typed = words.joinToString(" ")

    items.filterIsInstance<ArtistItem>()
        .firstOrNull { searchWords(it.title).joinToString(" ") == typed }
        ?.let { return it }

    // the highest score wins, and on a tie the one youtube put first
    var best: CatalogItem? = null
    var bestScore = 0
    items.forEach { item ->
        val score = matchScore(item, words, typed)
        if (score > bestScore) {
            best = item
            bestScore = score
        }
    }
    return best ?: items.first()
}

// marks the section re:play builds itself from the rows that really match what was typed
private const val ExactMatchesMarker = "\u0000exact"

/**
 * "exact matches" used to be youtube's first shelf as it came, which is often songs that don't match at all.
 * now it's the songs, videos and albums from every shelf that cover what was typed, best match first; the rest of
 * the shelves follow with those rows taken out. with nothing matching well, youtube's own shelves show as they are
 */
private fun rankedSections(sections: List<SearchSummary>, query: String, topId: String?): List<SearchSummary> {
    val words = searchWords(query)
    if (words.isEmpty() || sections.isEmpty()) return sections
    val typed = words.joinToString(" ")
    val pool = sections.flatMap { it.items }
        .filter { it is SongItem || it is AlbumItem }
        .distinctBy { it.id }
        .filter { it.id != topId }
    val scored = pool.map { it to matchScore(it, words, typed) }
    // every typed word found (100+) first; if nothing covers them all, the ones covering most of them
    val strong = scored.filter { it.second >= 100 }.ifEmpty { scored.filter { it.second >= 60 } }
    val exact = strong.sortedByDescending { it.second }.map { it.first }.take(6)
    if (exact.isEmpty()) return sections
    val taken = exact.mapTo(HashSet()) { it.id }
    return listOf(SearchSummary(ExactMatchesMarker, exact)) +
        sections.map { it.copy(items = it.items.filter { item -> item.id !in taken }) }
}

// how well an item's title and credits cover the typed words: all of them beats some, the exact title beats both, and a music video gives way to the song
private fun matchScore(item: CatalogItem, words: List<String>, typed: String): Int {
    val title = searchWords(item.title)
    val credits = when (item) {
        is SongItem -> item.artists.flatMap { searchWords(it.name) }
        is AlbumItem -> item.artists.orEmpty().flatMap { searchWords(it.name) }
        is PlaylistItem -> item.author?.name?.let(::searchWords).orEmpty()
        else -> emptyList()
    }
    val known = (title + credits).toHashSet()
    // "skimask" still finds "Ski Mask", and one wrong letter in a longer word still counts
    val glued = title.joinToString("") + " " + credits.joinToString("")
    val found = words.count { word -> word in known || (word.length >= 4 && glued.contains(word)) || known.any { closeEnough(word, it) } }
    if (found == 0) return 0
    var score = found * 100 / words.size
    if (title.joinToString(" ") == typed) score += 100 else if (found == words.size) score += 40
    if (item is SongItem && item.isVideoSong) score -= 5
    // a cover, live take or sped up copy nobody asked for goes under the song itself
    if (isOtherTakeOf(item.title, (item as? SongItem)?.album?.name, typed)) score -= 45
    return score.coerceAtLeast(1)
}

/** whether a title is another take of a song (live, cover, sped up…) while what was typed didn't ask for one */
internal fun isOtherTakeOf(title: String, album: String?, typed: String): Boolean {
    val takes = OtherTakes.findAll("$title ${album.orEmpty()}".lowercase()).map { it.value.replace(" ", "") }.toSet()
    if (takes.isEmpty()) return false
    val asked = typed.lowercase().replace(" ", "")
    // the words have to stand apart from the song's own name: "Live Forever" isn't a live take
    val marked = OtherTakeMark.containsMatchIn(title.lowercase()) || album?.lowercase()?.let(OtherTakeMark::containsMatchIn) == true
    return marked && takes.none { it in asked }
}

private const val TakeWords = "live|acoustic|karaoke|instrumental|cover|remix|sped ?up|slowed|nightcore|piano version|demo|8d(?: audio)?|tribute"
private val OtherTakes = Regex("\\b(?:$TakeWords)\\b")
private val OtherTakeMark = Regex("[(\\[\\-–|].*\\b(?:$TakeWords)\\b|\\b(?:sped ?up|nightcore|karaoke|8d audio)\\b|\\b(?:$TakeWords) (?:version|by)\\b")

// one letter off (swapped, missing, extra or wrong) in a word of five letters or more
private fun closeEnough(a: String, b: String): Boolean {
    if (a.length < 5 || b.length < 5 || kotlin.math.abs(a.length - b.length) > 1) return false
    var i = 0
    var j = 0
    var edits = 0
    while (i < a.length && j < b.length) {
        if (a[i] == b[j]) { i++; j++; continue }
        if (++edits > 1) return false
        when {
            a.length > b.length -> i++
            a.length < b.length -> j++
            i + 1 < a.length && j + 1 < b.length && a[i] == b[j + 1] && a[i + 1] == b[j] -> { i += 2; j += 2 }
            else -> { i++; j++ }
        }
    }
    return edits + (a.length - i) + (b.length - j) <= 1
}

// lowercase words without accents, so "Beyoncé" and "beyonce" match
internal fun searchWords(text: String): List<String> =
    AccentMarks.replace(java.text.Normalizer.normalize(text.lowercase(), java.text.Normalizer.Form.NFD), "")
        .split(WordBreaks)
        .filter { it.isNotEmpty() }

private val AccentMarks = Regex("\\p{M}+")
private val WordBreaks = Regex("[^\\p{L}\\p{N}]+")

/** what the big card says about whatever came out on top */
@Composable
internal fun heroOf(item: CatalogItem): SearchHero = when (item) {
    is SongItem -> SearchHero(
        item,
        if (item.isVideoSong) stringResource(R.string.item_kind_video) else stringResource(R.string.item_kind_song),
        listOfNotNull(item.artists.joinToString { it.name }.takeIf { it.isNotBlank() }, item.duration?.let(::clock)).joinToString(" • "),
    )
    is AlbumItem -> SearchHero(
        item, stringResource(R.string.item_kind_album),
        listOfNotNull(item.artists?.joinToString { it.name }?.takeIf { it.isNotBlank() }, item.year?.toString()).joinToString(" • "),
    )
    is ArtistItem -> SearchHero(item, stringResource(R.string.item_kind_artist), "")
    is PlaylistItem -> SearchHero(item, stringResource(R.string.item_kind_playlist), listOfNotNull(item.author?.name, item.songCountText).joinToString(" • "))
}

/** a row you swipe sideways */
@Composable
private fun SearchSideways(content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit) {
    LazyRow(
        contentPadding = PaddingValues(horizontal = SearchHorizontalPadding),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        content = content,
    )
}

/** a song you keep: its own menu, and it plays from your library */
@Composable
private fun KeptRow(song: com.mochyy.mochymusic.db.entities.Song, currentId: String?, onClick: () -> Unit, navController: NavController) {
    val menuState = LocalMenuState.current
    val item = remember(song) {
        SongItem(
            id = song.id,
            title = song.song.title,
            artists = song.artists.map { com.mochyy.mochymusic.module.catalog.CatalogArtistRef(it.name, it.id) },
            duration = song.song.duration.takeIf { it > 0 },
            thumbnail = song.song.thumbnailUrl.orEmpty(),
        )
    }
    val menu: () -> Unit = {
        menuState.show {
            com.mochyy.mochymusic.ui.menu.SongMenu(originalSong = song, navController = navController, onDismiss = menuState::dismiss)
        }
    }
    ResultRow(item, isActive = currentId == song.id, onClick = onClick, onLongClick = menu, onMenu = menu, plain = true)
}

@Composable
private fun ResultRowChunk(
    items: List<CatalogItem>,
    columns: Int,
    mediaMetadataId: String?,
    onItemClick: (CatalogItem) -> Unit,
    onItemLongClick: (CatalogItem) -> Unit,
) {
    if (columns > 1) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = SearchHorizontalPadding - 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items.forEach { item ->
                ResultRow(
                    item = item,
                    isActive = mediaMetadataId == item.id,
                    onClick = { onItemClick(item) },
                    onLongClick = { onItemLongClick(item) },
                    onMenu = { onItemLongClick(item) },
                    horizontalPadding = 8.dp,
                    modifier = Modifier.weight(1f),
                )
            }
            repeat(columns - items.size) {
                Spacer(Modifier.weight(1f))
            }
        }
    } else {
        val item = items.first()
        ResultRow(
            item = item,
            isActive = mediaMetadataId == item.id,
            onClick = { onItemClick(item) },
            onLongClick = { onItemLongClick(item) },
            onMenu = { onItemLongClick(item) },
        )
    }
}

// no play state here: rows only tint the active title, so a play or pause leaves every row alone
@Composable
internal fun ResultRow(
    item: CatalogItem,
    isActive: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    onMenu: () -> Unit,
    modifier: Modifier = Modifier,
    horizontalPadding: Dp = SearchHorizontalPadding,
    /** no sliding to queue it and no line under it, for rows inside something else */
    plain: Boolean = false,
) {
    val albumLabel = stringResource(R.string.item_kind_album)
    val artistLabel = stringResource(R.string.item_kind_artist)
    val playlistLabel = stringResource(R.string.item_kind_playlist)
    val subtitle = when (item) {
        is SongItem -> listOfNotNull(
            item.artists.joinToString { it.name }.takeIf { it.isNotBlank() },
            item.duration?.let { formatDuration(it) },
        ).joinToString("  •  ")

        is AlbumItem -> listOfNotNull(
            albumLabel,
            item.artists?.joinToString { it.name }?.takeIf { it.isNotBlank() },
        ).joinToString("  •  ")

        is ArtistItem -> artistLabel
        is PlaylistItem -> listOfNotNull(playlistLabel, item.author?.name).joinToString("  •  ")
    }

    val row: @Composable () -> Unit = {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(
                    interactionSource = null,
                    indication = ResultRowHighlight,
                    onClick = onClick,
                    onLongClick = onLongClick,
                )
                .padding(horizontal = horizontalPadding, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SearchArtwork(
                url = item.thumbnail?.takeIf { it.isNotBlank() },
                size = 46.dp,
                circle = item is ArtistItem,
                sharedElementKey = com.mochyy.mochymusic.ui.component.coverTransitionKey(item),
            )
            Spacer(modifier = Modifier.width(14.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = item.title,
                    style = MaterialTheme.typography.bodyLarge.copy(
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                    ),

                    color = if (isActive) themed(Color(0xFF7FD1FF), Color(0xFF0A77BD)) else SearchColors.Primary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp),
                    color = SearchColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            SearchOverflowDots(onClick = onMenu)
        }
    }

    Column(modifier = modifier) {
        // songs slide to queue or save to the library; Settings > Gesture sets which side does which
        if (item is SongItem && !plain) {
            SongSwipeBox(
                library = { librarySwipeAction(item) },
                queue = { queueSwipeAction { item.toMediaItem() } },
            ) {
                row()
            }
        } else {
            row()
        }
        if (!plain) SearchRule(horizontalPadding = horizontalPadding)
    }
}

// pressing a result lights a pill from one side of the screen to the other
private val ResultRowHighlight = RoundedHighlight(cornerRadius = 100.dp, spillX = (-10).dp)

private fun formatDuration(seconds: Int): String {
    val minutes = seconds / 60
    val remainder = seconds % 60
    return "$minutes:${remainder.toString().padStart(2, '0')}"
}

@Composable
private fun ServiceTopResultCard(
    title: String,
    subtitle: String,
    artworkUrl: String?,
    circle: Boolean,
    onClick: () -> Unit,
    onSecondaryAction: () -> Unit,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = SearchHorizontalPadding)
            .clip(RoundedCornerShape(18.dp))
            .background(Ink.copy(alpha = 0.07f))
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = RemoteFocus,
                onClick = onClick,
            )
            .padding(14.dp),
    ) {
        AsyncImage(
            model = artworkUrl?.resize(240, 240),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(64.dp)
                .clip(if (circle) CircleShape else RoundedCornerShape(12.dp))
                .background(Ink.copy(alpha = 0.08f)),
        )
        Spacer(modifier = Modifier.width(14.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleMedium.copy(fontSize = 17.sp, fontWeight = FontWeight.Bold),
                color = Ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (subtitle.isNotBlank()) {
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp),
                    color = SearchColors.Secondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 2.dp),
                )
            }
        }
        Spacer(modifier = Modifier.width(8.dp))
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(38.dp)
                .clip(CircleShape)
                .background(Ink.copy(alpha = 0.12f))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = RemoteFocus,
                    onClick = onSecondaryAction,
                ),
        ) {
            Icon(
                painter = painterResource(R.drawable.radio),
                contentDescription = null,
                tint = Ink,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
private fun ServiceSearchTrackRow(
    track: IntegrationTrack,
    busy: Boolean,
    onPlay: () -> Unit,
    onRadio: () -> Unit,
    onCopyLink: () -> Unit,
) {
    val subtitle = buildString {
        append(track.artist)
        track.durationMs?.takeIf { it > 0 }?.let { ms ->
            if (isNotEmpty()) append(" · ")
            append(formatDuration((ms / 1000L).toInt()))
        }
    }
    Column {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(
                    enabled = !busy,
                    interactionSource = remember { MutableInteractionSource() },
                    indication = ResultRowHighlight,
                    onClick = onPlay,
                )
                .padding(horizontal = SearchHorizontalPadding, vertical = 8.dp),
        ) {
            AsyncImage(
                model = track.artworkUrl?.resize(144, 144),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(48.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(Ink.copy(alpha = 0.08f)),
            )
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = track.title,
                    style = MaterialTheme.typography.bodyMedium.copy(fontSize = 14.sp, fontWeight = FontWeight.Medium),
                    color = if (busy) Ink.copy(alpha = 0.55f) else Ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (subtitle.isNotBlank()) {
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp),
                        color = SearchColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (track.id != null) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .clickable(
                            enabled = !busy,
                            interactionSource = remember { MutableInteractionSource() },
                            indication = RemoteFocus,
                            onClick = onRadio,
                        ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.radio),
                        contentDescription = null,
                        tint = Ink.copy(alpha = 0.72f),
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
            if (track.shareUrl != null) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = RemoteFocus,
                            onClick = onCopyLink,
                        ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.link),
                        contentDescription = null,
                        tint = Ink.copy(alpha = 0.72f),
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
        }
        SearchRule(horizontalPadding = SearchHorizontalPadding)
    }
}

@Composable
private fun ServiceSearchMetaRow(
    title: String,
    subtitle: String,
    artworkUrl: String?,
    circle: Boolean,
    shareUrl: String?,
    onClick: () -> Unit,
    onRadio: (() -> Unit)? = null,
    onCopyLink: (String) -> Unit,
) {
    Column {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = ResultRowHighlight,
                    onClick = onClick,
                )
                .padding(horizontal = SearchHorizontalPadding, vertical = 8.dp),
        ) {
            AsyncImage(
                model = artworkUrl?.resize(144, 144),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(48.dp)
                    .clip(if (circle) CircleShape else RoundedCornerShape(8.dp))
                    .background(Ink.copy(alpha = 0.08f)),
            )
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.bodyMedium.copy(fontSize = 14.sp, fontWeight = FontWeight.Medium),
                    color = Ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (subtitle.isNotBlank()) {
                    Text(
                        text = subtitle,
                        style = MaterialTheme.typography.bodySmall.copy(fontSize = 12.sp),
                        color = SearchColors.Secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (onRadio != null) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = RemoteFocus,
                            onClick = onRadio,
                        ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.radio),
                        contentDescription = null,
                        tint = Ink.copy(alpha = 0.72f),
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
            if (shareUrl != null) {
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = RemoteFocus,
                            onClick = { onCopyLink(shareUrl) },
                        ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.link),
                        contentDescription = null,
                        tint = Ink.copy(alpha = 0.72f),
                        modifier = Modifier.size(18.dp),
                    )
                }
            }
        }
        SearchRule(horizontalPadding = SearchHorizontalPadding)
    }
}

// the sources in the app graph's search stack, when there's more than one, over the result kinds
@Composable
private fun SearchHeaderRows(
    viewModel: OnlineSearchViewModel,
    categories: List<SearchCategory>,
    selectedIndex: Int,
    onSelectCategory: (Int) -> Unit,
) {
    androidx.compose.foundation.layout.Column(verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
        val sources = viewModel.sources
        if (sources.size > 1) {
            SearchCategoryRow(
                categories = sources.map { it.second },
                selectedIndex = sources.indexOfFirst { it.first == viewModel.selectedSource }.coerceAtLeast(0),
                onSelect = { index -> viewModel.selectSource(sources[index].first) },
            )
        }
        if (viewModel.webProvider == null) SearchCategoryRow(
            categories = categories.map { stringResource(it.labelRes) },
            selectedIndex = selectedIndex,
            onSelect = onSelectCategory,
            icons = categories.map { it.icon },
        )
    }
}

@Composable
internal fun SearchStatusMessage(
    message: String,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(220.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
            modifier = Modifier.padding(horizontal = 24.dp),
        ) {
            Text(
                text = message,
                style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.sp),
                color = SearchColors.Secondary,
            )
            if (actionLabel != null && onAction != null) {
                Spacer(modifier = Modifier.height(12.dp))
                Text(
                    text = actionLabel,
                    style = MaterialTheme.typography.bodyMedium.copy(
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                    ),
                    color = SearchColors.Primary,
                    modifier = Modifier
                        .clip(RoundedCornerShape(100.dp))
                        .background(Ink.copy(alpha = 0.10f))
                        .clickable(onClick = onAction)
                        .padding(horizontal = 18.dp, vertical = 8.dp),
                )
            }
        }
    }
}
