// SimpleBars.kt

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mochyy.mochymusic.ui.screens.Screens
import com.mochyy.mochymusic.ui.theme.InterFontFamily

/** the simple look's tabs, above the phone's own bar */
internal val SimpleNavBarHeight = 58.dp
/** between the tabs and the mini player lying on them */
internal val SimpleBarsGap = 4.dp

/** the simple look's mini player: nearly the full width, flat, with small corners */
internal val SimpleMiniPill = MiniPillFrame(start = 8.dp, end = 8.dp, merged = false, withPrevious = false, height = 56.dp, plain = true, corner = 8.dp)

/** the tabs docked along the bottom with their names under them; it never folds, floats or frosts */
@Composable
internal fun SimpleNavBar(
    navigationItems: List<Screens>,
    selectedTabRoute: String,
    onItemClick: (Screens, Boolean) -> Unit,
    onSearchDoubleTap: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier.drawBehind {
            // solid under the tabs, fading over the little gap up to the mini player
            val fade = (SimpleBarsGap + 14.dp).toPx()
            drawRect(
                Brush.verticalGradient(
                    0f to Color.Black.copy(alpha = 0.72f),
                    (fade / size.height).coerceAtMost(1f) to Color.Black,
                    1f to Color.Black,
                ),
            )
        },
        contentAlignment = Alignment.TopCenter,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.systemBars.only(WindowInsetsSides.Horizontal))
                .padding(top = SimpleBarsGap)
                .padding(horizontal = 6.dp)
                .height(SimpleNavBarHeight)
                .selectableGroup(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            navigationItems.forEach { screen ->
                SimpleNavTab(screen, screen.route == selectedTabRoute, onItemClick, onSearchDoubleTap.takeIf { screen == Screens.Search })
            }
        }
    }
}

@Composable
private fun RowScope.SimpleNavTab(
    screen: Screens,
    isSelected: Boolean,
    onItemClick: (Screens, Boolean) -> Unit,
    onDoubleTap: (() -> Unit)?,
) {
    val haptics = LocalMochyHaptics.current
    val viewConfiguration = LocalViewConfiguration.current
    val press = remember { MutableInteractionSource() }
    val lastTap = remember { longArrayOf(0L) }
    val lit by animateFloatAsState(if (isSelected) 1f else 0f, tween(150), label = "simpleTab")
    val outline = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdInactive)
    val filled = coil3.compose.rememberAsyncImagePainter(model = screen.iconIdActive)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier
            .weight(1f)
            .fillMaxHeight()
            .pressBounce(press, pressedScale = 0.92f)
            .clickable(interactionSource = press, indication = RemoteFocus, role = Role.Tab) {
                tabTapped(lastTap, viewConfiguration.doubleTapTimeoutMillis, onDoubleTap, haptics) { onItemClick(screen, isSelected) }
            }
            .semantics { selected = isSelected },
    ) {
        val icons: @Composable () -> Unit = {
            Box(contentAlignment = Alignment.Center) {
                Icon(outline, null, tint = Color.White, modifier = Modifier.size(23.dp).graphicsLayer { alpha = 0.62f * (1f - lit) })
                Icon(filled, null, tint = Color.White, modifier = Modifier.size(23.dp).graphicsLayer { alpha = lit })
            }
        }
        // still where a dragged song is dropped, and still a badge while songs download
        if (screen == Screens.Library) Box(Modifier.libraryDrop()) { LibraryDownloadIcon(icons) } else icons()
        Spacer(Modifier.height(4.dp))
        Text(
            stringResource(screen.titleId),
            color = Color.White.copy(alpha = 0.62f + 0.38f * lit),
            fontFamily = InterFontFamily,
            fontSize = 10.5.sp,
            lineHeight = 13.sp,
            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
