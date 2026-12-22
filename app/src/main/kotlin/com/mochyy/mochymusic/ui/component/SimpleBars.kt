// SimpleBars.kt

package com.mochyy.mochymusic.ui.component

import androidx.annotation.DrawableRes
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.LocalGlassState
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.screens.Screens
import com.mochyy.mochymusic.ui.theme.LookShapes
import com.mochyy.mochymusic.ui.theme.LookTheme

/** the simple look's tabs, a small capsule over the right end of the mini player */
internal val SimpleNavBarHeight = 48.dp
/** between the tabs and the mini player under them */
internal val SimpleBarsGap = 11.dp
/** the air under whichever is lowest, above the phone's own bar */
internal val SimpleBarsFoot = 8.dp

private val BarSide = 20.dp
private val TabWidth = 54.dp
/** the lit tab's own capsule sits this far inside the bar */
private val LitInset = 4.dp

/** the simple look's mini player: a glass capsule along the bottom of the screen */
internal val SimpleMiniPill = MiniPillFrame(start = BarSide, end = BarSide, merged = false, withPrevious = false, height = 58.dp, corner = 29.dp, artInset = 18.dp)

/** a page's way back and its menu, down by the tabs where a thumb is */
@Stable
internal class SimpleBarPage(
    val onBack: () -> Unit,
    val onBackLong: () -> Unit,
    val onMore: (() -> Unit)?,
    /** what the page writes in, for the icons to match */
    val ink: Color?,
)

/** where the page on screen hands them over */
@Stable
internal class SimpleBarSlot {
    var page by mutableStateOf<SimpleBarPage?>(null)
}

/** null while the simple bars aren't the ones showing, so a page keeps its own buttons */
internal val LocalSimpleBarSlot = compositionLocalOf<SimpleBarSlot?> { null }

/** gives this page's back and menu to the simple bars while [on]; true when they took them, so the page leaves its own out */
@Composable
internal fun handToSimpleBars(on: Boolean, onBack: () -> Unit, onBackLong: () -> Unit, onMore: (() -> Unit)?, ink: Color? = null): Boolean {
    val slot = LocalSimpleBarSlot.current ?: return false
    val back by rememberUpdatedState(onBack)
    val backLong by rememberUpdatedState(onBackLong)
    val more by rememberUpdatedState(onMore)
    val hasMore = onMore != null
    DisposableEffect(slot, on, hasMore, ink) {
        val page = if (on) SimpleBarPage({ back() }, { backLong() }, if (hasMore) ({ more?.invoke() }) else null, ink) else null
        if (page != null) slot.page = page
        // the next page may have handed its own over already
        onDispose { if (page != null && slot.page === page) slot.page = null }
    }
    return on
}

