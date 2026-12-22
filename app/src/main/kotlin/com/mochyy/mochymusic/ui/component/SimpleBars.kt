// SimpleBars.kt

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.LocalGlassState
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.ui.screens.Screens
import com.mochyy.mochymusic.ui.theme.InterFontFamily
import com.mochyy.mochymusic.ui.theme.LookShapes

/** the simple look's tabs, above the phone's own bar: the capsule and a little air under it */
internal val SimpleNavBarHeight = 64.dp
/** between the tabs and the mini player over them */
internal val SimpleBarsGap = 8.dp

private val CapsuleHeight = 60.dp
private val BarSide = 16.dp
/** the lit tab's own capsule sits this far inside the bar */
private val LitInset = 4.dp

/** the simple look's mini player: a glass capsule as wide as the tabs under it */
internal val SimpleMiniPill = MiniPillFrame(start = BarSide, end = BarSide, merged = false, withPrevious = false, height = 54.dp, corner = 27.dp, artInset = 11.dp)

/** the tabs with their names in one glass capsule, and search in a round one of its own beside it; it never folds away */
@Composable
internal fun SimpleNavBar(
    navigationItems: List<Screens>,
    selectedTabRoute: String,
    onItemClick: (Screens, Boolean) -> Unit,
    onSearchDoubleTap: (() -> Unit)?,
    modifier: Modifier = Modifier,
    pureBlack: Boolean = false,
    /** the player is over the app, so the glass can rest */
    obscured: () -> Boolean = { false },
) {
    val tabs = remember(navigationItems) { navigationItems.filter { it != Screens.Search } }
    val search = navigationItems.firstOrNull { it == Screens.Search }
    val lit = tabs.indexOfFirst { it.route == selectedTabRoute }
    // it stays where it was while search is lit, so it fades there instead of running off
    val lastLit = remember { intArrayOf(lit.coerceAtLeast(0)) }
    if (lit >= 0) lastLit[0] = lit
    val at = animateFloatAsState(lastLit[0].toFloat(), spring(dampingRatio = 0.8f, stiffness = 420f), label = "simpleLitAt")
    val shown = animateFloatAsState(if (lit >= 0) 1f else 0f, tween(180), label = "simpleLitShown")
    Box(modifier, contentAlignment = Alignment.TopCenter) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.systemBars.only(WindowInsetsSides.Horizontal))
                .padding(top = SimpleBarsGap)
                .padding(horizontal = BarSide)
                .height(CapsuleHeight)
                .selectableGroup(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (tabs.isNotEmpty()) GlassCapsule(pureBlack, obscured, Modifier.weight(1f).fillMaxHeight()) {
                Row(
                    Modifier
                        .fillMaxSize()
                        .padding(horizontal = LitInset)
                        .drawBehind {
                            val slot = size.width / tabs.size
                            val inset = LitInset.toPx()
                            val tall = size.height - inset * 2f
                            drawRoundRect(
                                ChromeHighlightColor,
                                topLeft = Offset(at.value * slot, inset),
                                size = Size(slot, tall),
                                cornerRadius = CornerRadius(if (LookShapes.square) 0f else tall / 2f),
                                alpha = shown.value,
                            )
                        },
                ) {
                    tabs.forEach { screen -> SimpleNavTab(screen, screen.route == selectedTabRoute, onItemClick, null, Modifier.weight(1f)) }
                }
            }
            if (search != null) GlassCapsule(pureBlack, obscured, Modifier.size(CapsuleHeight)) {
                SimpleNavTab(search, search.route == selectedTabRoute, onItemClick, onSearchDoubleTap, Modifier.fillMaxSize(), named = false)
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
            modifier = Modifier.fillMaxSize(),
            obscured = obscured,
        )
        content()
    }
}

/** an icon over its name, or the icon alone, which then says its name to a screen reader */
@Composable
private fun SimpleNavTab(
    screen: Screens,
    isSelected: Boolean,
    onItemClick: (Screens, Boolean) -> Unit,
    onDoubleTap: (() -> Unit)?,
    modifier: Modifier,
    named: Boolean = true,
) {
    val haptics = LocalMochyHaptics.current
    val viewConfiguration = LocalViewConfiguration.current
    val press = remember { MutableInteractionSource() }
    val lastTap = remember { longArrayOf(0L) }
    val lit by animateFloatAsState(if (isSelected) 1f else 0f, tween(150), label = "simpleTab")
    val outline = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdInactive)
    val filled = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdActive)
    // the short name, so it fits whole beside three others on a narrow phone
    val name = stringResource(if (screen == Screens.Library) R.string.filter_library else screen.titleId)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = modifier
            .fillMaxHeight()
            // a round button of its own lights up whole
            .then(if (named) Modifier else Modifier.drawBehind { drawRect(ChromeHighlightColor, alpha = lit) })
            .pressBounce(press, pressedScale = 0.92f)
            .clickable(interactionSource = press, indication = RemoteFocus, role = Role.Tab) {
                tabTapped(lastTap, viewConfiguration.doubleTapTimeoutMillis, onDoubleTap, haptics) { onItemClick(screen, isSelected) }
            }
            .semantics {
                selected = isSelected
                if (!named) contentDescription = name
            },
    ) {
        val glyph = if (named) 22.dp else 24.dp
        val icons: @Composable () -> Unit = {
            Box(contentAlignment = Alignment.Center) {
                Icon(outline, null, tint = Color.White, modifier = Modifier.size(glyph).graphicsLayer { alpha = 0.78f * (1f - lit) })
                Icon(filled, null, tint = Color.White, modifier = Modifier.size(glyph).graphicsLayer { alpha = lit })
            }
        }
        // still where a dragged song is dropped, and still a badge while songs download
        if (screen == Screens.Library) Box(Modifier.libraryDrop()) { LibraryDownloadIcon(icons) } else icons()
        if (named) {
            Spacer(Modifier.height(3.dp))
            Text(
                name,
                color = Color.White.copy(alpha = 0.78f + 0.22f * lit),
                fontFamily = InterFontFamily,
                fontSize = 10.sp,
                lineHeight = 12.sp,
                fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
