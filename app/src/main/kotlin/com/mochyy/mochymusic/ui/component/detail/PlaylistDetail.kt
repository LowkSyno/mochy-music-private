// PlaylistDetail.kt

package com.mochyy.mochymusic.ui.component.detail

import com.mochyy.mochymusic.ui.component.selectableSong
import com.mochyy.mochymusic.ui.component.songRow
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.layout.calculateStartPadding
import androidx.compose.foundation.layout.calculateEndPadding
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberOverscrollEffect
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import com.mochyy.mochymusic.ui.motion.spring
import com.mochyy.mochymusic.ui.motion.tween
import com.mochyy.mochymusic.ui.theme.ExactCornerShape
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceAtMost
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.lerp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.request.transformations
import com.mochyy.mochymusic.LocalDatabase
import com.mochyy.mochymusic.LocalDetailAccentColor
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.constants.PlaylistStyle
import com.mochyy.mochymusic.constants.PlaylistStyleKey
import com.mochyy.mochymusic.db.entities.ArtistEntity
import com.mochyy.mochymusic.ui.component.BlurDirection
import com.mochyy.mochymusic.ui.component.BoneColor
import com.mochyy.mochymusic.ui.component.Bone
import com.mochyy.mochymusic.ui.component.BonesHost
import com.mochyy.mochymusic.ui.component.GlassPillBackground
import com.mochyy.mochymusic.ui.component.GlassState
import com.mochyy.mochymusic.ui.component.HomeCardCornerRadius
import com.mochyy.mochymusic.ui.component.ItemThumbnail
import com.mochyy.mochymusic.ui.component.ProgressiveGlassBackground
import com.mochyy.mochymusic.ui.component.RoundedHighlight
import com.mochyy.mochymusic.ui.component.ScrollAwayCover
import com.mochyy.mochymusic.ui.component.containerTransformCover
import com.mochyy.mochymusic.ui.component.containerTransformTarget
import com.mochyy.mochymusic.ui.component.glassRoot
import com.mochyy.mochymusic.ui.component.lookCover
import com.mochyy.mochymusic.ui.component.pressBounce
import com.mochyy.mochymusic.ui.component.rememberElementBlurAvailable
import com.mochyy.mochymusic.ui.component.pullSoftness
import com.mochyy.mochymusic.ui.component.smoothstep
import com.mochyy.mochymusic.ui.player.BackdropBlurTransformation
import com.mochyy.mochymusic.ui.theme.CircleShape
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.modules.skin.ThemeDetailLayout
import com.mochyy.mochymusic.ui.component.LookDropdownMenu
import com.mochyy.mochymusic.ui.theme.LookTheme
import com.mochyy.mochymusic.ui.theme.lookFill
import com.mochyy.mochymusic.ui.theme.rememberCoverThemeColor
import com.mochyy.mochymusic.ui.theme.squarable
import com.mochyy.mochymusic.ui.utils.SoftBlurTransformation
import com.mochyy.mochymusic.ui.utils.pulledDown
import com.mochyy.mochymusic.ui.utils.resize
import com.mochyy.mochymusic.utils.rememberEnumPreference
import com.mochyy.mochymusic.utils.rememberPreference
import com.mochyy.mochymusic.backend.CatalogBackend
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap
import com.mochyy.mochymusic.ui.utils.stableStatusBars
import com.mochyy.mochymusic.ui.utils.stableStatusBarsPadding
import com.mochyy.mochymusic.ui.component.RemoteFocus
import com.mochyy.mochymusic.ui.component.handToSimpleBars

// geometry and type from the figma playlist frames, internal so the album, artist and generated pages lien up on the same inset and type
internal val PlaylistInset: Dp get() = if (simplePages) 20.dp else 36.dp
/** the simple pages are drawn closer to the screen's edges, with a little more cover on each song */
internal var simplePages by mutableStateOf(false)
internal val PlaylistTracking = (-0.06).em
internal val PillContent = Color(0xFF2F2F2F)
internal val PillFill = Color.White.copy(alpha = 0.64f)

/** a page lit by its cover (the album page's ambient light): Play wears this colour with white words, and the round buttons go see-through so the page's colour shows; null keeps the light pills */
internal val LocalDetailPlayTint = androidx.compose.runtime.compositionLocalOf<Color?> { null }

/** a page dressed in the ReEditor: its title ink, its smaller text, and the font for its text; null keeps the app's own */
val LocalDetailInk = androidx.compose.runtime.compositionLocalOf<Color?> { null }
val LocalDetailMuted = androidx.compose.runtime.compositionLocalOf<Color?> { null }
val LocalDetailFont = androidx.compose.runtime.compositionLocalOf<androidx.compose.ui.text.font.FontFamily?> { null }

/** the page's text style in the page's own font, when it has one */
@Composable
internal fun TextStyle.detailFont(): TextStyle {
    val worn = LocalDetailFont.current?.let { copy(fontFamily = it) } ?: this
    val size = LocalDetailLook.current?.textSize ?: 1f
    return if (size == 1f) worn else worn.copy(fontSize = worn.fontSize * size, lineHeight = worn.lineHeight * size)
}
internal val TrackShape by squarable { RoundedCornerShape(9.dp) }
// matches the 47dp pill's 17dp corner around the 37dp mini cover (5dp vertical inset)
internal val PillCoverShape by squarable { RoundedCornerShape(12.dp) }

// a pressed track lights a pill from one side of the screen to the other, like the swipe slab
private val TrackHighlight = RoundedHighlight(cornerRadius = 100.dp, spillX = (-10).dp)

private val PlaylistTitleStyleCache = com.mochyy.mochymusic.ui.theme.headingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 28.sp, letterSpacing = PlaylistTracking),
)
internal val PlaylistTitleStyle: TextStyle get() = PlaylistTitleStyleCache.current()

private val PlaylistCreatorStyleCache = com.mochyy.mochymusic.ui.theme.subheadingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 15.sp, lineHeight = 18.sp, letterSpacing = (-0.04).em),
)
internal val PlaylistCreatorStyle: TextStyle get() = PlaylistCreatorStyleCache.current()

private val PlaylistStatsStyleCache = com.mochyy.mochymusic.ui.theme.globalTextStyle(
    TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 11.sp, lineHeight = 14.sp, letterSpacing = (-0.02).em),
)
internal val PlaylistStatsStyle: TextStyle get() = PlaylistStatsStyleCache.current()

private val PillLabelStyleCache = com.mochyy.mochymusic.ui.theme.subheadingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 16.sp, letterSpacing = PlaylistTracking),
)
internal val PillLabelStyle: TextStyle get() = PillLabelStyleCache.current()

private val TrackTitleStyleCache = com.mochyy.mochymusic.ui.theme.globalTextStyle(
    TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 17.sp, letterSpacing = (-0.03).em),
)
internal val TrackTitleStyle: TextStyle get() = TrackTitleStyleCache.current()

private val TrackSubtitleStyleCache = com.mochyy.mochymusic.ui.theme.globalTextStyle(
    TextStyle(fontWeight = FontWeight.Medium, fontSize = 11.5.sp, lineHeight = 14.sp, letterSpacing = (-0.02).em),
)
internal val TrackSubtitleStyle: TextStyle get() = TrackSubtitleStyleCache.current()

private val SectionTitleStyleCache = com.mochyy.mochymusic.ui.theme.subheadingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 16.sp, letterSpacing = PlaylistTracking),
)
internal val SectionTitleStyle: TextStyle get() = SectionTitleStyleCache.current()
internal val ReceiptSmallStyle = TextStyle(
    fontFamily = FontFamily.Monospace,
    fontWeight = FontWeight.Medium,
    fontSize = 8.5.sp,
    letterSpacing = 0.04.em,
)
internal val ReceiptCenterStyle = TextStyle(
    fontFamily = FontFamily.Monospace,
    fontWeight = FontWeight.Medium,
    fontSize = 10.sp,
    letterSpacing = 0.42.em,
)

/** who made a playlist. [artistId] lets the avatar be looked up when there's no url yet. */
@Immutable
data class CreatorUi(
    val name: String,
    val avatarUrl: String? = null,
    val artistId: String? = null,
)

@Immutable
data class FeaturedArtistUi(
    val id: String,
    val name: String,
    /** when the caller already has the photo (an artist page's shelves do), no lookup is made */
    val thumbnailUrl: String? = null,
)

// the artists a playlist leans on most, most frequent first, grouped by id alone since one artist can come back under two spellings and a repeated id would crash the row's keys
fun <A> featuredArtistsOf(
    artists: List<A>,
    id: (A) -> String?,
    name: (A) -> String,
    limit: Int = 10,
): List<FeaturedArtistUi> =
    artists
        .mapNotNull { artist -> id(artist)?.let { it to name(artist) } }
        .groupBy({ it.first }, { it.second })
        .entries
        .sortedByDescending { it.value.size }
        .take(limit)
        .map { (artistId, names) -> FeaturedArtistUi(id = artistId, name = names.first()) }

// the featured artists counted off the main thread, liked songs and the cache run to thousands and made the page hitch as it opened
@Composable
fun <A> rememberFeaturedArtists(key: Any?, artists: () -> List<A>, id: (A) -> String?, name: (A) -> String): List<FeaturedArtistUi> {
    val featured by produceState(emptyList<FeaturedArtistUi>(), key) {
        value = withContext(Dispatchers.Default) { featuredArtistsOf(artists(), id, name) }
    }
    return featured
}

// passes the scaffold's cover composable down to PlaylistHeader when classic or minimal style draws a framed cover
internal val LocalPlaylistFramedCover = staticCompositionLocalOf<(@Composable (Modifier) -> Unit)?> { null }

/** the cover band at the top of a playlist, shared by the header item and the backdrop behind it */
@Composable
fun playlistCoverHeight(
    /** the simple page gives the picture more of the screen, with its words low down */
    tall: Boolean = simplePages,
): Dp = (LocalConfiguration.current.screenHeightDp * if (tall) 0.74f else 0.6f).dp

