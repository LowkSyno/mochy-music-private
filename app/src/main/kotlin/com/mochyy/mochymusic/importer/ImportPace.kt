// ImportPace.kt

package com.mochyy.mochymusic.importer

import kotlinx.coroutines.delay
import java.io.IOException

/** youtube wouldn't answer for a long while, so the import stops here instead of calling every song left "not found" */
class ImportStalledException(
    message: String = "YouTube stopped answering for now. The songs found so far are saved, so start the same import again in a while and it carries on from there.",
) : IOException(message)

/**
 * keeps a big import at a speed youtube puts up with. thousands of searches in a row get a phone turned away for a while,
 * so when searches start failing every worker rests together, a little longer each time, and goes gentler afterwards.
 * while they keep working it slowly runs more of them side by side
 */
class ImportPace(
    private val now: () -> Long = { System.nanoTime() / 1_000_000 },
    private val sleep: suspend (Long) -> Unit = { delay(it) },
    /** told how many seconds the rest takes */
    private val onRest: (Int) -> Unit = {},
) {
    private var failedInRow = 0
    private var rests = 0
    private var restUntil = 0L
    private var gap = 0L
    private var nextStart = 0L
    private var running = 0
    private var streak = 0
    private var ceiling = MOST_AT_ONCE

    /** how many searches may run side by side right now */
    @get:Synchronized
    var atOnce = FIRST_AT_ONCE
        private set

    /** how many searches have worked, for a caller to see whether others got through while its own failed */
    @get:Synchronized
    var worked = 0
        private set

    /** waits for the rest to end and for this search's turn. every turn ends with done() */
    suspend fun turn() {
        while (true) {
            val wait = synchronized(this) {
                val time = now()
                val start = maxOf(time, restUntil, nextStart)
                when {
                    start > time -> start - time
                    running >= atOnce -> SLOT_CHECK_MS
                    else -> {
                        running++
                        nextStart = time + gap
                        0L
                    }
                }
            }
            if (wait <= 0) return
            sleep(wait)
        }
    }

    /** the search came back, whatever it brought */
    @Synchronized
    fun done() {
        running--
    }

    @Synchronized
    fun succeeded() {
        worked++
        failedInRow = 0
        rests = 0
        if (++streak < STREAK_TO_SPEED_UP) return
        streak = 0
        if (atOnce < ceiling) atOnce++
        gap = if (gap <= FIRST_GAP_MS) 0L else gap / 2
    }

    /** a few failures with nothing getting through in between means youtube is turning everything away */
    fun failed() {
        val seconds = synchronized(this) {
            // searches that were already on their way when the rest began
            if (now() < restUntil) return
            failedInRow++
            streak = 0
            if (failedInRow < FAILURES_BEFORE_REST) return
            if (rests >= RESTS.size) throw ImportStalledException()
            val rest = RESTS[rests++]
            failedInRow = 0
            // this many was too many, so it stays under that from here on
            if (atOnce > AFTER_REST) ceiling = maxOf(atOnce - 1, AFTER_REST + 1)
            atOnce = AFTER_REST
            gap = (gap * 2).coerceIn(FIRST_GAP_MS, LONGEST_GAP_MS)
            restUntil = now() + rest * 1000L
            rest
        }
        onRest(seconds)
    }

    companion object {
        const val FAILURES_BEFORE_REST = 4
        const val FIRST_AT_ONCE = 4
        const val MOST_AT_ONCE = 8
        const val AFTER_REST = 2
        const val STREAK_TO_SPEED_UP = 15
        private const val SLOT_CHECK_MS = 25L

        /** seconds, one after another while nothing gets through: about 12 minutes in all */
        val RESTS = listOf(15, 30, 60, 90, 120, 180, 240)
        private const val FIRST_GAP_MS = 250L
        private const val LONGEST_GAP_MS = 1500L
    }
}