/** the tabs as icons in one small glass capsule at the right, and an open page's back and menu at the left */
@Composable
internal fun SimpleNavBar(
    navigationItems: List<Screens>,
    selectedTabRoute: String,
    onItemClick: (Screens, Boolean) -> Unit,
    onSearchDoubleTap: (() -> Unit)?,
    modifier: Modifier = Modifier,
    page: SimpleBarPage? = null,
    /** the mini player is under them; without it they come down to its place */
    overPlayer: Boolean = true,
    playerProgress: () -> Float = { 0f },
    pureBlack: Boolean = false,
    /** the room under the lowest of them, which the soft edge fills too */
    foot: Dp = 0.dp,
    /** the player is over the app, so the glass can rest */
    obscured: () -> Boolean = { false },
) {
    // friends (as socials) and settings are behind the picture at the top of home and the library
    val tabs = remember(navigationItems) {
        listOf(Screens.Home, Screens.Library, Screens.Search).filter { it in navigationItems }
    }
    val lit = tabs.indexOfFirst { it.route == selectedTabRoute }
    // it stays where it was while no tab is lit, so it fades there instead of running off
    val lastLit = remember { intArrayOf(lit.coerceAtLeast(0)) }
    if (lit >= 0) lastLit[0] = lit
    // the two ends move at their own pace, so it stretches on its way and gathers up again
    val quick = animateFloatAsState(lastLit[0].toFloat(), spring(dampingRatio = 0.82f, stiffness = 620f), label = "simpleLitQuick")
    val slow = animateFloatAsState(lastLit[0].toFloat(), spring(dampingRatio = 0.86f, stiffness = 260f), label = "simpleLitSlow")
    val shown = animateFloatAsState(if (lit >= 0) 1f else 0f, tween(180), label = "simpleLitShown")
    val lift = animateDpAsState(if (overPlayer) SimpleMiniPill.height + SimpleBarsGap else 0.dp, spring(dampingRatio = 0.86f, stiffness = 380f), label = "simpleBarsLift")
    val ink by animateColorAsState(page?.ink ?: Color.White, tween(400), label = "simpleBarsInk")
    val glass = LocalGlassState.current
    Box(modifier, contentAlignment = Alignment.BottomCenter) {
        // what scrolls by goes soft under the bars; a flat strip with an edge isn't that, so without the fading blur there's none
        if (glass != null && !LookTheme.noBlur && rememberProgressiveBlur()) ProgressiveGlassBackground(
            state = glass,
            maxBlurRadius = { 26f },
            direction = BlurDirection.TopToBottom,
            steps = 3,
            obscured = obscured,
            modifier = Modifier
                .fillMaxWidth()
                .height(foot + (if (overPlayer) SimpleMiniPill.height + SimpleBarsGap else 0.dp) + SimpleNavBarHeight + 18.dp)
                .graphicsLayer { alpha = (1f - playerProgress().coerceIn(0f, 1f) / 0.3f).coerceIn(0f, 1f) },
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = foot)
                .windowInsetsPadding(WindowInsets.systemBars.only(WindowInsetsSides.Horizontal))
                .padding(horizontal = BarSide)
                .offset { IntOffset(0, -lift.value.roundToPx()) }
                // gone before the opening player is a third of the way up
                .graphicsLayer { alpha = (1f - playerProgress().coerceIn(0f, 1f) / 0.3f).coerceIn(0f, 1f) }
                .height(SimpleNavBarHeight),
        ) {
            // the last page's buttons stay drawn while they leave
            val kept = remember { arrayOfNulls<SimpleBarPage>(1) }
            if (page != null) kept[0] = page
            val drawn = page ?: kept[0]
            PageButton(page != null, R.drawable.arrow_back_ios, stringResource(R.string.back_button_desc), ink, pureBlack, obscured, { drawn?.onBack?.invoke() }, { drawn?.onBackLong?.invoke() })
            PageButton(page?.onMore != null, R.drawable.more_horiz, stringResource(R.string.options), ink, pureBlack, obscured, { drawn?.onMore?.invoke() })
            Spacer(Modifier.weight(1f))
            if (tabs.isNotEmpty()) GlassCapsule(pureBlack, obscured, Modifier.fillMaxHeight()) {
                Row(
                    Modifier
                        .fillMaxHeight()
                        .padding(horizontal = LitInset)
                        .selectableGroup()
                        .drawBehind {
                            val slot = size.width / tabs.size
                            val inset = LitInset.toPx()
                            val tall = size.height - inset * 2f
                            val from = minOf(quick.value, slow.value)
                            val to = maxOf(quick.value, slow.value)
                            drawRoundRect(
                                LitFill,
                                topLeft = Offset(from * slot, inset),
                                size = Size((to - from + 1f) * slot, tall),
                                cornerRadius = CornerRadius(if (LookShapes.square) 0f else tall / 2f),
                                alpha = shown.value,
                            )
                        },
                ) {
                    tabs.forEach { screen ->
                        SimpleNavTab(screen, screen.route == selectedTabRoute, ink, onItemClick, onSearchDoubleTap.takeIf { screen == Screens.Search }, Modifier.width(TabWidth))
                    }
                }
            }
        }
    }
}