// shell every playlist screen sits in, it grows out of the tapped home card, takes its colour from the cover's bottom, draws the cover behind the list and runs the top bar with a small cover that springs out of the back button
@Composable
fun PlaylistDetailScaffold(
    sharedElementKey: String?,
    coverUrl: String?,
    lazyListState: LazyListState,
    onBackClick: () -> Unit,
    onBackLongClick: () -> Unit,
    modifier: Modifier = Modifier,
    onMoreClick: (() -> Unit)? = null,
    showCover: Boolean = true,
    contentPadding: PaddingValues = PaddingValues(),
    topBarOverride: (@Composable () -> Unit)? = null,
    /** picking songs or editing the order: the bar swaps its buttons but keeps its glass */
    modeBar: PlaylistModeBar? = null,
    overlay: @Composable BoxScope.() -> Unit = {},
    // how far the list scrolls before the top bar turns to glass, the cover band by default and a page without a cover passes its shorter header
    headerHeight: Dp? = null,
    // the generated pages with no cover of their own, the collapsed pill is a full capsule with a round cover like the library's search capsule and the theme colour sinks to black down the page
    roundCapsule: Boolean = false,
    // a cover drawn in code instead of the cover url's picture like liked songs, it fills the modifier it's given and both the backdrop and the small copy draw it
    cover: (@Composable (Modifier) -> Unit)? = null,
    /** the theme colour for a drawn [cover], which has no picture to sample one from; with a cover url it replaces the sampled one (the album page's ambient light) */
    coverThemeColor: Color? = null,
    /** a moving cover that plays over the cover in the full-bleed band once its first frame is up */
    motionUrl: String? = null,
    /** told when the moving cover shows and when it's gone, so the page can take the colours of its frame */
    onMotionReady: ((Boolean) -> Unit)? = null,
    /** how far the cover band melts into the page colour (the ReEditor's blend), 0 short to 1 long; null keeps the usual fade */
    coverBlend: Float? = null,
    coverFx: CoverFx? = null,
    // the title shrunk into a pill in the top bar once the page scrolls; null keeps the bar as it is
    barArt: (@Composable () -> Unit)? = null,
    // the artwork stays put behind the whole page and the songs scroll over it (the ReEditor's Full page)
    fullPageCover: Boolean = false,
    // the page's own title (an album's logo or lettering) that follows the scroll and docks in the top bar; the header
    // keeps a gap for it in place of its title art
    titleDockArt: (@Composable () -> Unit)? = null,
    // the moving cover's colours as it plays, so the page can melt into the picture that's actually showing
    onMotionColors: ((List<Color>) -> Unit)? = null,
    // the moving cover is shown whole, whatever its shape, on a blurred copy of itself instead of cropped to fill
    motionWhole: Boolean = false,
    /** a second page colour, slow light and stickers from the ReEditor */
    dressing: DetailDressing? = null,
    /** px a pull to refresh has the page pulled down by, it eats the pull before the list's own bounce sees it */
    refreshPull: (() -> Float)? = null,
    content: LazyListScope.() -> Unit,
) {
    // a bar that replaces the top bar sits over the list and there's no cover band to push the first rows down, so the list starts below the bar's measured height and from the top when it opens
    val overrideBarHeightPx = remember { androidx.compose.runtime.mutableIntStateOf(0) }
    val searchBarUp = topBarOverride != null
    val layoutDirection = androidx.compose.ui.platform.LocalLayoutDirection.current
    val overrideBarHeight = with(LocalDensity.current) { overrideBarHeightPx.intValue.toDp() }
    val listPadding = if (searchBarUp) {
        PaddingValues(
            start = contentPadding.calculateStartPadding(layoutDirection),
            top = contentPadding.calculateTopPadding() + overrideBarHeight,
            end = contentPadding.calculateEndPadding(layoutDirection),
            bottom = contentPadding.calculateBottomPadding(),
        )
    } else {
        contentPadding
    }
    LaunchedEffect(searchBarUp) {
        if (searchBarUp) lazyListState.scrollToItem(0)
    }
    // hold as state so opening search only redraws the backdrop instead of recomposing the whole playlist
    val searchSoftness = animateFloatAsState(
        targetValue = if (searchBarUp) SearchCoverSoftness else 0f,
        animationSpec = tween(420),
        label = "playlistSearchCover",
    )

    // the tapped card's cover comes first since the screen grows out of that image, and keeping it means the cover never swaps mid way
    val handedCover = remember(sharedElementKey) { containerTransformCover(sharedElementKey) }
    val coverUrl = handedCover ?: coverUrl
    val playlistStyle by rememberEnumPreference(PlaylistStyleKey, defaultValue = PlaylistStyle.FLOW)
    val customDetailLayout = LookTheme.detailLayout != ThemeDetailLayout.Mochy
    // the simple style: the flow page with its words tinted by the cover, and back and the menu down in the simple bars
    val simpleStyle = !customDetailLayout && playlistStyle == PlaylistStyle.SIMPLE
    if (simplePages != simpleStyle) simplePages = simpleStyle
    val effectiveShowCover = !customDetailLayout && showCover && (roundCapsule || playlistStyle == PlaylistStyle.FLOW || simpleStyle)
    val effectiveRoundCapsule = !customDetailLayout && (roundCapsule || (showCover && playlistStyle == PlaylistStyle.MINIMAL))
    val classicBackdrop = !customDetailLayout && showCover && !roundCapsule && playlistStyle == PlaylistStyle.CLASSIC
    val framedCover: (@Composable (Modifier) -> Unit)? = remember(cover, coverUrl) {
        when {
            cover != null -> cover
            !coverUrl.isNullOrEmpty() -> { mod ->
                AsyncImage(
                    model = coverUrl.resize(544, 544),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = mod.lookCover(),
                )
            }
            else -> null
        }
    }

    val sampledThemeColor by rememberCoverThemeColor(if (cover != null) null else coverUrl)
    val themeColor = if (LookTheme.noCoverTint) null else if (cover != null) coverThemeColor else (coverThemeColor ?: sampledThemeColor)
    val background = animateColorAsState(
        targetValue = themeColor ?: MaterialTheme.colorScheme.background,
        animationSpec = tween(600),
        label = "playlistTheme",
    )

    // the bottom nav scrim picks this up so the whole screen reads as one colour, a page that sinks to black hands it black
    val accent = LocalDetailAccentColor.current
    SideEffect { accent.value = if (effectiveRoundCapsule) Color.Black else dressing?.second ?: themeColor }
    DisposableEffect(Unit) { onDispose { accent.value = null } }

    val coverHeight = playlistCoverHeight()
    val classicHeaderHeight = playlistClassicHeaderHeight()
    val effectiveHeaderHeight = when {
        headerHeight != null -> headerHeight
        classicBackdrop -> classicHeaderHeight
        !effectiveShowCover -> playlistCompactHeaderHeight()
        else -> coverHeight
    }
    val collapseHeightPx = with(LocalDensity.current) { effectiveHeaderHeight.toPx() }
    val scrollProgress = remember(lazyListState, collapseHeightPx) {
        derivedStateOf {
            if (lazyListState.firstVisibleItemIndex > 0) {
                1f
            } else {
                (lazyListState.firstVisibleItemScrollOffset / collapseHeightPx).coerceIn(0f, 1f)
            }
        }
    }

    // observed in a flow so crossing 55% triggers the spring without recomposing the playlist screen
    val morph = remember { Animatable(0f) }
    LaunchedEffect(scrollProgress) {
        snapshotFlow { scrollProgress.value > 0.55f }
            .distinctUntilChanged()
            .collectLatest { collapsed ->
                morph.animateTo(
                    targetValue = if (collapsed) 1f else 0f,
                    animationSpec = spring(dampingRatio = if (collapsed) 0.62f else 0.9f, stiffness = 360f),
                )
            }
    }
    val glassState = remember { GlassState() }
    val scope = rememberCoroutineScope()
    // the edit order pill is frosted even with the cover showing, so the glass has to run before the bar collapses
    val pillNeedsGlass = rememberUpdatedState(modeBar is PlaylistModeBar.EditOrder)

    // on its side the cover stays at the left, and the title and the songs take the right
    if (com.mochyy.mochymusic.ui.utils.isLandscapeLayout()) {
        PlaylistSideBySide(
            sharedElementKey = sharedElementKey,
            coverUrl = coverUrl,
            cover = cover,
            background = background,
            lazyListState = lazyListState,
            contentPadding = contentPadding,
            onBackClick = onBackClick,
            onBackLongClick = onBackLongClick,
            onMoreClick = onMoreClick,
            topBarOverride = topBarOverride,
            modeBar = modeBar,
            modifier = modifier,
            overlay = overlay,
            content = content,
        )
        return
    }

    val edge = rememberOverscrollEffect()
    val pulledDown = remember(edge, refreshPull) { { edge.pulledDown() + (refreshPull?.invoke() ?: 0f) } }

    // the title rides in the bar only while the normal bar shows; searching or picking songs, it stays in the header
    val titleDock = remember { TitleDock() }
    val docking = titleDockArt != null && topBarOverride == null && modeBar == null
    // a mode's own row has its own way out, so the bars only take the usual buttons
    val tinted = if (simpleStyle && LookTheme.ink == null) themeColor?.let { com.mochyy.mochymusic.ui.component.calmInk(it) } else null
    val handed = handToSimpleBars(simpleStyle && topBarOverride == null && modeBar == null, onBackClick, onBackLongClick, onMoreClick, tinted)
    CompositionLocalProvider(
        LocalPlaylistFramedCover provides framedCover,
        LocalTitleDock provides if (docking) titleDock else null,
        LocalDetailInk provides (LocalDetailInk.current ?: tinted),
        LocalDetailMuted provides (LocalDetailMuted.current ?: tinted?.copy(alpha = 0.6f)),
    ) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .then(if (docking) Modifier.onGloballyPositioned { titleDock.pagePlaced(it) } else Modifier)
            .containerTransformTarget(sharedElementKey)
            .then(
                if (effectiveRoundCapsule) {
                    // pinned to the screen not the list, modulated at draw time so palette fades allocate no new gradients
                    Modifier.drawWithCache {
                        val mask = Brush.verticalGradient(
                            0f to Color.White,
                            0.34f to Color.White.copy(alpha = 0.86f),
                            0.78f to Color.White.copy(alpha = 0.18f),
                            1f to Color.Transparent,
                        )
                        onDrawBehind {
                            drawRect(Color.Black)
                            drawRect(
                                brush = mask,
                                colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(
                                    background.value,
                                    androidx.compose.ui.graphics.BlendMode.Modulate,
                                ),
                            )
                        }
                    }
                } else {
                    Modifier.drawBehind { drawRect(background.value) }
                }
            )
            .then(modifier)
    ) {
        // the frosted top bar samples the cover and the list together, it sits beside this box and never inside it so the capture can't contain the bar that draws it
        val obscured = com.mochyy.mochymusic.LocalAppContentObscured.current
        val sharedScope = com.mochyy.mochymusic.ui.component.LocalSharedTransitionScope.current
        Box(
            modifier = Modifier
                .fillMaxSize()
                .glassRoot(
                    glassState,
                    isActive = {
                        (morph.value > 0.01f || pillNeedsGlass.value) &&
                            !obscured.value &&
                            sharedScope?.isTransitionActive != true
                    },
                )
        ) {
            if (effectiveShowCover && fullPageCover) {
                FullPageBackdrop(
                    coverUrl = coverUrl,
                    cover = cover,
                    coverFx = coverFx,
                    scrollProgress = { maxOf(scrollProgress.value, searchSoftness.value) },
                    background = background,
                    motionUrl = motionUrl,
                    onMotionReady = onMotionReady,
                    onMotionColors = onMotionColors,
                    motionWhole = motionWhole,
                )
            } else if (effectiveShowCover) {
                PlaylistCoverBackdrop(
                    coverUrl = coverUrl,
                    cover = cover,
                    // the simple page's words sit on the picture's lower half, so it melts away from higher up
                    coverBlend = coverBlend ?: if (simpleStyle) 0.6f else null,
                    coverFx = coverFx,
                    coverHeight = coverHeight,
                    scrollProgress = { maxOf(scrollProgress.value, searchSoftness.value) },
                    pulled = pulledDown,
                    background = background,
                    motionUrl = motionUrl,
                    onMotionReady = onMotionReady,
                    onMotionColors = onMotionColors,
                    motionWhole = motionWhole,
                )
            } else if (classicBackdrop) {
                PlaylistClassicBackdrop(
                    coverUrl = coverUrl,
                    cover = cover,
                    height = classicHeaderHeight,
                    scrollProgress = { maxOf(scrollProgress.value, searchSoftness.value) },
                    pulled = pulledDown,
                    background = background,
                )
            }

            if (dressing != null && effectiveShowCover) {
                DetailPageLight(dressing) { scrollProgress.value }
                dressing.stickers?.invoke(
                    Modifier.fillMaxWidth().height(coverHeight).ridesWithCover { maxOf(scrollProgress.value, searchSoftness.value) },
                )
            }

            // provide the swipe long-hold view configuration once for the whole list so each row skips creating a new composition local map
            val baseViewConfig = androidx.compose.ui.platform.LocalViewConfiguration.current
            val swipeViewConfig = remember(baseViewConfig) {
                com.mochyy.mochymusic.ui.component.longHoldViewConfiguration(baseViewConfig)
            }
            CompositionLocalProvider(androidx.compose.ui.platform.LocalViewConfiguration provides swipeViewConfig) {
                LazyColumn(
                    state = lazyListState,
                    contentPadding = listPadding,
                    overscrollEffect = edge,
                    // a pull to refresh takes the pull before the list can bounce, so the list is moved by it here
                    modifier = if (refreshPull == null) Modifier.fillMaxSize() else Modifier.fillMaxSize().graphicsLayer { translationY = refreshPull() },
                    content = content,
                )
            }
        }

        if (topBarOverride != null) {
            // measured, so the list starts under it (see listPadding)
            Box(
                modifier = Modifier.onSizeChanged { overrideBarHeightPx.intValue = it.height },
            ) {
                topBarOverride()
            }
        } else {
            PlaylistTopBar(
                glassState = glassState,
                morph = { morph.value },
                coverUrl = coverUrl,
                cover = cover,
                background = background,
                onBackClick = onBackClick,
                onBackLongClick = onBackLongClick,
                onMoreClick = onMoreClick,
                onMiniCoverClick = { scope.launch { lazyListState.animateScrollToItem(0) } },
                roundCapsule = effectiveRoundCapsule,
                mode = modeBar,
                barArt = barArt,
                handed = handed,
                short = handed && !docking && barArt == null,
            )
        }

        if (docking && titleDockArt != null) TitleDockLayer(titleDock, lazyListState, titleDockArt)

        overlay()
    }
    }
}

