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
 * so when searches start failing every worker rests together, a little longer each time, and goes gentler afterwards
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

    /** how many searches have worked, for a caller to see whether others got through while its own failed */
    @get:Synchronized
    var worked = 0
        private set

    /** waits for the rest to end and for this search's turn */
    suspend fun turn() {
        while (true) {
            val wait = synchronized(this) {
                val time = now()
                val start = maxOf(time, restUntil, nextStart)
                if (start <= time) {
                    nextStart = time + gap
                    0L
                } else {
                    start - time
                }
            }
            if (wait <= 0) return
            sleep(wait)
        }
    }

    @Synchronized
    fun succeeded() {
        worked++
        failedInRow = 0
        rests = 0
    }

    /** a few failures with nothing getting through in between means youtube is turning everything away */
    fun failed() {
        val seconds = synchronized(this) {
            // searches that were already on their way when the rest began
            if (now() < restUntil) return
            failedInRow++
            if (failedInRow < FAILURES_BEFORE_REST) return
            if (rests >= RESTS.size) throw ImportStalledException()
            val rest = RESTS[rests++]
            failedInRow = 0
            gap = (gap * 2).coerceIn(FIRST_GAP_MS, LONGEST_GAP_MS)
            restUntil = now() + rest * 1000L
            rest
        }
        onRest(seconds)
    }

    companion object {
        const val FAILURES_BEFORE_REST = 4

        /** seconds, one after another while nothing gets through: about 12 minutes in all */
        val RESTS = listOf(15, 30, 60, 90, 120, 180, 240)
        private const val FIRST_GAP_MS = 250L
        private const val LONGEST_GAP_MS = 1500L
    }
}
