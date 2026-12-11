// LagMeter.kt
// how smooth the app really runs on this phone: every frame the system draws is timed and counted per screen.
// A small pill can show it live (Settings → App behaviour → Lag meter), and shake to report attaches the
// worst screens either way, so "it lags" turns into "the player drops 1 frame in 5 on this phone"

package com.mochyy.mochymusic.report

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.FrameMetrics
import android.view.Window
import androidx.annotation.RequiresApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.mochyy.mochymusic.constants.LagMeterKey
import com.mochyy.mochymusic.i18n.activityOrNull
import com.mochyy.mochymusic.utils.rememberPreference
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

object LagMeter {
    /** what the pill shows: the last second's frames, how many of them were late, and the slowest one */
    data class Live(val fps: Int, val slowPercent: Int, val worstMs: Int, val screen: String, val idle: Boolean)

    private class Tally {
        var frames = 0L
        var slow = 0L
        var frozen = 0L
        var worstMs = 0L
    }

    /** the page on screen, set from the navigation */
    @Volatile
    var screen: String = "start"

    /** true while the full player covers the page */
    @Volatile
    var playerOpen: Boolean = false

    private val where: String get() = if (playerOpen) "player" else screen

    // everything below is only touched on the meter's own thread, apart from the tallies (locked) and the live flow
    private val tallies = LinkedHashMap<String, Tally>()
    private val liveFlow = MutableStateFlow(Live(0, 0, 0, "", idle = true))
    val live: StateFlow<Live> = liveFlow

    private var secondStart = 0L
    private var secondFrames = 0
    private var secondSlow = 0
    private var secondWorstNs = 0L
    @Volatile
    private var refreshHz = 60f
    private var watching = false

    private val handler: Handler by lazy {
        // a low priority thread of its own, so timing frames never costs the frames anything
        val thread = HandlerThread("MochyLagMeter", android.os.Process.THREAD_PRIORITY_BACKGROUND).apply { start() }
        Handler(thread.looper)
    }

    private var attachedTo: Window? = null
    private var listener: Any? = null