// the backdrop is pinned behind the list, so it has to travel most of the way up on its own
private const val CoverFollow = 0.8f

/** something stuck on the artwork going up with it as the page scrolls, and fading like it does */
internal fun Modifier.ridesWithCover(progress: () -> Float): Modifier = graphicsLayer {
    val p = progress()
    translationY = -p * size.height * CoverFollow
    alpha = 1f - smoothstep(0.25f, 0.8f, p)
}
// how far "scrolled" the cover looks behind the song search: soft and a little up, still there like the design
private const val SearchCoverSoftness = 0.42f
private const val CoverSoftBy = 0.55f

// before android 12 a pulled cover shows this much of its soft copy at most
private const val PulledSoftShare = 0.6f

@Composable
internal fun PlaylistCoverBackdrop(
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    coverHeight: Dp,
    scrollProgress: () -> Float,
    pulled: () -> Float,
    background: State<Color>,
    motionUrl: String? = null,
    onMotionReady: ((Boolean) -> Unit)? = null,
    coverBlend: Float? = null,
    coverFx: CoverFx? = null,
    onMotionColors: ((List<Color>) -> Unit)? = null,
    motionWhole: Boolean = false,
    /** what stands behind an artwork cut to a shape; null uses the cover */
    soft: (@Composable (Modifier) -> Unit)? = null,
) {
    val context = LocalContext.current
    // the moving cover rests once the band has mostly scrolled away
    val motionPlays by remember { derivedStateOf { scrollProgress() < 0.9f } }
    // the card already holds the 544px copy in memory, so that shows instantly while the sharp one loads
    val request = remember(coverUrl) {
        ImageRequest.Builder(context)
            .data(coverUrl?.resize(1200, 1200))
            .placeholderMemoryCacheKey(coverUrl?.resize(544, 544))
            .build()
    }
    // before android 12 the whole frame can't blur, so the picture alone goes soft from a copy blurred once off the main thread
    val frameBlur = rememberElementBlurAvailable()
    val (elementBlur) = rememberPreference(com.mochyy.mochymusic.constants.ElementBlurKey, defaultValue = true)
    val softRequest = remember(coverUrl, frameBlur, elementBlur, cover != null) {
        // a drawn cover is soft already, and with element blur off the cover stays sharp
        if (frameBlur || !elementBlur || cover != null) {
            null
        } else {
            ImageRequest.Builder(context)
                .data(coverUrl?.resize(544, 544))
                .size(192)
                .transformations(SoftBlurTransformation())
                .build()
        }
    }

    ScrollAwayCover(
        progress = scrollProgress,
        follow = -CoverFollow,
        fadeColor = { background.value },
        pulled = pulled,
        modifier = Modifier
            .fillMaxWidth()
            .height(coverHeight),
    ) {
        Box(Modifier.fillMaxSize().coverFxOverlay(coverFx)) {
        CoverStage(coverFx, coverUrl, soft ?: cover, coverHeight) {
        if (cover != null) {
            cover(Modifier.fillMaxSize())
        } else {
            if (softRequest != null) {
                AsyncImage(
                    model = softRequest,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.lookCover()
                        .fillMaxSize()
                        // skipped entirely until the scroll starts revealing it
                        .graphicsLayer { alpha = if (scrollProgress() > 0f || pulled() > 0f) 1f else 0f },
                )
            }
            AsyncImage(
                model = request,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover()
                    .fillMaxSize()
                    .then(
                        if (softRequest != null) {
                            Modifier.graphicsLayer {
                                alpha = 1f - maxOf(smoothstep(0f, CoverSoftBy, scrollProgress()), PulledSoftShare * pullSoftness(pulled()))
                                compositingStrategy = CompositingStrategy.ModulateAlpha
                            }
                        } else {
                            Modifier
                        }
                    ),
            )
            // the album's moving cover fades in over the picture once its first frame is up
            if (!motionUrl.isNullOrBlank()) {
                MotionCover(motionUrl, { motionPlays }, motionWhole, onMotionReady, onMotionColors)
            }
        }
        }
        if (coverFx != null) CoverAirLayer(coverFx.air, coverFx.airAmount) { motionPlays }
        }
        Box(
            modifier = Modifier
                .matchParentSize()
                .drawWithCache {
                    val top = Brush.verticalGradient(
                        0f to Color.Black.copy(alpha = 0.34f),
                        1f to Color.Transparent,
                        endY = size.height * 0.24f,
                    )
                    // a longer blend starts the fade higher up and eases it in over more of the picture
                    // a ReEditor page melts further: the fade starts higher and eases in over more steps, so the
                    // picture has no edge where the page begins
                    val bottomMask = if (coverBlend != null) {
                        val b = coverBlend.coerceIn(0f, 1f)
                        val from = 0.62f - 0.42f * b
                        val mid = 0.88f - 0.26f * b
                        Brush.verticalGradient(
                            from to Color.Transparent,
                            (from + (mid - from) * 0.35f) to Color.White.copy(alpha = 0.16f),
                            (from + (mid - from) * 0.7f) to Color.White.copy(alpha = 0.46f),
                            mid to Color.White.copy(alpha = 0.8f),
                            0.97f to Color.White,
                        )
                    } else {
                        Brush.verticalGradient(
                            0.56f to Color.Transparent,
                            0.84f to Color.White.copy(alpha = 0.78f),
                            1f to Color.White,
                        )
                    }
                    onDrawBehind {
                        drawRect(top, size = Size(size.width, size.height * 0.24f))
                        drawRect(
                            brush = bottomMask,
                            colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(
                                background.value,
                                androidx.compose.ui.graphics.BlendMode.Modulate,
                            ),
                        )
                    }
                }
        )
    }
}

// the moving cover: cropped to fill, or shown whole over a blurred copy of itself that fills the rest
@Composable
private fun MotionCover(
    url: String,
    playing: () -> Boolean,
    whole: Boolean,
    onReady: ((Boolean) -> Unit)?,
    onColors: ((List<Color>) -> Unit)?,
) {
    val plays by remember { derivedStateOf { playing() } }
    if (whole) {
        val blur = with(LocalDensity.current) { 36.dp.toPx() }
        com.mochyy.mochymusic.ui.player.CanvasArtworkPlayer(
            primaryUrl = url,
            fallbackUrl = null,
            isPlaying = plays,
            modifier = Modifier.lookCover().fillMaxSize().drawWithContent {
                drawContent()
                drawRect(Color.Black.copy(alpha = 0.32f))
            },
            blurRadiusPx = blur,
            light = true,
        )
    }
    com.mochyy.mochymusic.ui.player.CanvasArtworkPlayer(
        primaryUrl = url,
        fallbackUrl = null,
        isPlaying = plays,
        modifier = Modifier.lookCover().fillMaxSize(),
        onReadyChange = onReady,
        onFrameColors = onColors,
        fit = whole,
        light = true,
    )
}

// the artwork pinned behind the whole page: clear at the top, sinking into the page colour further down so the songs
// stay readable, and a little darker the further the list scrolls over it
@Composable
internal fun FullPageBackdrop(
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    coverFx: CoverFx?,
    scrollProgress: () -> Float,
    background: State<Color>,
    motionUrl: String?,
    onMotionReady: ((Boolean) -> Unit)?,
    onMotionColors: ((List<Color>) -> Unit)? = null,
    motionWhole: Boolean = false,
    soft: (@Composable (Modifier) -> Unit)? = null,
) {
    Box(Modifier.fillMaxSize().coverFxOverlay(coverFx)) {
        CoverStage(coverFx, coverUrl, soft ?: cover, playlistCoverHeight()) {
            if (cover != null) {
                cover(Modifier.fillMaxSize())
            } else {
                AsyncImage(
                    model = coverUrl?.resize(1200, 1200),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.lookCover().fillMaxSize(),
                )
            }
            if (!motionUrl.isNullOrBlank()) {
                MotionCover(motionUrl, { true }, motionWhole, onMotionReady, onMotionColors)
            }
        }
        if (coverFx != null) CoverAirLayer(coverFx.air, coverFx.airAmount)
        Box(
            Modifier
                .matchParentSize()
                .drawWithCache {
                    val top = Brush.verticalGradient(
                        0f to Color.Black.copy(alpha = 0.34f),
                        1f to Color.Transparent,
                        endY = size.height * 0.16f,
                    )
                    val sink = Brush.verticalGradient(
                        0f to Color.Transparent,
                        0.3f to Color.White.copy(alpha = 0.2f),
                        0.62f to Color.White.copy(alpha = 0.62f),
                        1f to Color.White.copy(alpha = 0.86f),
                    )
                    onDrawBehind {
                        drawRect(top, size = Size(size.width, size.height * 0.16f))
                        val tint = androidx.compose.ui.graphics.ColorFilter.tint(
                            background.value,
                            androidx.compose.ui.graphics.BlendMode.Modulate,
                        )
                        drawRect(brush = sink, colorFilter = tint)
                        // scrolled, the whole picture dims a bit more under the songs
                        drawRect(background.value, alpha = 0.45f * scrollProgress())
                    }
                },
        )
    }
}

// a little closer when the page opens, settling back as it lands
private const val ClassicBackdropOpenZoom = 1.12f
private const val ClassicBackdropScrollZoom = 0.22f

