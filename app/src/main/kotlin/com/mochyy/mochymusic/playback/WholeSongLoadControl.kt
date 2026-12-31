// WholeSongLoadControl.kt
// loads the playing song to its end instead of a minute ahead, when that's switched on. the idea is BitChord's smart track
// buffering (GPL v3) by TeamBitChord; this one leans on the player's own loading, so every byte still goes through the song cache

package com.mochyy.mochymusic.playback

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.upstream.DefaultAllocator

@UnstableApi
internal class WholeSongLoadControl(
    private val allowed: () -> Boolean,
    private val roomBytes: Int = wholeSongRoom(Runtime.getRuntime().maxMemory()),
) : DefaultLoadControl(
    DefaultAllocator(true, C.DEFAULT_BUFFER_SEGMENT_SIZE),
    MinBufferMs,
    MaxBufferMs,
    StartBufferMs,
    RestartBufferMs,
    TargetBytes,
    /* prioritizeTimeOverSizeThresholds = */ true,
    /* backBufferDurationMs = */ 0,
    /* retainBackBufferFromKeyframe = */ false,
) {
    override fun shouldContinueLoading(parameters: LoadControl.Parameters): Boolean {
        // always asked, it keeps track of whether it's filling up or draining
        val usual = super.shouldContinueLoading(parameters)
        return usual || loadsOn(
            playing = parameters.playWhenReady,
            positionUs = parameters.playbackPositionUs,
            usedBytes = allocator.totalBytesAllocated,
            roomBytes = roomBytes,
            allowed = allowed,
        )
    }

    private companion object {
        // 15 s always, so a 24/192 dac stream keeps it even past the 6 mb cap, then up to 60 s while it fits under the cap so a weak signal doesn't stall the song
        const val MinBufferMs = 15_000
        const val MaxBufferMs = 60_000
        const val StartBufferMs = 1_500
        const val RestartBufferMs = 3_000
        const val TargetBytes = 6 * 1024 * 1024
    }
}

/** [positionUs] is below zero while it's a later song being loaded: those keep to the usual minute */
internal inline fun loadsOn(playing: Boolean, positionUs: Long, usedBytes: Int, roomBytes: Int, allowed: () -> Boolean): Boolean =
    playing && positionUs >= 0L && usedBytes < roomBytes && allowed()

/** a fifth of what the app may use, enough for any normal song and most lossless ones without squeezing the rest out */
internal fun wholeSongRoom(maxMemory: Long): Int =
    (maxMemory / 5).coerceIn(12L * 1024 * 1024, 64L * 1024 * 1024).toInt()
