// Reactions.kt
// a tap on what a friend is playing sends them an emoji, live over the realtime connection friends already use.
// nothing is stored: a friend whose app is closed simply doesn't see it

package com.mochyy.mochymusic.social

import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.broadcast
import io.github.jan.supabase.realtime.broadcastFlow
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.Serializable
import timber.log.Timber

/** what goes over the wire: who sent it, which emoji, and the song it was about */
@Serializable
data class ReactionWire(val from: String, val emoji: String, val song: String? = null)

/** a reaction that arrived, already matched to the friend who sent it */
data class IncomingReaction(val friend: Friend, val emoji: String, val song: String?)

object Reactions {
    /** the only emoji that can be sent or received, so nobody can push random text into your toasts */
    val Emoji = listOf("🔥", "😭", "🥹", "🙏", "💀", "🎧")

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val _incoming = MutableSharedFlow<IncomingReaction>(extraBufferCapacity = 8)
    /** reactions as they arrive, for the friends tab's floating emoji */
    val incoming: SharedFlow<IncomingReaction> = _incoming.asSharedFlow()

    // when each friend last got one from you, so a held finger can't flood them
    private val lastSent = HashMap<String, Long>()
    private const val GapMs = 2_500L

    /** hooked onto your own live channel before it subscribes */
    internal fun listen(channel: RealtimeChannel, scope: CoroutineScope) {
        channel.broadcastFlow<ReactionWire>(event = "react").onEach { wire ->
            if (wire.emoji !in Emoji) return@onEach
            // only friends: anyone else who somehow knows your id is ignored
            val friend = Social.friends.value.firstOrNull { it.profile.id == wire.from } ?: return@onEach
            val song = wire.song?.take(80)
            _incoming.tryEmit(IncomingReaction(friend, wire.emoji, song))
            val name = friend.profile.displayName.ifBlank { friend.profile.username }
            withContext(Dispatchers.Main) {
                com.mochyy.mochymusic.ui.component.TopToaster.show(
                    if (song != null) "$name reacted ${wire.emoji} to $song" else "$name sent you ${wire.emoji}",
                    iconRes = com.mochyy.mochymusic.R.drawable.group,
                )
            }
        }.launchIn(scope)
    }

    /** sends [emoji] to [friend]; false when it was too soon after the last one or couldn't be sent */
    fun send(friend: Friend, emoji: String): Boolean {
        if (emoji !in Emoji || com.mochyy.mochymusic.utils.OfflineMode.isOn) return false
        val me = Social.myId() ?: return false
        val client = Social.client() ?: return false
        val now = System.currentTimeMillis()
        val id = friend.profile.id
        synchronized(lastSent) {
            if (now - (lastSent[id] ?: 0L) < GapMs) return false
            lastSent[id] = now
        }
        val song = friend.presence?.takeIf { friend.shownStatus != "offline" }?.songTitle
        scope.launch {
            // join their channel just long enough to say it, then leave
            val ch = client.channel("social-$id") { broadcast { receiveOwnBroadcasts = false } }
            runCatching {
                withTimeoutOrNull(8_000) {
                    ch.subscribe(blockUntilSubscribed = true)
                    ch.broadcast(event = "react", message = ReactionWire(me, emoji, song))
                }
            }.onFailure { Timber.w(it, "Couldn't send a reaction") }
            runCatching { client.realtime.removeChannel(ch) }
        }
        return true
    }
}