// the squared style's backdrop: its own cover blurred big behind the square, fading down into the page colour and zooming as it scrolls away
@Composable
private fun PlaylistClassicBackdrop(
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    height: Dp,
    scrollProgress: () -> Float,
    pulled: () -> Float,
    background: State<Color>,
) {
    val context = LocalContext.current
    // blurred once, tiny and off the main thread; stretched over the band it's a heavy blur for almost nothing, on every android version
    val request = remember(coverUrl) {
        ImageRequest.Builder(context)
            .data(coverUrl?.resize(544, 544))
            .size(96)
            .transformations(BackdropBlurTransformation(radiusPx = 6))
            .build()
    }
    val settle = remember { Animatable(ClassicBackdropOpenZoom) }
    LaunchedEffect(Unit) { settle.animateTo(1f, tween(1100, easing = FastOutSlowInEasing)) }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(height)
            .graphicsLayer {
                val p = scrollProgress()
                val down = pulled()
                // pulled down it grows from its top edge into the gap
                translationY = -p * size.height * CoverFollow + down * 0.35f
                val zoom = settle.value + p * ClassicBackdropScrollZoom + if (size.height > 0f) down / size.height else 0f
                scaleX = zoom
                scaleY = zoom
                transformOrigin = TransformOrigin(0.5f, 0.35f)
            }
            .drawWithContent {
                drawContent()
                // fading it by laying the page's own colour over it keeps it one layer, no offscreen pass while scrolling
                val fade = smoothstep(0.2f, 0.85f, scrollProgress())
                if (fade > 0f) drawRect(background.value.copy(alpha = fade))
            },
    ) {
        if (cover != null) {
            cover(Modifier.fillMaxSize())
        } else {
            AsyncImage(
                model = request,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover().fillMaxSize(),
            )
        }
        Box(
            modifier = Modifier
                .matchParentSize()
                .drawWithCache {
                    val top = Brush.verticalGradient(
                        0f to Color.Black.copy(alpha = 0.3f),
                        1f to Color.Transparent,
                        endY = size.height * 0.25f,
                    )
                    // tinted a touch all the way down so the sharp square stands off it, then sinking into the page
                    val bottomMask = Brush.verticalGradient(
                        0f to Color.White.copy(alpha = 0.18f),
                        0.5f to Color.White.copy(alpha = 0.4f),
                        0.85f to Color.White.copy(alpha = 0.92f),
                        1f to Color.White,
                    )
                    onDrawBehind {
                        drawRect(
                            brush = bottomMask,
                            colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(
                                background.value,
                                androidx.compose.ui.graphics.BlendMode.Modulate,
                            ),
                        )
                        drawRect(top, size = Size(size.width, size.height * 0.25f))
                    }
                }
        )
    }
}

@Composable
internal fun PlaylistTopBar(
    glassState: GlassState,
    morph: () -> Float,
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    background: State<Color>,
    onBackClick: () -> Unit,
    onBackLongClick: () -> Unit,
    onMoreClick: (() -> Unit)?,
    onMiniCoverClick: () -> Unit,
    roundCapsule: Boolean = false,
    mode: PlaylistModeBar? = null,
    barArt: (@Composable () -> Unit)? = null,
    /** back and the menu are in the simple bars, so they aren't here */
    handed: Boolean = false,
    /** nothing docks up here either, so the frost only covers the status bar's edge */
    short: Boolean = false,
) {
    val showChrome by remember { derivedStateOf { morph() > 0.01f } }
    val statusBarTop = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()
    val barModifier = Modifier
        .fillMaxWidth()
        .stableStatusBarsPadding()
        .padding(top = 6.dp)
        .height(47.dp)
        .padding(start = 26.dp, end = 30.dp)

    Box(modifier = Modifier.fillMaxWidth()) {
        if (showChrome) {
            // the theme colour underneath keeps the sharp rows from showing through the frost
            ProgressiveGlassBackground(
                state = glassState,
                // grows with the bar, a whole blur faded in over the rows made their text glow
                maxBlurRadius = { 34f * morph().coerceIn(0f, 1f) },
                tint = background.value.copy(alpha = 0.4f),
                foundationColor = background.value,
                direction = BlurDirection.BottomToTop,
                steps = 3,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(statusBarTop + if (short) 36.dp else 96.dp)
                    .graphicsLayer {
                        alpha = morph().coerceIn(0f, 1f)
                        compositingStrategy = CompositingStrategy.ModulateAlpha
                    }
            )
        }

        // keyed on the kind of mode only, a new count or lambda updates the bar in place and only going in or out of a mode plays the swap
        AnimatedContent(
            targetState = mode,
            contentKey = { it?.javaClass },
            transitionSpec = {
                if (LookTheme.flickerMotion) {
                    (com.mochyy.mochymusic.ui.theme.FlickerEnter togetherWith com.mochyy.mochymusic.ui.theme.FlickerExit)
                        .using(SizeTransform(clip = false))
                } else {
                    (fadeIn(tween(180, delayMillis = 60)) + slideInVertically(spring(dampingRatio = 0.8f, stiffness = 500f)) { -it / 3 })
                        .togetherWith(fadeOut(tween(110)) + slideOutVertically(tween(160)) { -it / 4 })
                        .using(SizeTransform(clip = false))
                }
            },
            label = "playlistTopBarMode",
        ) { shownMode ->
            if (shownMode != null) {
                PlaylistModeBarRow(
                    mode = shownMode,
                    glassState = glassState,
                    coverUrl = coverUrl,
                    cover = cover,
                    tint = background,
                    modifier = barModifier,
                )
            } else {
                PlaylistNormalBarRow(
                    modifier = barModifier,
                    morph = morph,
                    glassState = glassState,
                    coverUrl = coverUrl,
                    cover = cover,
                    background = background,
                    onBackClick = onBackClick,
                    onBackLongClick = onBackLongClick,
                    onMoreClick = onMoreClick,
                    onMiniCoverClick = onMiniCoverClick,
                    roundCapsule = roundCapsule,
                    barArt = barArt,
                    handed = handed,
                )
            }
        }
    }
}

/** back (with the mini cover once collapsed) on the left, the dots on the right */
@Composable
private fun PlaylistNormalBarRow(
    modifier: Modifier,
    morph: () -> Float,
    glassState: GlassState,
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    background: State<Color>,
    onBackClick: () -> Unit,
    onBackLongClick: () -> Unit,
    onMoreClick: (() -> Unit)?,
    onMiniCoverClick: () -> Unit,
    roundCapsule: Boolean,
    barArt: (@Composable () -> Unit)? = null,
    handed: Boolean = false,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier,
    ) {
        if (!handed) BackPill(
            morph = morph,
            glassState = glassState,
            coverUrl = coverUrl,
            cover = cover,
            tint = background,
            onBackClick = onBackClick,
            onBackLongClick = onBackLongClick,
            onMiniCoverClick = onMiniCoverClick,
            round = roundCapsule,
        )
        if (barArt != null) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { TitlePill(morph, barArt) }
        } else {
            Spacer(Modifier.weight(1f))
        }
        if (onMoreClick != null && !handed) {
            val btnBorder = LookTheme.border
            val btnInk = LookTheme.ink ?: Color.White
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(30.dp)
                    .clip(CircleShape)
                    .then(
                        if (btnBorder != null || LookTheme.noGrey) {
                            Modifier
                                .background(LookTheme.cardFill(Color.Black))
                                .then(if (btnBorder != null) Modifier.border(btnBorder, CircleShape) else Modifier)
                        } else {
                            Modifier.drawBehind {
                                val m = morph().coerceIn(0f, 1f)
                                drawCircle(Color.Black.copy(alpha = 0.28f * (1f - m)))
                                drawCircle(Color.White.copy(alpha = 0.18f * m))
                            }
                        }
                    )
                    .clickable(onClick = onMoreClick)
            ) {
                Icon(
                    painter = painterResource(R.drawable.more_horiz),
                    contentDescription = stringResource(R.string.options),
                    tint = btnInk,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
}

// expanded it's only the back button, collapsed it's the 99x47 glass pill from the figma with a small cover that grows out of the back button
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BackPill(
    morph: () -> Float,
    glassState: GlassState,
    coverUrl: String?,
    cover: (@Composable (Modifier) -> Unit)?,
    tint: State<Color>,
    onBackClick: () -> Unit,
    onBackLongClick: () -> Unit,
    onMiniCoverClick: () -> Unit,
    round: Boolean = false,
) {
    val density = LocalDensity.current
    // the round one is a true capsule, ends fully rounded like the Library's search field
    val pillShape = if (round) RoundedCornerShape(50) else RoundedCornerShape(17.dp)
    val miniShape = if (round) CircleShape else PillCoverShape

    Box(
        modifier = Modifier
            .size(width = 99.dp, height = 47.dp)
            .graphicsLayer { translationX = with(density) { 10.dp.toPx() } * morph() }
    ) {
        // keep the glass layer at one fixed size and clip its growing capsule outline in graphicsLayer so collapsing never allocates dozens of blur render targets
        val animatedPillShape = remember(round, morph) {
            object : Shape {
                override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
                    val m = morph().coerceAtLeast(0f)
                    val w = with(density) { lerp(30.dp, 99.dp, m).toPx() }.coerceIn(1f, size.width)
                    val h = with(density) { lerp(30.dp, 47.dp, m).toPx() }.coerceIn(1f, size.height)
                    val top = (size.height - h) * 0.5f
                    val radius = if (round) h * 0.5f else minOf(with(density) { 17.dp.toPx() }, h * 0.5f)
                    return Outline.Rounded(
                        RoundRect(
                            left = 0f,
                            top = top,
                            right = w,
                            bottom = top + h,
                            cornerRadius = CornerRadius(radius, radius),
                        )
                    )
                }
            }
        }
        Box(
            modifier = Modifier
                .align(Alignment.CenterStart)
                .layout { measurable, _ ->
                    val fullW = 108.dp.roundToPx()
                    val fullH = 52.dp.roundToPx()
                    val placeable = measurable.measure(Constraints.fixed(fullW, fullH))
                    layout(99.dp.roundToPx(), 47.dp.roundToPx()) {
                        placeable.place(0, (47.dp.roundToPx() - fullH) / 2)
                    }
                }
                .graphicsLayer {
                    alpha = morph().coerceIn(0f, 1f)
                    shape = animatedPillShape
                    clip = true
                }
                .drawWithContent {
                    drawContent()
                    val m = morph().coerceAtLeast(0f)
                    if (m > 0f) {
                        val w = lerp(30.dp, 99.dp, m).toPx().coerceIn(1f, size.width)
                        val h = lerp(30.dp, 47.dp, m).toPx().coerceIn(1f, size.height)
                        val stroke = 1.dp.toPx()
                        val half = stroke * 0.5f
                        val top = (size.height - h) * 0.5f
                        val radius = if (round) (h - stroke) * 0.5f else minOf(17.dp.toPx(), (h - stroke) * 0.5f)
                        drawRoundRect(
                            color = Color.White.copy(alpha = 0.12f),
                            topLeft = Offset(half, top + half),
                            size = Size((w - stroke).coerceAtLeast(1f), (h - stroke).coerceAtLeast(1f)),
                            cornerRadius = CornerRadius(radius.coerceAtLeast(0f)),
                            style = Stroke(stroke),
                        )
                    }
                }
        ) {
            // fully clear at morph 0, so the glass isn't composed (or recomposed by the theme colour tween) until the bar collapses
            val showPill by remember { derivedStateOf { morph() > 0f } }
            if (showPill) BackPillGlass(glassState = glassState, tint = tint)
        }

        val backBorder = LookTheme.border
        val backInk = LookTheme.ink ?: Color.White
        val backHaptics = com.mochyy.mochymusic.ui.component.LocalMochyHaptics.current
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .align(Alignment.CenterStart)
                .graphicsLayer { translationX = with(density) { 11.dp.toPx() } * morph() }
                .size(30.dp)
                .clip(CircleShape)
                .then(
                    if (backBorder != null || LookTheme.noGrey) {
                        Modifier
                            .background(LookTheme.cardFill(Color.Black))
                            .then(if (backBorder != null) Modifier.border(backBorder, CircleShape) else Modifier)
                    } else {
                        Modifier.drawBehind {
                            val m = morph().coerceIn(0f, 1f)
                            drawCircle(Color.Black.copy(alpha = 0.28f + 0.17f * m))
                        }
                    }
                )
                .combinedClickable(
                    onClick = {
                        backHaptics.play(com.mochyy.mochymusic.ui.component.HapticCue.TAP)
                        onBackClick()
                    },
                    onLongClick = onBackLongClick?.let { longClick ->
                        {
                            backHaptics.play(com.mochyy.mochymusic.ui.component.HapticCue.LONG_PRESS)
                            longClick()
                        }
                    },
                )
        ) {
            Icon(
                painter = painterResource(R.drawable.arrow_back_ios),
                contentDescription = stringResource(R.string.back_button_desc),
                tint = backInk,
                modifier = Modifier.size(16.dp).offset(x = (-0.5).dp),
            )
        }

        val showMini by remember { derivedStateOf { morph() > 0.02f } }
        if (showMini && (cover != null || !coverUrl.isNullOrEmpty())) {
            val miniModifier = Modifier
                .align(Alignment.CenterStart)
                .offset(x = 56.dp)
                .graphicsLayer {
                    // starts tucked under the back button, small, and springs out to its slot with a touch of overshoot so it lands with a little give
                    val m = morph()
                    translationX = with(density) { (-45).dp.toPx() } * (1f - m)
                    val s = 0.35f + 0.65f * m
                    scaleX = s
                    scaleY = s
                    alpha = m.coerceIn(0f, 1f)
                    shape = miniShape
                    clip = true
                }
                .size(37.dp)
                .clickable(onClick = onMiniCoverClick)
            if (cover != null) {
                cover(miniModifier)
            } else {
                AsyncImage(
                    model = coverUrl?.resize(240, 240),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = miniModifier.lookCover(),
                )
            }
        }
    }
}

