// ImportFound.kt

package com.mochyy.mochymusic.importer

import android.content.Context
import com.mochyy.mochymusic.module.catalog.CatalogAlbumRef
import com.mochyy.mochymusic.module.catalog.CatalogArtistRef
import com.mochyy.mochymusic.module.catalog.SongItem
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import timber.log.Timber
import java.io.File

/** every song an import finds, written down the moment it's found, so one that was stopped or closed picks up where it was instead of searching again */
class ImportFound internal constructor(
    private val file: File,
    private val now: () -> Long = System::currentTimeMillis,
) {
    @Serializable
    private data class Found(
        val key: String,
        val at: Long,
        val id: String,
        val title: String,
        val artists: List<Pair<String, String?>>,
        val album: Pair<String, String>? = null,
        val seconds: Int? = null,
        val thumbnail: String,
        val explicit: Boolean = false,
        val videoType: String? = null,
    )

    private var loaded: HashMap<String, Found>? = null

    @Synchronized
    fun get(track: ImportedTrack): SongItem? = all()[keyOf(track)]?.let { found ->
        SongItem(
            id = found.id,
            title = found.title,
            artists = found.artists.map { (name, id) -> CatalogArtistRef(name = name, id = id) },
            album = found.album?.let { (name, id) -> CatalogAlbumRef(name = name, id = id) },
            duration = found.seconds,
            musicVideoType = found.videoType,
            thumbnail = found.thumbnail,
            explicit = found.explicit,
        )
    }

    @Synchronized
    fun add(track: ImportedTrack, song: SongItem) {
        val found = Found(
            key = keyOf(track),
            at = now(),
            id = song.id,
            title = song.title,
            artists = song.artists.map { it.name to it.id },
            album = song.album?.let { it.name to it.id },
            seconds = song.duration,
            thumbnail = song.thumbnail,
            explicit = song.explicit,
            videoType = song.musicVideoType,
        )
        all()[found.key] = found
        // one line per song: adding to the end is quick however long the list gets
        runCatching { file.appendText(json.encodeToString(found) + "\n") }
            .onFailure { Timber.w(it, "Couldn't save an import's progress") }
    }

    private fun all(): HashMap<String, Found> = loaded ?: load().also { loaded = it }

    private fun load(): HashMap<String, Found> {
        val songs = HashMap<String, Found>()
        runCatching {
            if (!file.exists()) return songs
            var lines = 0
            file.forEachLine { line ->
                lines++
                // the last line can be cut short when the app was closed in the middle of it
                val found = runCatching { json.decodeFromString<Found>(line) }.getOrNull() ?: return@forEachLine
                if (now() - found.at < KEEP_MS) songs[found.key] = found
            }
            if (songs.size < lines) {
                file.writeText(songs.values.joinToString("") { json.encodeToString(it) + "\n" })
            }
        }.onFailure { Timber.w(it, "Couldn't read an import's progress") }
        return songs
    }

    companion object {
        private const val FILE_NAME = "import_found.jsonl"
        private const val KEEP_MS = 14L * 24 * 60 * 60 * 1000
        private val json = Json { ignoreUnknownKeys = true }

        /** by the service's own id, or what the track is called and how long it is */
        private fun keyOf(track: ImportedTrack): String =
            track.sourceId ?: "${track.trackKey()}|${track.durationMs?.div(5000)}"

        @Volatile private var instance: ImportFound? = null

        fun get(context: Context): ImportFound = instance ?: synchronized(this) {
            instance ?: ImportFound(File(context.applicationContext.filesDir, FILE_NAME)).also { instance = it }
        }
    }
}
