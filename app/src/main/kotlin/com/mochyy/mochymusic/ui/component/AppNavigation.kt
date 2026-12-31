// AppNavigation.kt

package com.mochyy.mochymusic.ui.component

import kotlin.math.roundToInt
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.layout.layout
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavController
import androidx.navigation.NavGraph.Companion.findStartDestination
import com.mochyy.mochymusic.ui.motion.MotionGroup
import com.mochyy.mochymusic.ui.motion.tween
import com.mochyy.mochymusic.ui.overlay.overlayEdge
import com.mochyy.mochymusic.ui.screens.Screens
import androidx.compose.runtime.getValue
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.size
import com.mochyy.mochymusic.LocalGlassState
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.theme.LookShapes
import com.mochyy.mochymusic.ui.theme.RoundedCornerShape
import com.mochyy.mochymusic.ui.theme.squarable

@Immutable
private data class NavItemState(
    val isSelected: Boolean,
    val iconRes: Int
)

// navigates to a top level tab exactly the way the navigation bar does, anything jumping to a tab from inside another tab must use this because a plain navigate pushes the page onto the tab you were on and tapping home then restores it, landing you on settings
fun NavController.navigateToTab(route: String) {
    navigate(route) {
        popUpTo(graph.findStartDestination().id) {
            saveState = true
        }
        launchSingleTop = true
        restoreState = true
    }
}

// a tap on a tab, another tab switches to it on the page you left it on, the tab you're in goes back to its own page from deeper pages, and already there the page scrolls to its top
fun NavController.onTabTapped(screen: Screens, isSelectedTab: Boolean, scrollToTop: () -> Unit) {
    if (!isSelectedTab) {
        navigateToTab(screen.route)
        return
    }
    if (currentDestination?.route == screen.route) {
        currentBackStackEntry?.savedStateHandle?.set("scrollToTop", true)
        scrollToTop()
        return
    }
    if (!popBackStack(screen.route, inclusive = false)) navigateToTab(screen.route)
}

@Stable
private fun isRouteSelected(currentRoute: String?, screenRoute: String, navigationItems: List<Screens>): Boolean {
    if (currentRoute == null) return false
    if (currentRoute == screenRoute) return true
    return navigationItems.any { it.route == screenRoute } &&
           currentRoute.startsWith("$screenRoute/")
}

private val RouteOwners: List<Pair<String, String>> = listOf(
    "search/" to "search_input",
    "genre/" to "search_input",
    "youtube_browse/" to "search_input",
    "browse/" to "search_input",
    "library/" to "library",
    "cipher_settings" to "settings",
    "playback_diagnostics" to "settings",
    "mochy_settings" to "settings",
    "general_settings" to "settings",
    "playback_settings" to "settings",
    "now_playing_settings" to "settings",
    "experimental_settings" to "settings",
    "developer_space" to "settings",
    "developer_playground" to "settings",
    "storage_settings" to "settings",
    "import_sync" to "settings",
    "import_providers" to "settings",
    "import_tunemymusic" to "settings",
    "import_progress" to "settings",
    "youtube_sync" to "settings",
    "account_import/" to "settings",
    "equalizer" to "settings",
)

private fun owningTabRoute(currentRoute: String?, navigationItems: List<Screens>): String? {
    if (currentRoute == null) return null
    navigationItems.firstOrNull { isRouteSelected(currentRoute, it.route, navigationItems) }
        ?.let { return it.route }
    RouteOwners.firstOrNull { (prefix, _) ->
        currentRoute == prefix || currentRoute.startsWith(prefix)
    }?.let { return it.second }

    // catch all so the route owners list doesn't have to stay exhaustive, every settings sub screen belongs to the settings tab, only a fallback since the back stack decides when it has a tab page in it
    if (currentRoute.endsWith("_settings") || currentRoute.startsWith("settings")) return "settings"
    return null
}