// the frosted fill of the collapsed back pill; clipped and bordered by the parent so its blur target never resizes
@Composable
private fun BoxScope.BackPillGlass(glassState: GlassState, tint: State<Color>) {
    GlassPillBackground(
        state = glassState,
        blurRadius = { 28f },
        tint = Color.White.copy(alpha = 0.12f),
        foundationColor = tint.value,
        modifier = Modifier.matchParentSize()
    )
}

// title, creator, a stats line, then play, shuffle and add to library, an albums description takes the line under the creator, compact is for pages with no cover and below can hang a search capsule
@Composable
fun PlaylistHeader(
    title: String,
    creators: List<CreatorUi>,
    stats: String,
    isPlaying: Boolean,
    onPlayClick: () -> Unit,
    onShuffleClick: () -> Unit,
    modifier: Modifier = Modifier,
    isSaved: Boolean? = null,
    onSaveClick: () -> Unit = {},
    sortControl: (@Composable () -> Unit)? = null,
    description: String? = null,
    onCreatorClick: ((CreatorUi) -> Unit)? = null,
    compact: Boolean = false,
    below: (@Composable () -> Unit)? = null,
    // opens the list's own song search, from a round button beside shuffle
    onSearchClick: (() -> Unit)? = null,
    // sits at the far end of the button row, like the library pages' grid and list switch
    actionsEnd: (@Composable () -> Unit)? = null,
    // drawn in the title's place (an album's own logo or lettering); null keeps the plain title
    titleArt: (@Composable () -> Unit)? = null,
    // small rounded tags in the stats line's place (year, songs, length); null keeps the stats line
    chips: List<HeaderChip>? = null,
) {
    val playlistStyle by rememberEnumPreference(PlaylistStyleKey, defaultValue = PlaylistStyle.FLOW)
    val framedCover = LocalPlaylistFramedCover.current
    // on its side the cover is already at the left, so the block heads the songs without a band or a framed cover of its own
    val sideBySide = LocalPlaylistSideBySide.current
    val useTerminal = !sideBySide && LookTheme.detailLayout == ThemeDetailLayout.Terminal
    val useMinimal = compact || LookTheme.detailLayout == ThemeDetailLayout.Compact || (!sideBySide && !useTerminal && playlistStyle == PlaylistStyle.MINIMAL)
    val useClassic = !sideBySide && !compact && !useTerminal && !useMinimal && playlistStyle == PlaylistStyle.CLASSIC
    val useSimple = !useTerminal && LookTheme.detailLayout == ThemeDetailLayout.Mochy && playlistStyle == PlaylistStyle.SIMPLE
    val titleInk = LocalDetailInk.current ?: LookTheme.ink ?: Color.White
    val statsInk = LocalDetailMuted.current ?: LookTheme.muted ?: Color.White.copy(alpha = 0.62f)

    val pageLook = LocalDetailLook.current
    val side = pageLook?.side ?: TitleSide.LEFT
    val bigPlay = pageLook?.bigPlay == true
    val body: @Composable () -> Unit = {
        Column(
            horizontalAlignment = side.column,
            modifier = (if (side == TitleSide.LEFT) Modifier else Modifier.fillMaxWidth()).padding(
                start = PlaylistInset + 1.dp,
                end = PlaylistInset,
                bottom = 14.dp,
            )
        ) {
            if (useTerminal) {
                val frameWidth = LookTheme.outline.coerceAtLeast(1.dp)
                val frameColor = LookTheme.line ?: titleInk
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .border(frameWidth, frameColor)
                        .padding(10.dp),
                ) {
                    if (framedCover != null) {
                        Box(
                            modifier = Modifier
                                .size(92.dp)
                                .border(frameWidth, frameColor)
                                .background(LookTheme.placeholderFill(Color.Black)),
                        ) {
                            framedCover(Modifier.fillMaxSize())
                        }
                    }
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "> $title",
                            style = PlaylistCompactTitleStyle.copy(fontSize = 22.sp, lineHeight = 26.sp),
                            color = titleInk,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (creators.isNotEmpty()) {
                            Spacer(Modifier.height(3.dp))
                            CreatorRow(creators, onCreatorClick)
                        }
                        if (stats.isNotEmpty()) {
                            Spacer(Modifier.height(3.dp))
                            Text(
                                text = stats,
                                style = PlaylistStatsStyle,
                                color = statsInk,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        if (!description.isNullOrBlank()) {
                            Spacer(Modifier.height(4.dp))
                            PlaylistDescription(description)
                        }
                    }
                }
            } else {
                if (useClassic && framedCover != null) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(bottom = 22.dp),
                    ) {
                        val shape = ExactCornerShape(HomeCardCornerRadius)
                        Box(
                            modifier = Modifier
                                .size(playlistClassicCoverSize())
                                .clip(shape)
                                .background(LookTheme.placeholderFill(BoneColor))
                                .then(LookTheme.border?.let { Modifier.border(it, shape) } ?: Modifier),
                        ) {
                            framedCover(Modifier.fillMaxSize())
                        }
                    }
                }
                val titleDock = LocalTitleDock.current
                if (titleArt != null && titleDock != null) {
                    TitleDockGap(titleDock)
                } else if (titleArt != null) {
                    Box(Modifier.titleMoved(pageLook)) { titleArt() }
                } else {
                    Text(
                        text = title,
                        style = if (useSimple) PlaylistCompactTitleStyle.copy(fontSize = 34.sp, lineHeight = 38.sp, letterSpacing = (-0.015).em) else if (useMinimal) PlaylistCompactTitleStyle else PlaylistTitleStyle,
                        color = titleInk,
                        textAlign = side.text,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                // the simple page says what it is before who made it
                if (useSimple && !description.isNullOrBlank()) {
                    Spacer(Modifier.height(8.dp))
                    PlaylistDescription(description)
                }
                if (creators.isNotEmpty() && pageLook?.hideCreator != true) {
                    Spacer(Modifier.height(if (useSimple) 8.dp else 3.dp))
                    CreatorRow(creators, onCreatorClick)
                }
                if (!useSimple && !bigPlay && !description.isNullOrBlank()) {
                    Spacer(Modifier.height(5.dp))
                    PlaylistDescription(description)
                }
                if (pageLook?.hideChips == true) {
                    Unit
                } else if (!chips.isNullOrEmpty()) {
                    Spacer(Modifier.height(if (description.isNullOrBlank()) 8.dp else 10.dp))
                    HeaderChipRow(chips, statsInk, side)
                } else if (stats.isNotEmpty()) {
                    Spacer(Modifier.height(if (description.isNullOrBlank()) 3.dp else 6.dp))
                    Text(
                        text = stats,
                        style = PlaylistStatsStyle.detailFont(),
                        color = statsInk,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            Spacer(Modifier.height(16.dp))
            if (useSimple || bigPlay) {
                SimpleHeaderActions(titleInk, pageLook != null, isPlaying, onPlayClick, onShuffleClick, isSaved, onSaveClick, onSearchClick, actionsEnd)
            } else ActionsRow(side, actionsEnd) {
                PlayPill(isPlaying = isPlaying, onClick = onPlayClick)
                Spacer(Modifier.width(9.dp))
                CircleAction(
                    icon = R.drawable.shuffle,
                    contentDescription = stringResource(R.string.shuffle),
                    onClick = onShuffleClick,
                    spinOnClick = true,
                )
                if (onSearchClick != null) {
                    Spacer(Modifier.width(4.dp))
                    CircleAction(
                        icon = R.drawable.search_outline,
                        contentDescription = stringResource(R.string.search_this_list),
                        onClick = onSearchClick,
                    )
                }
                if (isSaved != null) {
                    Spacer(Modifier.width(4.dp))
                    CircleAction(
                        icon = if (isSaved) R.drawable.library_add_check else R.drawable.library_add,
                        contentDescription = stringResource(if (isSaved) R.string.pc_in_library else R.string.add_to_library),
                        onClick = onSaveClick,
                        animateIcon = true,
                    )
                }
            }
            // under the buttons, between two thin lines
            if (bigPlay && !useSimple && !useTerminal && !description.isNullOrBlank()) {
                val line = Modifier.fillMaxWidth().height(1.dp).background(titleInk.copy(alpha = 0.16f))
                Spacer(Modifier.height(16.dp))
                Box(line)
                PlaylistDescription(description, Modifier.padding(vertical = 11.dp).fillMaxWidth())
                Box(line)
            }
            if (sortControl != null) {
                Spacer(Modifier.height(12.dp))
                sortControl()
            }
            if (useSimple) {
                Spacer(Modifier.height(if (sortControl != null) 8.dp else 16.dp))
                Box(Modifier.fillMaxWidth().height(1.dp).background(titleInk.copy(alpha = 0.12f)))
            }
        }
        if (below != null) {
            Spacer(Modifier.height(4.dp))
            below()
            Spacer(Modifier.height(10.dp))
        }
    }

    if (sideBySide) {
        // the list already starts under the back button on its side, so the block needs no gap above it
        Column(modifier = modifier.fillMaxWidth()) { body() }
    } else if (useTerminal || useMinimal || useClassic) {
        Column(
            modifier = modifier
                .fillMaxWidth()
                .padding(top = playlistCompactHeaderTop())
        ) {
            body()
        }
    } else {
        val coverHeight = playlistCoverHeight()
        Box(
            modifier = modifier
                .fillMaxWidth()
                .heightIn(min = coverHeight * 0.975f),
            contentAlignment = Alignment.BottomStart,
        ) {
            Column { body() }
        }
    }
}

/**
 * a page's buttons, on the title's side, and [end] at the far right. [end] is placed first, so however big the others
 * are made it never leaves the page
 */
@Composable
internal fun ActionsRow(side: TitleSide, end: (@Composable () -> Unit)?, buttons: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit) {
    androidx.compose.ui.layout.Layout(
        content = {
            Row(verticalAlignment = Alignment.CenterVertically, content = buttons)
            Box { end?.invoke() }
        },
        modifier = Modifier.fillMaxWidth(),
    ) { parts, limits ->
        val loose = limits.copy(minWidth = 0, minHeight = 0)
        val last = parts[1].measure(loose)
        val gap = if (last.width == 0) 0 else 4.dp.roundToPx()
        val room = (limits.maxWidth - last.width - gap).coerceAtLeast(0)
        val row = parts[0].measure(loose.copy(maxWidth = room))
        val high = maxOf(row.height, last.height)
        layout(limits.maxWidth, high) {
            val x = when (side) {
                TitleSide.LEFT -> 0
                TitleSide.MIDDLE -> ((limits.maxWidth - row.width) / 2).coerceIn(0, (room - row.width).coerceAtLeast(0))
                TitleSide.RIGHT -> (room - row.width).coerceAtLeast(0)
            }
            row.placeRelative(x, (high - row.height) / 2)
            last.placeRelative(limits.maxWidth - last.width, (high - last.height) / 2)
        }
    }
}

/** the simple page's buttons: the quiet round ones at the left, shuffle and a big round play at the right */
@Composable
private fun SimpleHeaderActions(
    ink: Color,
    // a page dressed in the ReEditor keeps the play button it was given there
    dressed: Boolean,
    isPlaying: Boolean,
    onPlayClick: () -> Unit,
    onShuffleClick: () -> Unit,
    isSaved: Boolean?,
    onSaveClick: () -> Unit,
    onSearchClick: (() -> Unit)?,
    actionsEnd: (@Composable () -> Unit)?,
) {
    // see-through, so the page's colour is in them too
    CompositionLocalProvider(LocalDetailPlayTint provides (LocalDetailPlayTint.current ?: ink), LocalCircleActionSize provides 34.dp) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            if (isSaved != null) CircleAction(
                icon = if (isSaved) R.drawable.library_add_check else R.drawable.library_add,
                contentDescription = stringResource(if (isSaved) R.string.pc_in_library else R.string.add_to_library),
                onClick = onSaveClick,
                animateIcon = true,
            )
            if (isSaved != null && (onSearchClick != null || actionsEnd != null)) Box(Modifier.size(1.dp, 18.dp).background(ink.copy(alpha = 0.22f)))
            if (onSearchClick != null) CircleAction(R.drawable.search_outline, stringResource(R.string.search_this_list), onSearchClick)
            actionsEnd?.invoke()
            Spacer(Modifier.weight(1f))
            CircleAction(R.drawable.shuffle, stringResource(R.string.shuffle), onShuffleClick, spinOnClick = true, bare = true)
            if (dressed && LocalDetailLook.current?.bigPlay != true) PlayPill(isPlaying, onPlayClick) else RoundPlay(ink, isPlaying, onPlayClick)
        }
    }
}

@Composable
internal fun RoundPlay(ink: Color, isPlaying: Boolean, onClick: () -> Unit) {
    val haptics = com.mochyy.mochymusic.ui.component.LocalMochyHaptics.current
    val press = remember { MutableInteractionSource() }
    // on a dressed page it's cut, coloured and filled the way its other buttons are
    val look = LocalDetailLook.current
    val grow = look?.buttonSize ?: 1f
    val shape = if (look == null || look.shape == ButtonShape.PILL) CircleShape else RoundedCornerShape(look.shape.corner * 1.5f * grow)
    val tint = if (look == null) ink else LocalDetailPlayTint.current ?: ink
    val way = look?.fill ?: ButtonFill.SOLID
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .pressBounce(press)
            .size(48.dp * grow)
            .clip(shape)
            .background(when (way) { ButtonFill.SOLID -> tint; ButtonFill.GLASS -> tint.copy(alpha = 0.26f); ButtonFill.LINE -> Color.Transparent })
            .then(if (way == ButtonFill.SOLID) Modifier else Modifier.border(if (way == ButtonFill.LINE) 1.8.dp else 1.dp, tint.copy(alpha = if (way == ButtonFill.LINE) 1f else 0.3f), shape))
            .clickable(interactionSource = press, indication = RemoteFocus, role = Role.Button) {
                haptics.play(if (isPlaying) com.mochyy.mochymusic.ui.component.HapticCue.PAUSE else com.mochyy.mochymusic.ui.component.HapticCue.PLAY)
                onClick()
            },
    ) {
        AnimatedContent(isPlaying, transitionSpec = { glyphSwap() }, label = "roundPlayGlyph") { playing ->
            Icon(
                painterResource(if (playing) R.drawable.ic_untitled_pause else R.drawable.ic_untitled_play),
                contentDescription = stringResource(if (playing) R.string.pause else R.string.play),
                tint = when {
                    way == ButtonFill.GLASS -> ink
                    way == ButtonFill.LINE -> tint
                    tint.luminance() > 0.45f -> com.mochyy.mochymusic.ui.component.calmOnInk(tint)
                    else -> Color.White
                },
                modifier = Modifier.size(22.dp * grow),
            )
        }
    }
}

