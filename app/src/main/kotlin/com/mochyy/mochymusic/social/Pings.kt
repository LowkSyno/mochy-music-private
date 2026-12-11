// Pings.kt
// listening pings: a heads up when a friend starts listening, and songs friends send each other. both ride the live
// connection friends already use, so nothing new is stored on the server; songs you get are kept on this phone only

package com.mochyy.mochymusic.social

import android.Manifest
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.datastore.preferences.core.edit
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ProcessLifecycleOwner
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.utils.OfflineMode
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.broadcast
import io.github.jan.supabase.realtime.broadcastFlow
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import timber.log.Timber

/** a song as it goes over the wire to a friend */
@Serializable
data class SongWire(val from: String, val id: String, val title: String, val artist: String = "", val art: String? = null)

/** a song a friend sent you, and when it arrived */
@Serializable
data class SentSong(val from: String, val id: String, val title: String, val artist: String = "", val art: String? = null, val at: Long = 0L)

/** something a friend did that's worth a heads up */
sealed interface Ping {
    val friend: Friend

    /** they just pressed play after a while of nothing */
    data class Started(override val friend: Friend) : Ping

    /** they sent you a song */
    data class Sent(override val friend: Friend, val song: SentSong) : Ping
}

object Pings {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val json = Json { ignoreUnknownKeys = true }

    private val _events = MutableSharedFlow<Ping>(extraBufferCapacity = 8)
    /** pings while the app is on screen, shown as toasts by FriendPingHost; when it isn't, they're notifications */
    val events: SharedFlow<Ping> = _events.asSharedFlow()

    // one "started listening" per friend in this long, so someone skipping around doesn't buzz you all evening
    private const val StartedGapMs = 45 * 60_000L
    private val lastStarted = HashMap<String, Long>()

    // a held finger can't send someone ten songs
    private const val SendGapMs = 4_000L
    private val lastSentTo = HashMap<String, Long>()

    private const val InboxSize = 40
    private const val ListeningChannel = "friends_listening"
    private const val SongsChannel = "friends_songs"

    /** only ids a song can really have (youtube's), so a friend's app can't slip in anything else */
    private val SongId = Regex("^[A-Za-z0-9_-]{5,64}$")

    fun canSend(songId: String?): Boolean = songId != null && SongId.matches(songId)

    private fun Friend.name(): String = profile.displayName.ifBlank { profile.username }

    // ---- started listening ----------------------------------------------------------------------------------------

    /** called with each live status change, before the friends list takes it in */
    internal fun onPresence(context: Context, before: Friend, row: PresenceRow) {
        val after = before.copy(presence = row)
        val listeningNow = after.shownStatus != "offline" && row.songTitle != null
        val wasListening = before.shownStatus != "offline" && before.presence?.songTitle != null
        if (!listeningNow || wasListening) return
        scope.launch {
            if (!context.dataStore.get(SocialPingsKey, true) || !wants(context, before.profile.id)) return@launch
            val now = System.currentTimeMillis()
            synchronized(lastStarted) {
                if (now - (lastStarted[before.profile.id] ?: 0L) < StartedGapMs) return@launch
                lastStarted[before.profile.id] = now
            }
            deliver(context, Ping.Started(after))
        }
    }

    // ---- sending songs ------------------------------------------------------------------------------------------

    /** sends [song] to [friend]; false when it was too soon after the last one or can't be sent at all */
    fun send(friend: Friend, song: TasteSong): Boolean {
        if (OfflineMode.isOn || !canSend(song.id)) return false
        val me = Social.myId() ?: return false
        val client = Social.client() ?: return false
        val id = friend.profile.id
        val now = System.currentTimeMillis()
        synchronized(lastSentTo) {
            if (now - (lastSentTo[id] ?: 0L) < SendGapMs) return false
            lastSentTo[id] = now
        }
        scope.launch {
            // join their channel just long enough to hand it over, then leave, like reactions do
            val ch = client.channel("social-$id") { broadcast { receiveOwnBroadcasts = false } }
            runCatching {
                withTimeoutOrNull(8_000) {
                    ch.subscribe(blockUntilSubscribed = true)
                    ch.broadcast(event = "song", message = SongWire(me, song.id, song.title.take(120), song.artist.take(120), song.art))
                }
            }.onFailure { Timber.w(it, "Couldn't send a song") }
            runCatching { client.realtime.removeChannel(ch) }
        }
        return true
    }