// the route this page was opened with, its arguments filled in, so album/{albumId} is the album that's on
@Suppress("DEPRECATION")
fun NavBackStackEntry.openedRoute(): String? =
    destination.route?.substringBefore('?')?.replace(RouteArgument) { arguments?.get(it.groupValues[1])?.toString().orEmpty() }

private val RouteArgument = Regex("\\{(\\w+)\\}")

// the tab the page on screen belongs to, the nearest tab page under it in the back stack, remembering the last tab from the route alone kept the wrong tab lit for pages no tab claims and reset to home wehn the bar left the screen
fun owningTab(backStack: List<NavBackStackEntry>, navigationItems: List<Screens>): String {
    val tabRoutes = navigationItems.mapTo(HashSet()) { it.route }
    backStack.asReversed().firstOrNull { it.destination.route in tabRoutes }
        ?.destination?.route
        ?.let { return it }
    // a stack without a tab page under it (a deep link): go by the route, else the first tab
    return owningTabRoute(backStack.lastOrNull()?.destination?.route, navigationItems)
        ?: navigationItems.firstOrNull()?.route.orEmpty()
}

// which tab each page belongs to kept by entry so a page that already left the stack can stil be placed, the tab slide reads this so an album open in the library slides like the library
class TabOwnership(private val navigationItems: List<Screens>) {
    private val tabRoutes = navigationItems.map { it.route }
    private val owners = HashMap<String, String>()

    fun update(backStack: List<NavBackStackEntry>) {
        var owner: String? = null
        backStack.forEach { entry ->
            val route = entry.destination.route
            if (route != null && route in tabRoutes) owner = route
            owner?.let { owners[entry.id] = it }
        }
        // saved tab stacks keep their entries' ids, so only trim when it has clearly grown stale
        if (owners.size > 400) {
            val live = backStack.mapTo(HashSet()) { it.id }
            owners.keys.retainAll(live)
        }
    }

    /** the tab's position in the bar, or -1 when nothing places it */
    fun indexOf(entry: NavBackStackEntry, backStack: List<NavBackStackEntry>): Int {
        update(backStack)
        val owner = owners[entry.id] ?: entry.destination.route?.takeIf { it in tabRoutes }
            ?: owningTabRoute(entry.destination.route, navigationItems)
        return tabRoutes.indexOf(owner)
    }
}

/** The bar itself, a stadium the mini player's 64dp matches. */
internal val NavBarHeight = 64.dp
/** the round button the bar folds into */
internal val FoldedNavSize = 54.dp
internal val NavBarShape by squarable { RoundedCornerShape(50) }

/** How bright an unlit tab's icon is. */
private const val UnlitIconAlpha = 0.7f

