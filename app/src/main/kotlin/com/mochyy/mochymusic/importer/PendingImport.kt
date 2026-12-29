// PendingImport.kt
// the import that's running, kept in a file until it's finished, so one the phone closed halfway carries on by itself

package com.mochyy.mochymusic.importer

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import timber.log.Timber
import java.io.File

@Serializable
internal data class SavedImport(
    val parsed: ParsedImport,
    val options: ImportOptions,
    val startedAt: Long,
    /** the import it was started as, so undoing it still takes everything back */
    val sessionId: Long? = null,
    /** how often it was picked up again; one that keeps failing isn't tried for ever */
    val tries: Int = 0,
)

internal class PendingImport(private val file: File, private val now: () -> Long = System::currentTimeMillis) {

    val exists: Boolean get() = file.exists()

    @Synchronized
    fun save(import: SavedImport) {
        runCatching {
            // written beside it first: being closed halfway must not leave half a file
            val fresh = File(file.path + ".new")
            fresh.writeText(json.encodeToString(import))
            if (!fresh.renameTo(file)) {
                file.delete()
                fresh.renameTo(file)
            }
        }.onFailure { Timber.w(it, "Couldn't save the running import") }
    }

    /** the one to carry on with, counted as another try; null when there's none worth it */
    @Synchronized
    fun next(): SavedImport? {
        if (!file.exists()) return null
        val saved = runCatching { json.decodeFromString<SavedImport>(file.readText()) }.getOrNull()
        if (saved == null || saved.tries >= MOST_TRIES || now() - saved.startedAt > KEEP_MS) {
            clear()
            return null
        }
        return saved.copy(tries = saved.tries + 1).also(::save)
    }

    @Synchronized
    fun clear() {
        file.delete()
    }

    companion object {
        const val FILE_NAME = "pending_import.json"
        const val MOST_TRIES = 12
        private const val KEEP_MS = 3L * 24 * 60 * 60 * 1000
        private val json = Json { ignoreUnknownKeys = true }

        fun of(context: Context) = PendingImport(File(context.applicationContext.filesDir, FILE_NAME))
    }
}