    /** hooked onto your own live channel before it subscribes */
    internal fun listen(context: Context, channel: RealtimeChannel, scope: CoroutineScope) {
        channel.broadcastFlow<SongWire>(event = "song").onEach { wire ->
            // only friends, and only real song ids and https pictures
            val friend = Social.friends.value.firstOrNull { it.profile.id == wire.from } ?: return@onEach
            if (!canSend(wire.id) || wire.title.isBlank()) return@onEach
            val song = SentSong(
                from = wire.from,
                id = wire.id,
                title = wire.title.take(120),
                artist = wire.artist.take(120),
                art = wire.art?.takeIf { it.startsWith("https://") && it.length < 600 },
                at = System.currentTimeMillis(),
            )
            keep(context, song)
            if (wants(context, friend.profile.id)) deliver(context, Ping.Sent(friend, song))
        }.launchIn(scope)
    }

    // ---- what you got ---------------------------------------------------------------------------------------------

    private fun parseInbox(raw: String?): List<SentSong> =
        raw?.let { runCatching { json.decodeFromString<List<SentSong>>(it) }.getOrNull() }.orEmpty()

    /** songs friends sent you, newest first */
    fun inbox(context: Context): Flow<List<SentSong>> = context.dataStore.data.map { parseInbox(it[SocialInboxKey]) }

    private suspend fun keep(context: Context, song: SentSong) {
        runCatching {
            context.dataStore.edit { prefs ->
                val list = listOf(song) + parseInbox(prefs[SocialInboxKey]).filterNot { it.from == song.from && it.id == song.id }
                prefs[SocialInboxKey] = json.encodeToString(list.take(InboxSize))
            }
        }.onFailure { Timber.w(it, "Couldn't keep a sent song") }
    }

    // ---- muting -----------------------------------------------------------------------------------------------------

    private fun muted(raw: String?): Set<String> = raw.orEmpty().split(',').filter { it.isNotBlank() }.toSet()

    /** friends you muted, kept up to date */
    fun mutedFriends(context: Context): Flow<Set<String>> = context.dataStore.data.map { muted(it[SocialMutedPingsKey]) }

    suspend fun setMuted(context: Context, friendId: String, mute: Boolean) {
        context.dataStore.edit { prefs ->
            val now = muted(prefs[SocialMutedPingsKey]).let { if (mute) it + friendId else it - friendId }
            prefs[SocialMutedPingsKey] = now.joinToString(",")
        }
    }

    // not muted, and you're not on do not disturb
    private fun wants(context: Context, friendId: String): Boolean {
        if (friendId in muted(context.dataStore.get(SocialMutedPingsKey, ""))) return false
        return SocialStatus.of(context.dataStore.get(SocialStatusKey, SocialStatus.ONLINE.name)) != SocialStatus.DND
    }

    // ---- showing them -----------------------------------------------------------------------------------------------

    private fun appOnScreen(): Boolean =
        ProcessLifecycleOwner.get().lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)

    private fun deliver(context: Context, ping: Ping) {
        if (appOnScreen()) _events.tryEmit(ping) else notify(context, ping)
    }

    private fun notify(context: Context, ping: Ping) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = NotificationManagerCompat.from(context)
        // "started listening" is quiet so it never talks over your music; a song someone sent you makes its sound
        runCatching {
            manager.createNotificationChannel(
                NotificationChannelCompat.Builder(ListeningChannel, NotificationManagerCompat.IMPORTANCE_LOW)
                    .setName("Friends listening")
                    .setDescription("When a friend starts listening")
                    .build(),
            )
            manager.createNotificationChannel(
                NotificationChannelCompat.Builder(SongsChannel, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                    .setName("Songs from friends")
                    .setDescription("When a friend sends you a song")
                    .build(),
            )
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP) ?: return
        val pending = PendingIntent.getActivity(context, 2001, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val name = ping.friend.name()
        val (channel, title, text) = when (ping) {
            is Ping.Started -> {
                val p = ping.friend.presence
                Triple(ListeningChannel, "$name started listening 🎧", listOfNotNull(p?.songTitle, p?.songArtist?.takeIf { it.isNotBlank() }).joinToString(" · "))
            }
            is Ping.Sent -> Triple(SongsChannel, "$name sent you a song", listOf(ping.song.title, ping.song.artist).filter { it.isNotBlank() }.joinToString(" · "))
        }
        val notification = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.mochy_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_SOCIAL)
            .build()
        // one per friend and kind, so a new one replaces the old instead of stacking up
        val id = 2100 + ((ping.friend.profile.id.hashCode() and 0x3ff) shl 1) + if (ping is Ping.Sent) 1 else 0
        runCatching { manager.notify(id, notification) }.onFailure { Timber.w(it, "Couldn't show a ping") }
    }
}