@Composable
fun AppNavigationBar(
    navigationItems: List<Screens>,
    currentRoute: String?,
    /** from [owningTab]: the tab the page on screen belongs to */
    selectedTabRoute: String,
    onItemClick: (Screens, Boolean) -> Unit,
    modifier: Modifier = Modifier,
    /** what listens to touches on the bar: on the glass itself, since the box round it stays full width and would take the taps meant for the mini player folded in beside the button */
    touchGuard: Modifier = Modifier,
    pureBlack: Boolean = false,
    slimNav: Boolean = false,
    /** a second quick tap on Search: straight into typing */
    onSearchDoubleTap: (() -> Unit)? = null,
    /** "module/page" while one of a module's pages is on screen, so a look's bar can light its tab */
    currentPage: String? = null,
    /** opens a look's own tab page */
    onOpenRoute: (String) -> Unit = {},
    /** one page back, for a look's bar with a back button in it */
    onBack: () -> Unit = {},
    /** the player is over the app, so a look's moving bar can rest */
    obscured: () -> Boolean = { false },
    /** a look with a nav bar of its own draws it in this one's place */
    moduleBar: com.mochyy.mochymusic.modules.skin.ActiveBar? = com.mochyy.mochymusic.modules.skin.ActiveSkin.bar,
) {
    if (moduleBar != null) {
        ModuleNavBar(
            active = moduleBar,
            navigationItems = navigationItems,
            selectedTabRoute = selectedTabRoute,
            currentRoute = currentRoute,
            currentPage = currentPage,
            onItemClick = onItemClick,
            onOpenRoute = onOpenRoute,
            onBack = onBack,
            onSearchDoubleTap = onSearchDoubleTap,
            pureBlack = pureBlack,
            obscured = obscured,
            modifier = modifier.then(touchGuard),
        )
        return
    }
    val glassState = LocalGlassState.current ?: remember { GlassState() }
    val accentWash = rememberChromeAccentWash()
    val selectedIndex = navigationItems.indexOfFirst { it.route == selectedTabRoute }
    val tabCount = navigationItems.size
    val pill = rememberNavPill(selectedIndex)
    // a look's glass can draw its own edge and its own pill, and then mochy leaves its hairline, shadow or highlight out
    val moduleGlass = rememberChromeModuleGlass()
    val density = LocalDensity.current
    val glassPill = remember(pill, tabCount, density) {
        { bar: Size -> pill.forGlass(bar, with(density) { NavRowPadding.toPx() }, tabCount, density) }
    }

    // scrolling down with a song on folds the bar into one round button showing the tab you're on, beside the mini player
    val chrome = LocalChromeScrollCollapse.current?.takeIf { it.follows }
    val fold: () -> Float = remember(chrome) { { chrome?.fold?.value ?: 0f } }
    val folded by remember(chrome) { derivedStateOf { fold() > 0.5f } }
    val foldedPx = with(density) { FoldedNavSize.toPx() }
    val fullWidth = remember { IntArray(1) }
    val rowPaddingPx = with(density) { NavRowPadding.toPx() }
    // the lens has no place on a bar that's folding
    val foldingPill = remember(glassPill, fold) { { bar: Size -> if (fold() > 0.01f) null else glassPill(bar) } }

    Box(modifier = modifier) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.systemBars.only(WindowInsetsSides.Horizontal))
                .padding(horizontal = 24.dp, vertical = 8.dp)
                .align(Alignment.TopCenter),
        ) {
        Box(
            modifier = Modifier
                .height(NavBarHeight)
                // slimmer than the mini player beside it, on the same middle line
                .wrapContentHeight(Alignment.CenterVertically)
                .barFoldInto(fold, foldedPx, fullWidth)
                .then(touchGuard)
                .press3D(maxTilt = 4f, pressedScale = 0.985f)
                .then(if (moduleGlass?.shadow == false) Modifier else Modifier.dropShadow(NavBarShape, ChromeShadow))
                .overlayEdge(NavBarShape, deepest = 6.dp, isTabBar = true)
                .clip(NavBarShape)
                .drawWithContent {
                    drawContent()
                    if (moduleGlass?.outline != false) drawChromeOutline(Offset.Zero, size, cornerRadius = LookShapes.pill(size.height))
                    drawScrollRing(fold()) { chrome?.pagePart?.invoke() }
                }
        ) {
            FrostedChromeGlass(
                state = glassState,
                pureBlack = pureBlack,
                accentWash = accentWash,
                modifier = Modifier.fillMaxSize(),
                pill = foldingPill,
                obscured = obscured,
            )

            Row(
                modifier = Modifier
                    .barKeepsTabs(fold, fullWidth, selectedIndex, tabCount, rowPaddingPx)
                    .fillMaxSize()
                    .padding(horizontal = NavRowPadding)
                    .navHighlight(pill, tabCount, { 1f - (fold() * 1.6f).coerceAtMost(1f) }) { moduleGlass?.drawsPill != true }
                    .navPillDrag(pill, tabCount, selectedIndex) { index ->
                        navigationItems.getOrNull(index)?.let { onItemClick(it, index == selectedIndex) }
                    },
                verticalAlignment = Alignment.CenterVertically
            ) {
                navigationItems.forEach { screen ->
                    // lit is the tab this page belongs to, what a tap on it does is the caller's call
                    NavTab(
                        screen = screen,
                        isSelected = screen.route == selectedTabRoute,
                        onItemClick = onItemClick,
                        onDoubleTap = onSearchDoubleTap.takeIf { screen == Screens.Search },
                    )
                }
            }

            if (folded) {
                val haptics = LocalMochyHaptics.current
                Box(
                    Modifier
                        .fillMaxSize()
                        .combinedClickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = RemoteFocus,
                            onClickLabel = stringResource(R.string.nav_fold_open),
                            onLongClickLabel = stringResource(R.string.nav_fold_top),
                            onLongClick = {
                                haptics.play(HapticCue.CONFIRM)
                                chrome?.expand()
                                navigationItems.getOrNull(selectedIndex)?.let { onItemClick(it, true) }
                            },
                            onClick = { chrome?.expand() },
                        )
                )
            }
        }
        }
    }
}

