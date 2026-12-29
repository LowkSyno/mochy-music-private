// loops people collected by hand for songs the big services have none for: one list, by ViviMusic's maintainers.
// ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import kotlinx.serialization.json.JsonObject

internal object CommunityLoops {
    private const val ListUrl = "https://vivimusicanvas.mkmdevilmi.workers.dev/canvas.json"
    private const val KeepMs = 30L * 60 * 1000

    class Loop(val song: String, val artist: String, val album: String, val url: String)

    @Volatile private var loops: List<Loop> = emptyList()
    @Volatile private var readAt = 0L

    fun find(title: String, artist: String): CanvasArtwork? = pick(all(), title, artist)

    @Synchronized
    private fun all(): List<Loop> {
        val now = System.currentTimeMillis()
        if (loops.isNotEmpty() && now - readAt < KeepMs) return loops
        try {
            loops = read(canvasText(ListUrl))
        } catch (e: CanvasWebException) {
            // an old list beats none
            if (loops.isEmpty()) throw e
        }
        readAt = now
        return loops
    }

    internal fun read(text: String): List<Loop> = parseCanvasJson(text).list("items").filterIsInstance<JsonObject>().mapNotNull { item ->
        Loop(
            song = item.text("song") ?: return@mapNotNull null,
            artist = item.text("artist") ?: return@mapNotNull null,
            album = item.text("album").orEmpty(),
            url = item.text("url")?.takeIf { it.startsWith("https://") } ?: return@mapNotNull null,
        )
    }

    internal fun pick(loops: List<Loop>, title: String, artist: String): CanvasArtwork? {
        val wanted = splitArtists(artist)
        if (wanted.isEmpty()) return null
        val name = title.titleForMatch()
        val hit = loops.firstOrNull { loop -> loop.song.titleForMatch() == name && splitArtists(loop.artist).any { it in wanted } } ?: return null
        return canvasOf(hit.url, null, hit.song, hit.artist, hit.album.ifBlank { null })
    }
}
