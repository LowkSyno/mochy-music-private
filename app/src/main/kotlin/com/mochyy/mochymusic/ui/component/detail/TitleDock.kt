// TitleDock.kt
// an album's own title (its logo or lettering) that follows the page as you scroll: it rides up with the songs, shrinks
// on the way, and docks in the top bar beside the back button. scroll back down and it grows back into its place.
// the title is drawn once, in a layer over the page, so a moving logo plays on one player only and stays sharp over
// the frosted bar; the header just keeps a gap of the right size where it sits

package com.mochyy.mochymusic.ui.component.detail

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.mochyy.mochymusic.ui.utils.stableStatusBars
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues

@Stable
internal class TitleDock {
    /** where the title's gap in the header is, in the page's own space; unspecified until it's laid out */
    var origin by mutableStateOf(Offset.Unspecified)
    /** the gap's width, which the title is laid out at */
    var width by mutableIntStateOf(0)
    /** the title's own height, measured in the layer and handed back so the gap matches it */
    var height by mutableIntStateOf(0)
    /** the header has scrolled out of the list: the title stays docked */
    var gone by mutableStateOf(false)
    private var page: LayoutCoordinates? = null
    private var gap: LayoutCoordinates? = null

    fun pagePlaced(coordinates: LayoutCoordinates) {
        page = coordinates
        update()
    }

    fun gapPlaced(coordinates: LayoutCoordinates) {
        gap = coordinates
        width = coordinates.size.width
        gone = false
        update()
    }

    // whichever is laid out last works out where the gap sits on the page
    private fun update() {
        val p = page ?: return
        val g = gap ?: return
        if (!p.isAttached || !g.isAttached) return
        origin = p.localPositionOf(g, Offset.Zero)
    }
}

internal val LocalTitleDock = staticCompositionLocalOf<TitleDock?> { null }

/** the header's gap for the title, the size the title will be */
@Composable
internal fun TitleDockGap(dock: TitleDock) {
    val density = LocalDensity.current
    DisposableEffect(dock) {
        dock.gone = false
        onDispose { dock.gone = true }
    }
    Box(
        Modifier
            .fillMaxWidth()
            .height(with(density) { dock.height.toDp() })
            .onGloballyPositioned { dock.gapPlaced(it) },
    )
}

// how tall the title is once docked, and how far before the bar it starts to shrink
private val DockedHeight = 30.dp
private val ShrinkOver = 150.dp
// the bar: under the status bar, 6dp down, 47dp tall; the back pill and its gap take the first 137dp
private val BarTop = 6.dp
private val BarHeight = 47.dp
private val DockStart = 137.dp
private val DockEnd = 72.dp

/** the title itself, over the page, following its gap and docking in the bar */
@Composable
internal fun BoxScope.TitleDockLayer(dock: TitleDock, list: androidx.compose.foundation.gestures.ScrollableState, art: @Composable () -> Unit) {
    val reverse = androidx.compose.foundation.gestures.ScrollableDefaults.reverseDirection(
        androidx.compose.ui.platform.LocalLayoutDirection.current,
        androidx.compose.foundation.gestures.Orientation.Vertical,
        false,
    )
    // where a dressed page moved its title to; it goes back to the bar's own spot as it docks
    val moved = LocalDetailLook.current
    val band = playlistCoverHeight()
    val statusTop = WindowInsets.stableStatusBars.asPaddingValues().calculateTopPadding()
    Box(
        Modifier
            .fillMaxSize()
            .layout { measurable, constraints ->
                val w = dock.width
                if (w <= 0) return@layout layout(constraints.maxWidth, constraints.maxHeight) {}
                val placeable = measurable.measure(Constraints(minWidth = w, maxWidth = w, minHeight = 0, maxHeight = Constraints.Infinity))
                if (dock.height != placeable.height) dock.height = placeable.height
                layout(constraints.maxWidth, constraints.maxHeight) {
                    placeable.placeWithLayer(0, 0) {
                        val o = dock.origin
                        val h = placeable.height.toFloat()
                        if (h <= 0f || (o == Offset.Unspecified && !dock.gone)) {
                            alpha = 0f
                            return@placeWithLayer
                        }
                        alpha = 1f
                        transformOrigin = TransformOrigin(0f, 0f)
                        val dockedH = DockedHeight.toPx()
                        val room = constraints.maxWidth - (DockStart + DockEnd).toPx()
                        // small enough to be 30dp tall, and never wider than the room between the back pill and the menu
                        val target = minOf(dockedH / h, room.coerceAtLeast(dockedH) / w).coerceAtMost(1f)
                        val dockTop = statusTop.toPx() + BarTop.toPx() + (BarHeight.toPx() - dockedH) / 2f
                        val y = if (dock.gone || o == Offset.Unspecified) dockTop - 1f else o.y
                        val p = ((dockTop + ShrinkOver.toPx() - y) / ShrinkOver.toPx()).coerceIn(0f, 1f)
                        // eased, so it settles into the bar instead of stopping hard
                        val e = p * p * (3f - 2f * p)
                        val s = 1f + (target - 1f) * e
                        scaleX = s
                        scaleY = s
                        val x0 = if (o == Offset.Unspecified) DockStart.toPx() else o.x + (moved?.titleX ?: 0f) * constraints.maxWidth
                        translationX = x0 + (DockStart.toPx() - x0) * e
                        // follows its gap until it reaches the bar, then stays there, centred in it
                        translationY = maxOf(y + (moved?.titleY ?: 0f) * band.toPx() * (1f - e), dockTop + (dockedH - h * s) / 2f)
                    }
                }
            },
    ) {
        Box {
            art()
            // a moving logo is a view of its own, which would swallow a swipe on it; this passes the swipe to the songs
            Box(
                Modifier
                    .matchParentSize()
                    .scrollable(list, androidx.compose.foundation.gestures.Orientation.Vertical, reverseDirection = reverse),
            )
        }
    }
}