// how far down the page you are, round the folded button: it fills as you scroll and closes, a little bolder, at the very end
private fun DrawScope.drawScrollRing(fold: Float, part: () -> Float?) {
    val shown = ((fold - 0.75f) / 0.25f).coerceIn(0f, 1f)
    if (shown <= 0f) return
    val done = part() ?: return
    val full = ((done - 0.97f) / 0.03f).coerceIn(0f, 1f)
    val line = (2.25f + 0.75f * full).dp.toPx()
    val inset = 3.dp.toPx() + line / 2f
    val box = Size(size.width - inset * 2f, size.height - inset * 2f)
    val style = Stroke(line, cap = StrokeCap.Round)
    drawArc(Color.White, 0f, 360f, false, Offset(inset, inset), box, alpha = 0.14f * shown, style = style)
    if (done > 0.002f) drawArc(Color.White, -90f, 360f * done, false, Offset(inset, inset), box, alpha = (0.9f + 0.1f * full) * shown, style = style)
}

// a tab's tap, or with a double tap handler a second tap close behind the first, the first still goes to the tab at once and the second runs the double tap handler instead
internal fun tabTapped(
    lastTap: LongArray,
    doubleTapTimeoutMillis: Long,
    onDoubleTap: (() -> Unit)?,
    haptics: MochyHaptics? = null,
    onTap: () -> Unit,
) {
    val now = android.os.SystemClock.uptimeMillis()
    if (onDoubleTap != null && now - lastTap[0] < doubleTapTimeoutMillis) {
        lastTap[0] = 0L
        haptics?.play(HapticCue.CONFIRM)
        onDoubleTap()
    } else {
        lastTap[0] = now
        haptics?.play(HapticCue.TAP)
        onTap()
    }
}

// one tab of the bar, its icon swaps to the filled one and brightens as it lights up and squishes under a press, double tap is for search wher two taps open the field, and the library icon becomes a download badge while songs download
@Composable
internal fun RowScope.NavTab(
    screen: Screens,
    isSelected: Boolean,
    onItemClick: (Screens, Boolean) -> Unit,
    onDoubleTap: (() -> Unit)?,
) {
    val viewConfiguration = LocalViewConfiguration.current
    val haptics = LocalMochyHaptics.current
    val interactionSource = remember { MutableInteractionSource() }
    val lastTap = remember { longArrayOf(0L) }
    // a light tick when the tab changes, so a tap is felt as well as seen
    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    val lit = animateFloatAsState(
        targetValue = if (isSelected) 1f else 0f,
        animationSpec = MotionGroup.TABS.tween(200),
        label = "nav_tab_lit"
    )

    // Both icons stay loaded, so lighting a tab never shows an empty frame while its filled icon loads.
    val unlitIcon = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdInactive)
    val litIcon = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdActive)
    val iconSize = if (screen == Screens.Home || screen == Screens.Search) 22.dp else 24.dp
    // the tap animation: the icon pops and fills with the tab's colour in a dotted glow, then settles back
    val burst = rememberNavBurst(isSelected)
    val burstColor = remember(screen) { burstColorOf(screen) }

    Box(
        modifier = Modifier
            .weight(1f)
            .fillMaxHeight()
            .pressBounce(interactionSource, pressedScale = 0.85f)
            .clickable(
                interactionSource = interactionSource,
                indication = RemoteFocus,
                onClick = {
                    tabTapped(lastTap, viewConfiguration.doubleTapTimeoutMillis, onDoubleTap, haptics) {
                        onItemClick(screen, isSelected)
                    }
                }
            ),
        contentAlignment = Alignment.Center
    ) {
        Box(
            Modifier.navBurstGlow(burst, burstColor),
            contentAlignment = Alignment.Center,
        ) {
            if (screen == Screens.Library) {
                Box(Modifier.libraryDrop()) {
                    LibraryDownloadIcon { TabIcons(screen, unlitIcon, litIcon, iconSize, burst, burstColor) { lit.value } }
                }
            } else {
                TabIcons(screen, unlitIcon, litIcon, iconSize, burst, burstColor) { lit.value }
            }
        }
    }
}