// darker than the glass, like a dent in it
private val LitFill = Color.Black.copy(alpha = 0.34f)

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PageButton(
    shown: Boolean,
    @DrawableRes icon: Int,
    label: String,
    ink: Color,
    pureBlack: Boolean,
    obscured: () -> Boolean,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null,
) {
    AnimatedVisibility(
        shown,
        enter = fadeIn(tween(160)) + scaleIn(spring(dampingRatio = 0.7f, stiffness = 420f), initialScale = 0.6f),
        exit = fadeOut(tween(140)) + scaleOut(tween(160), targetScale = 0.7f),
    ) {
        val press = remember { MutableInteractionSource() }
        val haptics = LocalMochyHaptics.current
        GlassCapsule(pureBlack, obscured, Modifier.pressBounce(press, pressedScale = 0.92f).size(SimpleNavBarHeight)) {
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .fillMaxSize()
                    .combinedClickable(
                        interactionSource = press,
                        indication = RemoteFocus,
                        role = Role.Button,
                        onLongClick = onLongClick,
                        onClick = {
                            haptics.play(HapticCue.TAP)
                            onClick()
                        },
                    )
                    .semantics { contentDescription = label },
            ) {
                Icon(painterResource(icon), null, tint = ink, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** the bars' own glass in a round-ended shape, with their hairline and faint shadow unless a look's glass draws those itself */
@Composable
private fun GlassCapsule(pureBlack: Boolean, obscured: () -> Boolean, modifier: Modifier, content: @Composable BoxScope.() -> Unit) {
    val moduleGlass = rememberChromeModuleGlass()
    Box(
        modifier
            .then(if (moduleGlass?.shadow == false) Modifier else Modifier.dropShadow(NavBarShape, ChromeShadow))
            .clip(NavBarShape)
            .drawWithContent {
                drawContent()
                if (moduleGlass?.outline != false) drawChromeOutline(Offset.Zero, size, cornerRadius = size.height / 2f)
            },
    ) {
        FrostedChromeGlass(
            state = LocalGlassState.current ?: remember { GlassState() },
            pureBlack = pureBlack,
            accentWash = rememberChromeAccentWash(),
            modifier = Modifier.matchParentSize(),
            obscured = obscured,
        )
        content()
    }
}

/** the icon alone; a screen reader still hears its name */
@Composable
private fun SimpleNavTab(
    screen: Screens,
    isSelected: Boolean,
    ink: Color,
    onItemClick: (Screens, Boolean) -> Unit,
    onDoubleTap: (() -> Unit)?,
    modifier: Modifier,
) {
    val haptics = LocalMochyHaptics.current
    val viewConfiguration = LocalViewConfiguration.current
    val press = remember { MutableInteractionSource() }
    val lastTap = remember { longArrayOf(0L) }
    val lit by animateFloatAsState(if (isSelected) 1f else 0f, tween(150), label = "simpleTab")
    val outline = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdInactive)
    val filled = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdActive)
    val name = stringResource(if (screen == Screens.Library) R.string.filter_library else screen.titleId)
    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .fillMaxHeight()
            .pressBounce(press, pressedScale = 0.9f)
            .clickable(interactionSource = press, indication = RemoteFocus, role = Role.Tab) {
                tabTapped(lastTap, viewConfiguration.doubleTapTimeoutMillis, onDoubleTap, haptics) { onItemClick(screen, isSelected) }
            }
            .semantics {
                selected = isSelected
                contentDescription = name
            },
    ) {
        val icons: @Composable () -> Unit = {
            Box(contentAlignment = Alignment.Center) {
                Icon(outline, null, tint = ink, modifier = Modifier.size(23.dp).graphicsLayer { alpha = 0.5f * (1f - lit) })
                Icon(filled, null, tint = ink, modifier = Modifier.size(23.dp).graphicsLayer { alpha = lit })
            }
        }
        // still where a dragged song is dropped, and still a badge while songs download
        if (screen == Screens.Library) Box(Modifier.libraryDrop()) { LibraryDownloadIcon(icons) } else icons()
    }
}