    /** starts timing the activity's frames; called when it comes to the front */
    fun attach(activity: Activity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val window = activity.window ?: return
        if (attachedTo === window) return
        detachWindow()
        @Suppress("DEPRECATION")
        refreshHz = runCatching {
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) activity.display else activity.windowManager.defaultDisplay)?.refreshRate
        }.getOrNull()?.takeIf { it >= 30f } ?: 60f
        listen(window)
    }

    /** stops timing; called when the activity goes to the back */
    fun detach() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        detachWindow()
    }

    @RequiresApi(Build.VERSION_CODES.N)
    private fun listen(window: Window) {
        val l = Window.OnFrameMetricsAvailableListener { _, metrics, _ -> onFrame(metrics) }
        runCatching { window.addOnFrameMetricsAvailableListener(l, handler) }.onSuccess {
            attachedTo = window
            listener = l
        }
    }

    private fun detachWindow() {
        val window = attachedTo ?: return
        val l = listener
        attachedTo = null
        listener = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && l is Window.OnFrameMetricsAvailableListener) {
            runCatching { window.removeOnFrameMetricsAvailableListener(l) }
        }
    }

    @RequiresApi(Build.VERSION_CODES.N)
    private fun onFrame(metrics: FrameMetrics) {
        // the very first frame of a window is the whole layout being built, not something you'd feel as a stutter
        if (metrics.getMetric(FrameMetrics.FIRST_DRAW_FRAME) == 1L) return
        val totalNs = metrics.getMetric(FrameMetrics.TOTAL_DURATION)
        if (totalNs <= 0L) return
        val frameNs = (1_000_000_000f / refreshHz).toLong()
        val budgetNs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            metrics.getMetric(FrameMetrics.DEADLINE).takeIf { it in 1..(frameNs * 4) } ?: frameNs
        } else {
            frameNs
        }
        // twice the time a frame has is a refresh that showed the old picture: the stutter you can see
        val slow = totalNs > budgetNs * 2
        val ms = totalNs / 1_000_000
        val here = where
        synchronized(tallies) {
            val tally = tallies.getOrPut(here) { Tally() }
            tally.frames++
            if (slow) tally.slow++
            if (ms >= 700) tally.frozen++
            if (ms > tally.worstMs) tally.worstMs = ms
            // only the screens seen most are worth keeping
            if (tallies.size > 40) tallies.minByOrNull { it.value.frames }?.key?.let(tallies::remove)
        }
        countSecond(totalNs, slow, here)
    }

    private fun countSecond(totalNs: Long, slow: Boolean, here: String) {
        val now = SystemClock.uptimeMillis()
        if (secondStart == 0L) secondStart = now
        secondFrames++
        if (slow) secondSlow++
        if (totalNs > secondWorstNs) secondWorstNs = totalNs
        val elapsed = now - secondStart
        if (elapsed >= 1_000) publish(elapsed, here)
    }

    private fun publish(elapsed: Long, here: String) {
        val frames = secondFrames
        liveFlow.value = if (frames < 5) {
            // a still page draws next to nothing, which isn't lag
            Live(0, 0, 0, here, idle = true)
        } else {
            Live(
                fps = (frames * 1000 / elapsed.coerceAtLeast(1)).toInt(),
                slowPercent = secondSlow * 100 / frames,
                worstMs = (secondWorstNs / 1_000_000).toInt(),
                screen = here,
                idle = false,
            )
        }
        secondStart = SystemClock.uptimeMillis()
        secondFrames = 0
        secondSlow = 0
        secondWorstNs = 0L
    }

    // while the pill is up, a quiet second still gets published as "idle" instead of the last busy one staying up
    private val idleCheck = object : Runnable {
        override fun run() {
            if (!watching) return
            val now = SystemClock.uptimeMillis()
            if (secondStart == 0L || now - secondStart >= 1_200) publish((now - secondStart).coerceAtLeast(1), where)
            handler.postDelayed(this, 1_000)
        }
    }

    internal fun watch(on: Boolean) {
        handler.post {
            if (watching == on) return@post
            watching = on
            handler.removeCallbacks(idleCheck)
            if (on) handler.postDelayed(idleCheck, 1_000)
        }
    }

    /** the screens with the most frames, for a bug report; empty when nothing was timed */
    fun summary(): String {
        val rows = synchronized(tallies) {
            tallies.entries.filter { it.value.frames >= 30 }.sortedByDescending { it.value.frames }.take(12)
                .map { (name, t) ->
                    val pct = t.slow * 1000 / t.frames / 10.0
                    "$name: ${t.frames} frames, $pct% slow, ${t.frozen} frozen, worst ${t.worstMs} ms"
                }
        }
        if (rows.isEmpty()) return ""
        return "Screen: ${refreshHz.toInt()} Hz\n" + rows.joinToString("\n")
    }
}

/** keeps the meter timing while the app is in front, and shows its pill when that's switched on */
@Composable
fun LagMeterHost() {
    val context = LocalContext.current
    val (show) = rememberPreference(LagMeterKey, defaultValue = false)
    LifecycleResumeEffect(Unit) {
        context.activityOrNull()?.let(LagMeter::attach)
        onPauseOrDispose { LagMeter.detach() }
    }
    if (show) LagPill()
}

@Composable
private fun LagPill() {
    DisposableEffect(Unit) {
        LagMeter.watch(true)
        onDispose { LagMeter.watch(false) }
    }
    val live by LagMeter.live.collectAsState()
    val dot = when {
        live.idle || live.slowPercent < 5 -> Color(0xFF4ADE80)
        live.slowPercent < 15 -> Color(0xFFFACC15)
        else -> Color(0xFFF87171)
    }
    val text = if (live.idle) {
        "idle · ${live.screen}"
    } else {
        "${live.fps} fps · ${live.slowPercent}% slow · ${live.worstMs} ms · ${live.screen}"
    }
    // no clicks on it, so it never gets in the way of what's under it
    Box(Modifier.fillMaxSize().statusBarsPadding(), contentAlignment = Alignment.TopCenter) {
        Row(
            Modifier
                .padding(top = 2.dp)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.72f))
                .padding(horizontal = 10.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(dot))
            Spacer(Modifier.width(6.dp))
            Text(text, color = Color.White, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 1)
        }
    }
}