/** how big a page's round buttons are */
private val LocalCircleActionSize = androidx.compose.runtime.compositionLocalOf { 33.dp }

/** where a compact header's title starts: under the status bar and the back button's row */
@Composable
fun playlistCompactHeaderTop(): Dp =
    WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding() + 78.dp

/** a compact header's rough height, for [PlaylistDetailScaffold]'s headerHeight */
@Composable
fun playlistCompactHeaderHeight(): Dp = playlistCompactHeaderTop() + 120.dp

// the squared style's cover, most of the screen's width so it reads as the page's picture and not a thumbnail
@Composable
private fun playlistClassicCoverSize(): Dp = (LocalConfiguration.current.screenWidthDp * 0.72f).dp.coerceAtMost(340.dp)

// the squared style's header: the cover, the gap under it and the title block
@Composable
private fun playlistClassicHeaderHeight(): Dp = playlistCompactHeaderTop() + playlistClassicCoverSize() + 22.dp + 120.dp

private val PlaylistCompactTitleStyleCache = com.mochyy.mochymusic.ui.theme.headingTextStyle(
    TextStyle(fontWeight = FontWeight.Bold, fontSize = 32.sp, lineHeight = 36.sp, letterSpacing = PlaylistTracking),
)
internal val PlaylistCompactTitleStyle: TextStyle get() = PlaylistCompactTitleStyleCache.current()

// an album's description where the stats line used to be, two lines and a tap opens the rest in place, the height eases with the text so the rows below glide down
@Composable
internal fun PlaylistDescription(text: String, modifier: Modifier = Modifier) {
    var expanded by remember(text) { mutableStateOf(false) }
    var overflows by remember(text) { mutableStateOf(false) }
    Text(
        text = text,
        style = PlaylistStatsStyle.copy(fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium).detailFont(),
        color = LocalDetailMuted.current ?: Color.White.copy(alpha = 0.74f),
        textAlign = LocalDetailLook.current?.side?.text,
        maxLines = if (expanded) Int.MAX_VALUE else 2,
        overflow = TextOverflow.Ellipsis,
        onTextLayout = { if (!expanded) overflows = it.hasVisualOverflow },
        modifier = modifier
            .animateContentSize(spring(dampingRatio = 0.9f, stiffness = 420f))
            .clickable(
                enabled = overflows || expanded,
                interactionSource = null,
                indication = RemoteFocus,
            ) { expanded = !expanded },
    )
}

// play and pause swap with a pop once toggled, skipping dual animatedcontent trees on the first mount frame
@Composable
internal fun PlayPill(isPlaying: Boolean, onClick: () -> Unit) {
    val haptics = com.mochyy.mochymusic.ui.component.LocalMochyHaptics.current
    val interaction = remember { MutableInteractionSource() }
    val look = LocalDetailLook.current
    val grow = look?.buttonSize ?: 1f
    val shape = RoundedCornerShape((look?.shape?.corner ?: 17.dp) * grow)
    val tint = LocalDetailPlayTint.current
    val way = look?.fill ?: ButtonFill.SOLID
    val fill by animateColorAsState(
        when (way) {
            ButtonFill.SOLID -> tint ?: PillFill
            ButtonFill.GLASS -> (tint ?: Color.White).copy(alpha = 0.26f)
            ButtonFill.LINE -> Color.Transparent
        },
        tween(600),
        label = "playPillFill",
    )
    val ink by animateColorAsState(
        when {
            way == ButtonFill.GLASS -> LocalDetailInk.current ?: Color.White
            way == ButtonFill.LINE -> tint ?: Color.White
            tint == null -> PillContent
            // a colour picked by hand can be a bright one, which wants dark words
            look?.pickedTint == true && tint.luminance() > 0.45f -> Color.Black
            else -> Color.White
        },
        tween(600),
        label = "playPillInk",
    )
    val contentTint = if (LookTheme.pureOutline) LookTheme.ink ?: Color.White else ink
    val initialPlaying = remember { isPlaying }
    var everToggled by remember { mutableStateOf(false) }
    if (isPlaying != initialPlaying && !everToggled) everToggled = true
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .pressBounce(interaction)
            .height(33.dp * grow)
            .clip(shape)
            .lookFill(fill, shape)
            .then(
                when (way) {
                    ButtonFill.SOLID -> Modifier
                    ButtonFill.GLASS -> Modifier.border(1.dp, (tint ?: Color.White).copy(alpha = 0.3f), shape)
                    ButtonFill.LINE -> Modifier.border(1.8.dp, tint ?: Color.White, shape)
                },
            )
            .clickable(interactionSource = interaction, indication = RemoteFocus) {
                haptics.play(if (isPlaying) com.mochyy.mochymusic.ui.component.HapticCue.PAUSE else com.mochyy.mochymusic.ui.component.HapticCue.PLAY)
                onClick()
            }
            .then(if (everToggled) Modifier.animateContentSize(spring(dampingRatio = 0.7f, stiffness = 500f)) else Modifier)
            .padding(start = 21.dp * grow, end = 17.dp * grow)
    ) {
        if (everToggled) {
            AnimatedContent(
                targetState = isPlaying,
                transitionSpec = { glyphSwap() },
                label = "playPillGlyph",
            ) { playing ->
                Icon(
                    painter = painterResource(if (playing) R.drawable.ic_untitled_pause else R.drawable.ic_untitled_play),
                    contentDescription = null,
                    tint = contentTint,
                    modifier = Modifier.size(15.dp * grow),
                )
            }
            Spacer(Modifier.width(9.dp))
            AnimatedContent(
                targetState = isPlaying,
                transitionSpec = { labelSwap() },
                label = "playPillLabel",
            ) { playing ->
                Text(
                    text = stringResource(if (playing) R.string.pause else R.string.play),
                    style = PillLabelStyle.let { if (grow == 1f) it else it.copy(fontSize = it.fontSize * grow) },
                    color = contentTint,
                )
            }
        } else {
            Icon(
                painter = painterResource(if (isPlaying) R.drawable.ic_untitled_pause else R.drawable.ic_untitled_play),
                contentDescription = null,
                tint = contentTint,
                modifier = Modifier.size(15.dp * grow),
            )
            Spacer(Modifier.width(9.dp))
            Text(
                text = stringResource(if (isPlaying) R.string.pause else R.string.play),
                style = PillLabelStyle.let { if (grow == 1f) it else it.copy(fontSize = it.fontSize * grow) },
                color = contentTint,
            )
        }
    }
}

