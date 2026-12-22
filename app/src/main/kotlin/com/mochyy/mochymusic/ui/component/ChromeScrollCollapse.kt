// scroll-driven compact bottom-bar state shared across the root scaffold and custom module pages

package com.mochyy.mochymusic.ui.component

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.unit.Velocity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** coordinates scroll-reactive collapsing of a module nav bar without hardcoding any specific theme */
@Stable
class ChromeScrollCollapseState {
    var enabled: Boolean by mutableStateOf(false)
    var mergesMini: Boolean by mutableStateOf(false)
    var thresholdPx: Float = 150f

    var collapsed: Boolean by mutableStateOf(false)
        private set

    // 0 open to 1 folded, one spring the bar and the mini player above it both read, so they fold on the same frames
    val fold = Animatable(0f)

    // how far a scroll has gone toward folding, 0 to 1; the bar and mini player shrink a touch with it first, read only while drawing
    var squeeze: Float by mutableFloatStateOf(0f)
        private set

    // ---- mochy's own bar: the fold follows the finger instead of popping past a mark ----
    /** mochy's own bar folds beside the mini player, the scroll itself moving it */
    var follows: Boolean by mutableStateOf(false)
    var scope: CoroutineScope? = null
    /** whether it may fold right now: a song is on and the player is down */
    var mayFold: () -> Boolean = { true }
    /** it came to rest the other way round */
    var onTurned: () -> Unit = {}
    var densityPx: Float = 3f
    /** how far down the page being scrolled is, 0 at its top to 1 at its end; null on a page that doesn't say */
    var pagePart: (() -> Float)? by mutableStateOf(null)

    // how far the page has been scrolled toward the fold, with a little slack at both ends so a small wobble moves nothing
    private var pull = 0f
    private val slack get() = 14f * densityPx
    private val span get() = 96f * densityPx
    private var settling: Job? = null

    // where the finger last put it; several moves can land in one frame, before the fold itself has caught up
    private var at = 0f
    private var springing = false

    private fun follow(dy: Float) {
        if (springing) at = fold.value
        if (dy < 0f && at == 0f && !mayFold()) return
        settling?.cancel()
        // caught while it was still springing somewhere: carry on from where it is
        if (springing) pull = slack + at * span
        springing = false
        pull = (pull - dy).coerceIn(0f, span + slack * 2f)
        val next = ((pull - slack) / span).coerceIn(0f, 1f)
        if (next == at && fold.value == at) return
        at = next
        scope?.launch { fold.snapTo(next) }
        if (next > 0f && next < 1f) {
            // left half way by something that never says it let go, like a mouse wheel
            settling = scope?.launch {
                delay(400)
                rest(if (at > 0.5f) 1f else 0f)
            }
        } else {
            turned(next == 1f)
        }
    }

    // the finger let go: a flick decides which way, otherwise the nearer end does
    private fun letGo(velocity: Float) {
        if (springing || (pull <= 0f && at == 0f)) return
        val flick = 500f * densityPx / 3f
        val target = when {
            velocity < -flick && mayFold() -> 1f
            velocity > flick -> 0f
            else -> if (at > 0.5f) 1f else 0f
        }
        go(target)
    }

    private fun go(target: Float) {
        settling?.cancel()
        settling = scope?.launch { rest(target) }
    }

    private suspend fun rest(target: Float) {
        pull = if (target == 1f) span + slack * 2f else 0f
        turned(target == 1f)
        springing = true
        fold.animateTo(target, spring(dampingRatio = 0.82f, stiffness = 420f))
        at = target
        springing = false
    }

    private fun turned(folded: Boolean) {
        if (collapsed == folded) return
        collapsed = folded
        onTurned()
    }

    private var accumulatedDown = 0f
    private var accumulatedUp = 0f

    fun expand() {
        accumulatedDown = 0f
        accumulatedUp = 0f
        squeeze = 0f
        if (!enabled) {
            // no module bar is there to spring it back
            if (pull != 0f || fold.value != 0f || collapsed) go(0f)
            return
        }
        if (collapsed) collapsed = false
    }

    fun collapse() {
        if (!enabled) return
        accumulatedDown = 0f
        accumulatedUp = 0f
        if (!collapsed) collapsed = true
    }

    /** feeds a vertical scroll delta (negative = scrolling down through content, positive = scrolling up) */
    fun onVerticalDelta(dy: Float) {
        if (!enabled) {
            if (collapsed && !follows) collapsed = false
            return
        }
        val threshold = thresholdPx.coerceAtLeast(36f)
        if (dy < -0.5f) {
            accumulatedUp = 0f
            accumulatedDown += -dy
            if (!collapsed) squeeze = (accumulatedDown / threshold).coerceIn(0f, 1f)
            if (!collapsed && accumulatedDown >= threshold) {
                collapsed = true
                accumulatedDown = 0f
            }
        } else if (dy > 0.5f) {
            accumulatedDown = 0f
            if (!collapsed) squeeze = (squeeze - dy / threshold).coerceIn(0f, 1f)
            accumulatedUp += dy
            if (collapsed && accumulatedUp >= threshold * 0.55f) {
                collapsed = false
                accumulatedUp = 0f
            }
        }
    }

    val nestedScrollConnection: NestedScrollConnection = object : NestedScrollConnection {
        override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
            if (source == NestedScrollSource.UserInput && available.y != 0f) {
                onVerticalDelta(available.y)
            }
            return Offset.Zero
        }

        override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
            if (follows) {
                // only what the page really moved, so one too short to scroll never folds it
                if (source == NestedScrollSource.UserInput && consumed.y != 0f) follow(consumed.y)
                // up against the top, by finger or by a fling
                if (available.y > 1f && fold.value != 0f) expand()
                return Offset.Zero
            }
            // when the user reaches the top overscroll boundary, expand back cleanly
            if (source == NestedScrollSource.UserInput && available.y > 12f && collapsed) {
                expand()
            }
            return Offset.Zero
        }

        override suspend fun onPreFling(available: Velocity): Velocity {
            if (follows) letGo(available.y)
            return Velocity.Zero
        }
    }
}

val LocalChromeScrollCollapse = staticCompositionLocalOf<ChromeScrollCollapseState?> { null }

// how much smaller the bar and mini player get as a scroll heads toward the fold
const val ChromeSqueezeAmount = 0.05f
