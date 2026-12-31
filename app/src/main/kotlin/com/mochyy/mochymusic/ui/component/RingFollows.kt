// tells the folded bar how far down the page is, for the ring round its button

package com.mochyy.mochymusic.ui.component

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow

/** this page's list drives the ring while it's the one being scrolled; one line per page */
@Composable
fun RingFollows(list: LazyListState) = RingFollows(list, remember(list) { { list.partScrolled() } })

@Composable
fun RingFollows(grid: LazyGridState) = RingFollows(grid, remember(grid) { { grid.partScrolled() } })

@Composable
fun RingFollows(page: ScrollState) = RingFollows(
    page,
    remember(page) { { if (page.maxValue in 1 until Int.MAX_VALUE) page.value.toFloat() / page.maxValue else 0f } },
)

@Composable
private fun RingFollows(moving: ScrollableState, part: () -> Float) {
    val chrome = LocalChromeScrollCollapse.current ?: return
    // whichever list moves takes the ring, so pages that keep several lists around need no say in it
    LaunchedEffect(chrome, moving, part) {
        snapshotFlow { moving.isScrollInProgress }.collect { if (it) chrome.pagePart = part }
    }
    DisposableEffect(chrome, part) { onDispose { if (chrome.pagePart === part) chrome.pagePart = null } }
}

// Rows differ in height, so instead of guessing the whole list's length this weighs the rows gone above against the rows
// still to come, the cut-off ones by the part that's cut. It never jumps, and it's exactly 1 at the very end.
private fun LazyListState.partScrolled(): Float {
    val now = layoutInfo
    val first = now.visibleItemsInfo.firstOrNull { it.offset + it.size > 0 } ?: return 0f
    val last = now.visibleItemsInfo.last()
    val end = now.viewportEndOffset - now.afterContentPadding
    val above = first.index + cut(-first.offset, first.size)
    val below = (now.totalItemsCount - 1 - last.index) + cut(last.offset + last.size - end, last.size)
    return share(above, below)
}

private fun LazyGridState.partScrolled(): Float {
    val now = layoutInfo
    val first = now.visibleItemsInfo.firstOrNull { it.offset.y + it.size.height > 0 } ?: return 0f
    val last = now.visibleItemsInfo.last()
    val end = now.viewportEndOffset - now.afterContentPadding
    val across = now.maxSpan.coerceAtLeast(1)
    val above = first.index + cut(-first.offset.y, first.size.height) * across
    val below = (now.totalItemsCount - 1 - last.index) + cut(last.offset.y + last.size.height - end, last.size.height) * across
    return share(above, below)
}

private fun cut(hidden: Int, size: Int): Float = if (size <= 0) 0f else (hidden.toFloat() / size).coerceIn(0f, 1f)

private fun share(above: Float, below: Float): Float = if (above + below <= 0f) 0f else (above / (above + below)).coerceIn(0f, 1f)