// round header buttons squish on press, spinning shuffle on click and only mounting animatedcontent for icons that actually swap
@Composable
internal fun CircleAction(
    icon: Int,
    contentDescription: String,
    onClick: () -> Unit,
    spinOnClick: Boolean = false,
    animateIcon: Boolean = false,
    /** the icon alone, a little bigger, with nothing behind it */
    bare: Boolean = false,
) {
    val grow = LocalDetailLook.current?.buttonSize ?: 1f
    val base = LocalCircleActionSize.current
    val size = base * grow
    val glyph = (if (bare) 21.dp else if (base > 33.dp) 18.dp else 17.dp) * grow
    val haptics = com.mochyy.mochymusic.ui.component.LocalMochyHaptics.current
    val interaction = remember { MutableInteractionSource() }
    val spin = if (spinOnClick) remember { Animatable(0f) } else null
    val scope = if (spinOnClick) rememberCoroutineScope() else null
    val see = LocalDetailPlayTint.current != null
    val pageInk = LocalDetailInk.current ?: Color.White
    val shape = LocalDetailLook.current?.let { RoundedCornerShape(it.shape.corner * grow) } ?: CircleShape
    val fill by animateColorAsState(if (see) (if (simplePages) Color.Black.copy(alpha = 0.2f) else pageInk.copy(alpha = 0.13f)) else PillFill, tween(600), label = "circleFill")
    val ink by animateColorAsState(if (see) pageInk else PillContent, tween(600), label = "circleInk")
    val contentTint = if (LookTheme.pureOutline) LookTheme.ink ?: Color.White else ink
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .pressBounce(interaction)
            .size(size)
            .clip(shape)
            .then(if (bare) Modifier else Modifier.lookFill(fill, shape))
            .clickable(interactionSource = interaction, indication = RemoteFocus) {
                haptics.play(if (spin != null) com.mochyy.mochymusic.ui.component.HapticCue.CONFIRM else com.mochyy.mochymusic.ui.component.HapticCue.TAP)
                if (spin != null && scope != null) {
                    scope.launch {
                        spin.snapTo(0f)
                        spin.animateTo(1f, tween(520, easing = FastOutSlowInEasing))
                    }
                }
                onClick()
            }
    ) {
        if (animateIcon) {
            AnimatedContent(
                targetState = icon,
                transitionSpec = { glyphSwap() },
                label = "circleActionIcon",
            ) { res ->
                Icon(
                    painter = painterResource(res),
                    contentDescription = contentDescription,
                    tint = contentTint,
                    modifier = Modifier
                        .size(glyph)
                        .then(if (spin != null) Modifier.graphicsLayer { rotationZ = spin.value * 360f } else Modifier),
                )
            }
        } else {
            Icon(
                painter = painterResource(icon),
                contentDescription = contentDescription,
                tint = contentTint,
                modifier = Modifier
                    .size(glyph)
                    .then(if (spin != null) Modifier.graphicsLayer { rotationZ = spin.value * 360f } else Modifier),
            )
        }
    }
}

/** an icon swap: the new one springs up from small while the old one shrinks away */
private fun <S> AnimatedContentTransitionScope<S>.glyphSwap(): ContentTransform =
    (scaleIn(initialScale = 0.4f, animationSpec = spring(dampingRatio = 0.5f, stiffness = 700f)) + fadeIn(tween(120)))
        .togetherWith(scaleOut(targetScale = 0.4f, animationSpec = tween(110)) + fadeOut(tween(90)))
        .using(SizeTransform(clip = false))

/** a label swap: the new word rises in as the old one lifts out */
private fun <S> AnimatedContentTransitionScope<S>.labelSwap(): ContentTransform =
    (slideInVertically(spring(dampingRatio = 0.75f, stiffness = 600f)) { it / 2 } + fadeIn(tween(140)))
        .togetherWith(slideOutVertically(tween(120)) { -it / 2 } + fadeOut(tween(100)))
        .using(SizeTransform(clip = false))

/** creator avatars side by side, overlapping when there's more than one */
@Composable
private fun CreatorRow(creators: List<CreatorUi>, onClick: ((CreatorUi) -> Unit)? = null) {
    val shown = creators.take(3)
    val avatar = 16.dp
    val step = 11.dp
    Row(
        verticalAlignment = Alignment.CenterVertically,
        // the lead creator opens; an album by several artists leads with the first of them
        modifier = if (onClick != null) {
            Modifier
                .clip(RoundedCornerShape(8.dp))
                .clickable { onClick(creators.first()) }
        } else {
            Modifier
        },
    ) {
        Box(modifier = Modifier.size(width = avatar + step * (shown.size - 1), height = avatar)) {
            shown.forEachIndexed { index, creator ->
                CreatorAvatar(
                    creator = creator,
                    size = avatar,
                    modifier = Modifier
                        .offset(x = step * index)
                        .zIndex((shown.size - index).toFloat())
                )
            }
        }
        Spacer(Modifier.width(6.dp))
        Text(
            text = when (creators.size) {
                1 -> creators[0].name
                2 -> stringResource(R.string.sweep_ui1_creators_two, creators[0].name, creators[1].name)
                else -> stringResource(
                    R.string.sweep_ui1_creators_more,
                    creators[0].name,
                    creators[1].name,
                    creators.size - 2,
                )
            },
            style = PlaylistCreatorStyle.detailFont(),
            color = LocalDetailInk.current?.copy(alpha = 0.9f) ?: Color.White.copy(alpha = 0.88f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun CreatorAvatar(creator: CreatorUi, size: Dp, modifier: Modifier = Modifier) {
    val looked = rememberArtistThumbnail(
        artistId = creator.artistId.takeIf { creator.avatarUrl == null },
        artistName = creator.name,
    )
    val url = creator.avatarUrl ?: looked.value
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.28f))
            .border(1.dp, Color.White.copy(alpha = 0.7f), CircleShape)
    ) {
        if (url != null) {
            AsyncImage(
                model = url.resize(120, 120),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.lookCover().fillMaxSize(),
            )
        } else {
            Text(
                text = creator.name.take(1).uppercase(),
                style = PlaylistStatsStyle.copy(fontSize = 8.sp, fontWeight = FontWeight.Bold),
                color = Color.White,
            )
        }
    }
}

/** the "last added ⌄" label under the buttons; opens a small menu of sort orders */
@Composable
fun <T : Enum<T>> PlaylistSortControl(
    current: T,
    descending: Boolean,
    options: List<T>,
    label: @Composable (T) -> String,
    onSelect: (T) -> Unit,
    onToggleDirection: () -> Unit,
    showDirection: (T) -> Boolean = { true },
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .clickable { expanded = true }
                .padding(vertical = 4.dp)
        ) {
            val sortInk = LookTheme.ink ?: Color.White
            val sortMuted = LookTheme.muted ?: Color.White.copy(alpha = 0.72f)
            Text(
                text = label(current).lowercase(),
                style = PlaylistStatsStyle.copy(fontSize = 12.sp),
                color = sortMuted,
            )
            com.mochyy.mochymusic.ui.component.LookChevronIcon(
                expanded = showDirection(current) && !descending,
                tint = sortMuted,
                modifier = Modifier.size(16.dp),
            )
        }
        if (expanded) {
            val menuInk = LookTheme.ink ?: Color.White
            val menuMuted = LookTheme.muted ?: Color.White.copy(alpha = 0.7f)
            LookDropdownMenu(
                expanded = true,
                onDismissRequest = { expanded = false },
                defaultShape = RoundedCornerShape(18.dp),
                defaultContainerColor = Color(0xFF1E1F23),
            ) {
                options.forEach { option ->
                    DropdownMenuItem(
                        text = {
                            Text(
                                text = label(option),
                                style = TrackTitleStyle,
                                color = if (option == current) menuInk else menuMuted,
                            )
                        },
                        trailingIcon = if (option == current && showDirection(option)) {
                            {
                                Icon(
                                    painter = painterResource(R.drawable.expand_more),
                                    contentDescription = stringResource(if (descending) R.string.pc_sort_descending else R.string.pc_sort_ascending),
                                    tint = menuInk,
                                    modifier = Modifier
                                        .size(18.dp)
                                        .graphicsLayer { rotationZ = if (descending) 0f else 180f }
                                )
                            }
                        } else null,
                        onClick = {
                            if (option == current) onToggleDirection() else onSelect(option)
                            expanded = false
                        },
                    )
                }
            }
        }
    }
}

/** a song row as drawn in the Figma playlist: 39dp cover, two lines, the dots on the right */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PlaylistTrackRow(
    thumbnailUrl: String?,
    title: String,
    subtitle: String,
    isActive: Boolean,
    isPlaying: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    onMenuClick: () -> Unit,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
    /** an artist's row: a round photo instead of the rounded square */
    coverShape: androidx.compose.ui.graphics.Shape = TrackShape,
    /** applied to the cover itself, e.g. to open an album growing out of it */
    coverModifier: Modifier = Modifier,
    /** a song's id: marks the row when the song is downloaded or an imported file */
    songId: String? = null,
    metadata: (() -> com.mochyy.mochymusic.models.MediaMetadata)? = null,
    /** picked while selecting: the row sits on a soft band */
    selected: Boolean = false,
    /** Optional like action; hidden when a selection-mode trailing control is present. */
    liked: Boolean? = null,
    onLikeClick: (() -> Unit)? = null,
    /** something small just before the heart, like an album's star rating; hidden while selecting */
    beforeLike: (@Composable () -> Unit)? = null,
    /** its place on the album, for a page that lists its songs by number */
    number: Int? = null,
) {
    val look = LocalDetailLook.current
    val rows = look?.rows ?: RowStyle.COVERS
    val pageInk = LocalDetailInk.current ?: Color.White
    // only allocate selection animatable and coroutine scope once a row is actually selected
    var everSelected by remember { mutableStateOf(selected) }
    if (selected && !everSelected) everSelected = true
    val bandModifier = if (everSelected) {
        val band = com.mochyy.mochymusic.ui.utils.animateFloatOnChange(if (selected) 1f else 0f, tween(180))
        Modifier.selectedRowBand { band.value }
    } else {
        Modifier
    }
    val pick = if (metadata != null) Modifier.selectableSong(songId, song = metadata)
        else Modifier.songRow(songId, title, subtitle, thumbnailUrl)
    val trackHaptics = com.mochyy.mochymusic.ui.component.LocalMochyHaptics.current
    // Keep album rows as compact as the other tracks while giving the heart a 48dp tap target.
    val hearted = liked != null && onLikeClick != null && look?.hideHearts != true
    val verticalPadding = (if (trailing == null && hearted) 5.dp else 9.dp) + 10.dp * (look?.rowSpace ?: 0f)
    // a dressed page can cut the songs' covers its own way; an artist's round photo stays round
    val thumbSize = (if (simplePages) 48.dp else 39.dp) * (look?.thumbSize ?: 1f)
    val thumbShape = when (look?.thumb?.takeIf { coverShape == TrackShape }) {
        null -> coverShape
        ThumbShape.SOFT -> if (look.thumbSize == 1f) coverShape else RoundedCornerShape(9.dp * look.thumbSize)
        ThumbShape.SQUARE -> RectangleShape
        ThumbShape.ROUND -> CircleShape
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .then(
                if (rows != RowStyle.CARDS) Modifier else Modifier
                    .padding(vertical = 3.dp)
                    .drawBehind {
                        val left = (PlaylistInset - 12.dp).toPx()
                        drawRoundRect(
                            pageInk.copy(alpha = 0.07f),
                            topLeft = Offset(left, 0f),
                            size = Size(size.width - left - 12.dp.toPx(), size.height),
                            cornerRadius = CornerRadius(18.dp.toPx()),
                        )
                    },
            )
            .then(
                if (look?.rowLines != true || rows == RowStyle.CARDS) Modifier else Modifier.drawBehind {
                    val left = PlaylistInset.toPx()
                    drawRect(pageInk.copy(alpha = 0.12f), Offset(left, size.height - 1.dp.toPx()), Size(size.width - left - 24.dp.toPx(), 1.dp.toPx()))
                },
            )
            .then(bandModifier)
            .then(pick)
            .combinedClickable(
                interactionSource = null,
                indication = TrackHighlight,
                onClick = {
                    trackHaptics.play(com.mochyy.mochymusic.ui.component.HapticCue.TAP)
                    onClick()
                },
                onLongClick = {
                    trackHaptics.play(com.mochyy.mochymusic.ui.component.HapticCue.LONG_PRESS)
                    onLongClick()
                },
            )
            .padding(start = PlaylistInset, end = 24.dp, top = verticalPadding, bottom = verticalPadding)
    ) {
        if (rows == RowStyle.COVERS || rows == RowStyle.CARDS) {
            Box(
                modifier = Modifier
                    .size(thumbSize)
                    .then(coverModifier)
                    .background(BoneColor, thumbShape)
            ) {
                ItemThumbnail(
                    thumbnailUrl = thumbnailUrl,
                    isActive = isActive,
                    isPlaying = isPlaying,
                    shape = thumbShape,
                    imageSizePx = 256,
                    modifier = Modifier.fillMaxSize(),
                )
            }
        } else if (rows == RowStyle.NUMBERS || isActive) {
            Box(Modifier.size(width = 34.dp, height = 39.dp), contentAlignment = Alignment.CenterStart) {
                if (isActive) {
                    com.mochyy.mochymusic.ui.component.PlayingIndicator(color = pageInk, modifier = Modifier.height(16.dp), bars = 4)
                } else {
                    Text(
                        text = number?.toString().orEmpty(),
                        style = TrackTitleStyle.copy(fontSize = 20.sp, lineHeight = 22.sp, fontWeight = FontWeight.Black).detailFont(),
                        color = pageInk.copy(alpha = 0.45f),
                        maxLines = 1,
                    )
                }
            }
        }
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(start = if (rows == RowStyle.WORDS || rows == RowStyle.NUMBERS) 0.dp else 11.dp, end = 11.dp)
        ) {
            com.mochyy.mochymusic.ui.component.TitleWithMarks(
                text = title,
                songId = songId,
                style = TrackTitleStyle.let { if (rows == RowStyle.WORDS) it.copy(fontSize = 17.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold) else it }.detailFont(),
                color = (LocalDetailInk.current ?: Color.White).copy(alpha = if (isActive) 1f else 0.94f),
            )
            if (look?.hideRowArtist != true) Text(
                text = subtitle,
                style = TrackSubtitleStyle.detailFont(),
                color = LocalDetailMuted.current ?: Color.White.copy(alpha = 0.55f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        if (trailing == null && beforeLike != null && look?.hideStars != true) beforeLike()
        if (trailing == null && hearted && liked != null && onLikeClick != null) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(48.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button) {
                        trackHaptics.play(if (liked) com.mochyy.mochymusic.ui.component.HapticCue.UNLIKE else com.mochyy.mochymusic.ui.component.HapticCue.LIKE)
                        onLikeClick()
                    },
            ) {
                Icon(
                    painter = painterResource(if (liked) R.drawable.favorite else R.drawable.favorite_border),
                    contentDescription = stringResource(if (liked) R.string.action_remove_like else R.string.action_like),
                    tint = if (liked) MaterialTheme.colorScheme.error else pageInk.copy(alpha = 0.65f),
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        if (trailing != null) {
            trailing()
        } else {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .clickable {
                        trackHaptics.play(com.mochyy.mochymusic.ui.component.HapticCue.TAP)
                        onMenuClick()
                    }
            ) {
                Icon(
                    painter = painterResource(if (simplePages) R.drawable.more_vert else R.drawable.more_horiz),
                    contentDescription = stringResource(R.string.more_options),
                    tint = pageInk.copy(alpha = 0.78f),
                    modifier = Modifier.size(20.dp),
                )
            }
        }
    }
}

/** stand-in rows while the songs are still loading */
@Composable
fun PlaylistTrackBones(rows: Int = 7) {
    BonesHost(modifier = Modifier.fillMaxWidth()) {
        repeat(rows) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier.padding(start = PlaylistInset, top = 9.dp, bottom = 9.dp)
            ) {
                Bone(width = 39.dp, height = 39.dp, shape = TrackShape)
                Spacer(Modifier.width(11.dp))
                Column {
                    Bone(width = 78.dp, height = 13.dp)
                    Spacer(Modifier.height(4.dp))
                    Bone(width = 45.dp, height = 9.dp)
                }
            }
        }
    }
}

