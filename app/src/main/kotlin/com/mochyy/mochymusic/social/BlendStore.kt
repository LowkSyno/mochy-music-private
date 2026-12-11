// Blends saved to your library: a real playlist that gets mixed again once a day from everyone's latest taste

package com.mochyy.mochymusic.social

import android.content.Context
import androidx.datastore.preferences.core.edit
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.db.entities.PlaylistEntity
import com.mochyy.mochymusic.db.entities.PlaylistSongMap
import com.mochyy.mochymusic.models.MediaMetadata
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import timber.log.Timber
import java.time.LocalDateTime

/** a Blend in your library: who's in it (blendKey), its playlist, and the day it was last mixed */
data class SavedBlend(val key: String, val playlistId: String, val day: Long)

object BlendStore {
    private val lock = Mutex()

    private fun parse(raw: String): List<SavedBlend> = raw.lines().mapNotNull { line ->
        val parts = line.split('|')
        val day = parts.getOrNull(2)?.toLongOrNull() ?: return@mapNotNull null
        SavedBlend(parts[0], parts[1], day).takeIf { it.key.isNotBlank() && it.playlistId.isNotBlank() }
    }

    private suspend fun store(context: Context, list: List<SavedBlend>) {
        context.dataStore.edit { prefs ->
            prefs[SocialSavedBlendsKey] = list.joinToString("\n") { "${it.key}|${it.playlistId}|${it.day}" }
        }
    }

    /** every saved Blend, kept up to date */
    fun saved(context: Context): Flow<List<SavedBlend>> =
        context.dataStore.data.map { parse(it[SocialSavedBlendsKey].orEmpty()) }

    /** "Blend · You + Alex", "Blend · You + Alex + Sam", and past three friends "Blend · You + 4 friends" */
    fun playlistName(friendNames: List<String>): String = "Blend · You + " + when {
        friendNames.size <= 2 -> friendNames.joinToString(" + ")
        else -> "${friendNames.size} friends"
    }

    /** puts [songs] in the Blend's playlist, making the playlist the first time; gives back its id */
    suspend fun save(context: Context, database: MusicDatabase, key: String, name: String, songs: List<BlendSong>): String =
        lock.withLock {
            withContext(Dispatchers.IO) {
                val list = parse(context.dataStore.get(SocialSavedBlendsKey, ""))
                // a playlist you deleted gets made again rather than written into nothing
                val id = list.firstOrNull { it.key == key }?.playlistId?.takeIf { database.playlistEntity(it) != null }
                    ?: PlaylistEntity(name = name, description = "Made by Re:Play Blend, mixed again every day")
                        .also { database.insert(it) }.id
                writeSongs(database, id, songs)
                store(context, list.filterNot { it.key == key } + SavedBlend(key, id, blendDay()))
                id
            }
        }

    /**
     * Once a day: mixes each saved Blend again from everyone's latest taste and rewrites its playlist. Cheap to call
     * often, it does nothing until the day changes. A Blend whose playlist you deleted is forgotten, and one where a
     * friend's side can't be read today keeps yesterday's mix.
     */
    suspend fun refreshSaved(context: Context, database: MusicDatabase) {
        if (!lock.tryLock()) return
        try {
            withContext(Dispatchers.IO) {
                val me = Social.myId() ?: return@withContext
                val today = blendDay()
                val list = parse(context.dataStore.get(SocialSavedBlendsKey, ""))
                if (list.none { it.day < today }) return@withContext
                val mine = Social.localTaste(database).takeIf { it.isNotEmpty() } ?: return@withContext
                val friendIds = list.filter { it.day < today }.flatMap { it.key.split(',') }.filter { it != me }.distinct()
                val tastes = Social.tastesOf(friendIds).getOrNull() ?: return@withContext
                val next = list.mapNotNull { saved ->
                    if (saved.day >= today) return@mapNotNull saved
                    if (database.playlistEntity(saved.playlistId) == null) return@mapNotNull null
                    val friends = saved.key.split(',').filter { it != me }
                        .mapNotNull { id -> tastes[id]?.let { BlendMember(id, "", it) } }
                    if (friends.isEmpty()) return@mapNotNull saved
                    writeSongs(database, saved.playlistId, mixBlend(listOf(BlendMember(me, "You", mine)) + friends, today))
                    saved.copy(day = today)
                }
                store(context, next)
            }
        } catch (t: Throwable) {
            if (t is kotlinx.coroutines.CancellationException) throw t
            Timber.w(t, "Couldn't refresh saved Blends")
        } finally {
            lock.unlock()
        }
    }

    // songs a friend plays may not be on this phone yet, so they're added (not to your library, just known) first
    private suspend fun writeSongs(database: MusicDatabase, playlistId: String, songs: List<BlendSong>) {
        database.withTransaction {
            songs.forEach { b ->
                val artists = b.song.artist.split(", ").filter { it.isNotBlank() }.map { MediaMetadata.Artist(null, it) }
                insert(MediaMetadata(b.song.id, b.song.title, artists, -1, b.song.art))
            }
            clearPlaylist(playlistId)
            songs.forEachIndexed { index, b -> insert(PlaylistSongMap(playlistId = playlistId, songId = b.song.id, position = index)) }
            playlistEntity(playlistId)?.let { update(it.copy(lastUpdateTime = LocalDateTime.now())) }
        }
    }
}