/** a tab's two icons, the filled one fading in over the outline as the tab lights up */
@Composable
private fun TabIcons(
    screen: Screens,
    unlitIcon: androidx.compose.ui.graphics.painter.Painter,
    litIcon: androidx.compose.ui.graphics.painter.Painter,
    iconSize: androidx.compose.ui.unit.Dp,
    burst: NavBurst,
    burstColor: Color,
    lit: () -> Float,
) {
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier.graphicsLayer {
            val pop = burstScale(burst)
            scaleX = pop
            scaleY = pop
        },
    ) {
        Icon(
            painter = unlitIcon,
            contentDescription = stringResource(screen.titleId),
            tint = Color.White,
            modifier = Modifier
                .size(iconSize)
                .graphicsLayer {
                    alpha = UnlitIconAlpha * (1f - lit())
                    compositingStrategy = CompositingStrategy.ModulateAlpha
                }
        )
        Icon(
            painter = litIcon,
            contentDescription = null,
            tint = burstTint(burst, burstColor),
            modifier = Modifier
                .size(iconSize)
                .graphicsLayer {
                    alpha = lit()
                    compositingStrategy = CompositingStrategy.ModulateAlpha
                }
        )
    }
}

// folding, the bar's own box narrows toward its left end into the orb, so the glass reshapes instead of fading
private fun Modifier.barFoldInto(progress: () -> Float, foldedPx: Float, fullWidth: IntArray): Modifier = layout { measurable, constraints ->
    val c = progress()
    if (constraints.hasBoundedWidth) fullWidth[0] = constraints.maxWidth
    if (c <= 0f || !constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
        val placeable = measurable.measure(constraints)
        return@layout layout(placeable.width, placeable.height) { placeable.place(0, 0) }
    }
    val e = c * c * (3f - 2f * c)
    val w = lerpPx(constraints.maxWidth.toFloat(), foldedPx, e).roundToInt().coerceAtLeast(1)
    val h = lerpPx(constraints.maxHeight.toFloat(), foldedPx, e).roundToInt().coerceAtLeast(1)
    val placeable = measurable.measure(Constraints.fixed(w, h))
    layout(w, h) { placeable.place(0, 0) }
}

// while the bar folds, its tabs keep their full width and slide so the lit one stays in the middle of the narrowing glass
private fun Modifier.barKeepsTabs(progress: () -> Float, fullWidth: IntArray, litIndex: Int, tabCount: Int, rowPaddingPx: Float): Modifier =
    layout { measurable, constraints ->
        val full = fullWidth[0]
        if (progress() <= 0f || full <= constraints.maxWidth || tabCount == 0 || litIndex < 0) {
            val placeable = measurable.measure(constraints)
            return@layout layout(placeable.width, placeable.height) { placeable.place(0, 0) }
        }
        val placeable = measurable.measure(Constraints.fixed(full, constraints.maxHeight))
        val slot = (full - rowPaddingPx * 2f) / tabCount
        val litMiddle = rowPaddingPx + (litIndex + 0.5f) * slot
        layout(constraints.maxWidth, constraints.maxHeight) {
            placeable.place((constraints.maxWidth / 2f - litMiddle).roundToInt(), 0)
        }
    }