/** the receipt-style footer: N SONGS · E N D  O F  L I N E · N MINUTES between two rules */
@Composable
fun PlaylistEndOfLine(
    songCount: Int,
    totalSeconds: Int,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = PlaylistInset)
            .padding(top = 18.dp, bottom = 6.dp)
    ) {
        ReceiptRule()
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .height(25.dp)
        ) {
            Text(
                text = pluralStringResource(R.plurals.pc_detail_songs, songCount, songCount).uppercase(),
                style = ReceiptSmallStyle,
                color = (LocalDetailInk.current ?: Color.White).copy(alpha = 0.6f),
                maxLines = 1,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = stringResource(R.string.pc_detail_end_of_line),
                style = ReceiptCenterStyle,
                color = (LocalDetailInk.current ?: Color.White).copy(alpha = 0.78f),
                maxLines = 1,
                textAlign = TextAlign.Center,
            )
            val minutes = (totalSeconds + 30) / 60
            Text(
                text = pluralStringResource(R.plurals.pc_detail_minutes, minutes, minutes).uppercase(),
                style = ReceiptSmallStyle,
                color = (LocalDetailInk.current ?: Color.White).copy(alpha = 0.6f),
                maxLines = 1,
                textAlign = TextAlign.End,
                modifier = Modifier.weight(1f),
            )
        }
        ReceiptRule()
    }
}

@Composable
private fun ReceiptRule() {
    val ink = LocalDetailInk.current ?: Color.White
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(1.dp)
            .drawBehind {
                drawLine(
                    color = ink.copy(alpha = 0.24f),
                    start = Offset(0f, size.height / 2f),
                    end = Offset(size.width, size.height / 2f),
                    strokeWidth = 0.75.dp.toPx(),
                )
            }
    )
}

/** header for the sections after the list, like "Featured Artist >" */
@Composable
fun PlaylistSectionTitle(
    title: String,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    showChevron: Boolean = true,
) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .padding(start = PlaylistInset - 4.dp, end = PlaylistInset)
            .clip(RoundedCornerShape(10.dp))
            .clickable(enabled = onClick != null) { onClick?.invoke() }
            .padding(horizontal = 4.dp, vertical = 4.dp)
    ) {
        Text(text = title, style = SectionTitleStyle.detailFont(), color = LocalDetailInk.current ?: Color.White, maxLines = 1)
        if (showChevron) {
            Spacer(Modifier.width(6.dp))
            Icon(
                painter = painterResource(R.drawable.ic_chevron_right),
                contentDescription = null,
                tint = (LocalDetailInk.current ?: Color.White).copy(alpha = 0.6f),
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

/** big round artist photos under the list, most featured first */
@Composable
fun FeaturedArtistsRow(
    artists: List<FeaturedArtistUi>,
    onArtistClick: (FeaturedArtistUi) -> Unit,
    modifier: Modifier = Modifier,
    title: String = stringResource(R.string.pc_featured_artist),
    onTitleClick: (() -> Unit)? = null,
    showChevron: Boolean = true,
) {
    Column(modifier = modifier.fillMaxWidth()) {
        PlaylistSectionTitle(title = title, onClick = onTitleClick, showChevron = showChevron)
        Spacer(Modifier.height(9.dp))
        LazyRow(
            contentPadding = PaddingValues(horizontal = PlaylistInset),
            horizontalArrangement = Arrangement.spacedBy(15.dp),
        ) {
            items(items = artists, key = { it.id }) { artist ->
                val looked = rememberArtistThumbnail(artist.id.takeIf { artist.thumbnailUrl == null }, artist.name)
                val thumbnail = artist.thumbnailUrl ?: looked.value
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier
                        .width(95.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .clickable { onArtistClick(artist) }
                ) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(95.dp)
                            .clip(CircleShape)
                            .background(BoneColor)
                    ) {
                        val url = thumbnail
                        if (url != null) {
                            AsyncImage(
                                model = url.resize(300, 300),
                                contentDescription = null,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.lookCover().fillMaxSize(),
                            )
                        } else {
                            Icon(
                                painter = painterResource(R.drawable.person),
                                contentDescription = null,
                                tint = Color.White.copy(alpha = 0.6f),
                                modifier = Modifier.size(38.dp),
                            )
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    Text(
                        text = artist.name,
                        style = TrackTitleStyle.copy(fontSize = 13.sp),
                        color = (LocalDetailInk.current ?: Color.White).copy(alpha = 0.88f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

// artist photos already found this session, so re-opening a playlist doesn't hit the network again
private val artistThumbnailCache = ConcurrentHashMap<String, String>()

/** an artist's photo: memory, then the database, then YouTube (and remembered in the database) */
@Composable
fun rememberArtistThumbnail(artistId: String?, artistName: String): State<String?> {
    val database = LocalDatabase.current
    val state = remember(artistId) { mutableStateOf(artistId?.let { artistThumbnailCache[it] }) }
    LaunchedEffect(artistId) {
        val id = artistId ?: return@LaunchedEffect
        if (state.value != null) return@LaunchedEffect
        val url = withContext(Dispatchers.IO) {
            database.artist(id).firstOrNull()?.artist?.thumbnailUrl
                ?: CatalogBackend.artist(id).getOrNull()?.artist?.thumbnail?.also { fetched ->
                    database.query {
                        insert(ArtistEntity(id = id, name = artistName, thumbnailUrl = fetched))
                    }
                }
        }
        if (url != null) {
            artistThumbnailCache[id] = url
            state.value = url
        }
    }
    return state
}

/** one small rounded tag under a header's title: an optional icon and a few words */
@androidx.compose.runtime.Immutable
data class HeaderChip(val text: String, @androidx.annotation.DrawableRes val icon: Int? = null)

@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun HeaderChipRow(chips: List<HeaderChip>, ink: Color, side: TitleSide = TitleSide.LEFT) {
    val glass = LocalDetailInk.current ?: Color.White
    val way = LocalDetailLook.current?.chips ?: ChipStyle.GLASS
    val words = if (way != ChipStyle.SOLID) ink else if (glass.luminance() > 0.45f) Color(0xFF141414) else Color.White
    androidx.compose.foundation.layout.FlowRow(
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp, side.column),
        verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp),
    ) {
        chips.forEach { chip ->
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .then(
                        when (way) {
                            ChipStyle.GLASS -> Modifier.background(glass.copy(alpha = 0.10f)).border(1.dp, glass.copy(alpha = 0.10f), RoundedCornerShape(8.dp))
                            ChipStyle.SOLID -> Modifier.background(glass.copy(alpha = 0.92f))
                            ChipStyle.LINE -> Modifier.border(1.2.dp, glass.copy(alpha = 0.55f), RoundedCornerShape(8.dp))
                            ChipStyle.PLAIN -> Modifier
                        },
                    )
                    .padding(horizontal = if (way == ChipStyle.PLAIN) 3.dp else 8.dp, vertical = 4.dp),
            ) {
                if (chip.icon != null) {
                    Icon(
                        painter = painterResource(chip.icon),
                        contentDescription = null,
                        tint = words,
                        modifier = Modifier.size(12.dp),
                    )
                    Spacer(Modifier.width(4.dp))
                }
                Text(text = chip.text, style = PlaylistStatsStyle.detailFont(), color = words, maxLines = 1)
            }
        }
    }
}


/**
 * the album's logo or styled title, riding up into the bar as the big one scrolls off: it rises, grows into place and
 * sharpens in a soft glass pill, and slips back down into the page when you scroll back up
 */
@Composable
private fun TitlePill(morph: () -> Float, art: @Composable () -> Unit) {
    val shown by remember { derivedStateOf { morph() > 0.02f } }
    if (!shown) return
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .graphicsLayer {
                val m = morph().coerceIn(0f, 1f)
                // eased so it lands with a little settle instead of sliding linearly
                val e = 1f - (1f - m) * (1f - m)
                alpha = e
                val sc = 0.72f + 0.28f * e
                scaleX = sc
                scaleY = sc
                translationY = (1f - e) * 26.dp.toPx()
            }
            .height(36.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.28f))
            .border(1.dp, Color.White.copy(alpha = 0.16f), CircleShape)
            .padding(horizontal = 14.dp),
    ) { art() }
}
