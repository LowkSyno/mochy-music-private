// re:play's friends: your account, your friends and their requests, and the live "listening to" status everyone sees,
// all kept on the supabase project set up from backend/supabase/schema.sql

package com.mochyy.mochymusic.social

import android.content.Context
import androidx.datastore.preferences.core.edit
import com.mochyy.mochymusic.BuildConfig
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.realtime.PostgresAction
import io.github.jan.supabase.realtime.Realtime
import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.decodeRecord
import io.github.jan.supabase.realtime.postgresChangeFlow
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import timber.log.Timber
import java.time.Instant

/** your own row: the name friends search for and the code you share */
@Serializable
data class SocialProfile(
    val id: String,
    val username: String,
    @SerialName("display_name") val displayName: String = "",
    @SerialName("friend_code") val friendCode: String,
    /** when their picture last changed, so it's only downloaded again when it did */
    @SerialName("avatar_at") val avatarAt: String? = null,
    /** set only from supabase's dashboard: "owner" marks re:play's owner, the app can't write it */
    val badge: String? = null,
)

// what a new profile sends: the picture comes later, on its own
@Serializable
private data class NewProfile(
    val id: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("friend_code") val friendCode: String,
)

@Serializable
private data class AvatarRow(val id: String, val avatar: String? = null)

@Serializable
private data class CardRow(val id: String, val card: String? = null)

@Serializable
private data class ShowcaseRow(val id: String, val showcase: kotlinx.serialization.json.JsonElement? = null)

/** one of someone's most played songs, as Blend mixes them */
@Serializable
data class TasteSong(
    val id: String,
    val title: String,
    val artist: String = "",
    val art: String? = null,
)

/** someone's taste for Blend: up to 50 of their most played songs, most played first */
@Serializable
private data class TasteRow(
    @SerialName("user_id") val userId: String,
    val songs: List<TasteSong>,
    @SerialName("updated_at") val updatedAt: String? = null,
)

// every profile read leaves the picture out; pictures are fetched separately and only when they changed
private val ProfileColumns = io.github.jan.supabase.postgrest.query.Columns.raw("id,username,display_name,friend_code,avatar_at,badge")

@Serializable
private data class Friendship(
    val requester: String,
    val addressee: String,
    val status: String,
    @SerialName("created_at") val createdAt: String? = null,
)

/** what a friend is up to, as their card shows it */
@Serializable
data class PresenceRow(
    @SerialName("user_id") val userId: String,
    val status: String = "offline",
    @SerialName("song_id") val songId: String? = null,
    @SerialName("song_title") val songTitle: String? = null,
    @SerialName("song_artist") val songArtist: String? = null,
    @SerialName("song_artwork") val songArtwork: String? = null,
    @SerialName("jam_code") val jamCode: String? = null,
    @SerialName("updated_at") val updatedAt: String? = null,
)

/** how long someone listened in one week (monday to sunday), for the friends leaderboard */
@Serializable
private data class WeekRow(
    @SerialName("user_id") val userId: String,
    @SerialName("week_start") val weekStart: String,
    val minutes: Int,
)

/** one line of the weekly leaderboard; lastRank is where they were last week, for the up and down arrows */
data class BoardEntry(
    val userId: String,
    val name: String,
    val isMe: Boolean,
    val minutes: Int,
    val rank: Int,
    val lastRank: Int?,
    val owner: Boolean = false,
)

/** the four statuses: online green, idle yellow, do not disturb red, and appear offline (which hides your music too) */
enum class SocialStatus(val wire: String) {
    ONLINE("online"), IDLE("idle"), DND("dnd"), INVISIBLE("offline");

    companion object {
        fun of(wire: String?): SocialStatus = entries.firstOrNull { it.name == wire || it.wire == wire } ?: ONLINE
    }
}

/** a friend for the friends page: who they are and, once their status arrives, what they're doing */
data class Friend(
    val profile: SocialProfile,
    val presence: PresenceRow?,
    /** when you two became friends (when the request was sent), for "friends since" */
    val since: String? = null,
) {
    /** what their dot shows: someone who stopped checking in a while ago reads as offline, whatever they last said */
    val shownStatus: String
        get() {
            val p = presence ?: return "offline"
            val seen = serverTime(p.updatedAt) ?: return "offline"
            return if (Instant.now().toEpochMilli() - seen.toEpochMilli() > StaleAfterMs) "offline" else p.status
        }
}

/** a server time as an Instant: the database sends "+00:00" offsets that Instant.parse turns down on some Androids */
internal fun serverTime(text: String?): Instant? {
    if (text.isNullOrBlank()) return null
    return runCatching { Instant.parse(text) }.getOrNull()
        ?: runCatching { java.time.OffsetDateTime.parse(text).toInstant() }.getOrNull()
        ?: runCatching { java.time.OffsetDateTime.parse(text.replace(' ', 'T')).toInstant() }.getOrNull()
        ?: runCatching { java.time.OffsetDateTime.parse(text.replace(' ', 'T') + ":00").toInstant() }.getOrNull()
}

/** for an offline friend whose app went quiet: how long ago they were last around, or null when they chose to look offline */
fun Friend.lastSeen(): String? {
    val p = presence ?: return null
    if (p.status == "offline") return null
    val seen = serverTime(p.updatedAt) ?: return null
    val mins = (Instant.now().toEpochMilli() - seen.toEpochMilli()) / 60_000L
    return when {
        mins < 60 -> "Last seen ${mins}m ago"
        mins < 24 * 60 -> "Last seen ${mins / 60}h ago"
        mins < 7 * 24 * 60 -> "Last seen ${mins / (24 * 60)}d ago"
        else -> null
    }
}

/** a request someone sent you, or one you sent that's still waiting */
data class FriendRequest(val profile: SocialProfile, val incoming: Boolean)

/** how far along signing in is, for the friends page */
sealed interface SocialState {
    /** no server set up in this build or in settings */
    data object NotSetUp : SocialState
    data object Connecting : SocialState
    /** signed in, but no username picked yet */
    data object NeedsProfile : SocialState
    data class Ready(val me: SocialProfile) : SocialState
    data class Failed(val message: String) : SocialState
}

// a friend who hasn't checked in for this long is shown offline (the app was closed or lost its connection)
private const val StaleAfterMs = 6 * 60_000L
// online with nothing playing for this long reads as idle
private const val AutoIdleMs = 10 * 60_000L
// how often you check in while the app runs, so friends know you're still there
private const val HeartbeatMs = 2 * 60_000L
private const val OfflineMessage = "Offline mode is on. Turn it off in Settings → App behaviour to see your friends."
// no ambiguous letters, so a code read out loud can't be typed wrong
private const val CodeLetters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

object Social {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()
    // one status send at a time: two at once could land out of order and leave friends seeing the older song
    private val sendLock = Mutex()
    private var client: SupabaseClient? = null
    private var appContext: Context? = null

    private val _state = MutableStateFlow<SocialState>(SocialState.Connecting)
    val state: StateFlow<SocialState> = _state

    private val _friends = MutableStateFlow<List<Friend>>(emptyList())
    val friends: StateFlow<List<Friend>> = _friends

    private val _requests = MutableStateFlow<List<FriendRequest>>(emptyList())
    val requests: StateFlow<List<FriendRequest>> = _requests

    private val _avatars = MutableStateFlow<Map<String, ByteArray>>(emptyMap())
    /** friends' pictures by their id, small jpegs ready for coil */
    val avatars: StateFlow<Map<String, ByteArray>> = _avatars
    private val avatarVersions = HashMap<String, String?>()

    private val _board = MutableStateFlow<List<BoardEntry>>(emptyList())
    val board: StateFlow<List<BoardEntry>> = _board

    private val _cards = MutableStateFlow<Map<String, String>>(emptyMap())
    /** friends' card looks by their id, as cardLookOf reads them; missing until they open the new Re:Play */
    val cards: StateFlow<Map<String, String>> = _cards
    private var cardWatch: Job? = null

    private val _showcases = MutableStateFlow<Map<String, Showcase>>(emptyMap())
    /** friends' profile showcases (favorites, profile song, badges, name style) by their id */
    val showcases: StateFlow<Map<String, Showcase>> = _showcases
    private var showcaseWatch: Job? = null
    private var bannerWatch: Job? = null

    private var liveChannel: RealtimeChannel? = null
    @Volatile private var loadedOnce = false

    private fun toast(text: String) {
        scope.launch(Dispatchers.Main) { com.mochyy.mochymusic.ui.component.TopToaster.show(text, iconRes = com.mochyy.mochymusic.R.drawable.group) }
    }
    private var heartbeat: Job? = null

    /** the server this build talks to: the one typed into settings first, else the one built in */
    fun config(context: Context): Pair<String, String>? {
        val prefs = context.dataStore
        val url = prefs.get(SocialServerUrlKey, "").ifBlank { BuildConfig.SUPABASE_URL }.trim().trimEnd('/')
        val key = prefs.get(SocialServerKeyKey, "").ifBlank { BuildConfig.SUPABASE_ANON_KEY }.trim()
        if (!url.startsWith("https://") || key.isBlank()) return null
        return url to key
    }

    fun client(): SupabaseClient? = client

    fun myId(): String? = client?.auth?.currentUserOrNull()?.id

    /** signs in (with an anonymous account the first time) and loads your profile and friends; safe to call again */
    fun start(context: Context) {
        val app = context.applicationContext
        appContext = app
        scope.launch {
            lock.withLock {
                val cfg = config(app)
                if (cfg == null) {
                    _state.value = SocialState.NotSetUp
                    return@withLock
                }
                // offline mode means no internet for anything, friends included
                if (com.mochyy.mochymusic.utils.OfflineMode.isOn) {
                    _state.value = SocialState.Failed(OfflineMessage)
                    return@withLock
                }
                if (_state.value is SocialState.Ready) return@withLock
                _state.value = SocialState.Connecting
                try {
                    val c = client ?: createSupabaseClient(cfg.first, cfg.second) {
                        install(Auth)
                        install(Postgrest)
                        install(Realtime)
                    }.also { client = it }
                    c.auth.awaitInitialization()
                    if (c.auth.currentUserOrNull() == null) c.auth.signInAnonymously()
                    val uid = myId() ?: error("Couldn't sign in")
                    val me = c.from("profiles").select(ProfileColumns) { filter { eq("id", uid) } }.decodeSingleOrNull<SocialProfile>()
                    if (me == null) {
                        _state.value = SocialState.NeedsProfile
                    } else {
                        _state.value = SocialState.Ready(me)
                        afterReady()
                    }
                } catch (t: Throwable) {
                    Timber.w(t, "Friends couldn't connect")
                    val msg = t.message.orEmpty()
                    _state.value = SocialState.Failed(
                        when {
                            "anonymous" in msg.lowercase() -> "Anonymous sign-ins are off. In Supabase: Authentication → Sign In / Providers → turn on \"Allow anonymous sign-ins\"."
                            t is java.net.UnknownHostException || "Unable to resolve" in msg -> "No internet connection"
                            "permission denied" in msg -> "The server is missing table access. Run the grant lines at the end of backend/supabase/schema.sql in Supabase's SQL Editor."
                            // the library's errors carry the whole request after the first line; the first line is the useful part
                            else -> msg.lineSequence().firstOrNull { it.isNotBlank() }?.take(200) ?: t.javaClass.simpleName
                        },
                    )
                }
            }
        }
    }

    /** picks your username; returns null when it worked, else what went wrong */
    suspend fun createProfile(username: String, displayName: String): String? {
        val c = client ?: return "Not connected"
        val uid = myId() ?: return "Not signed in"
        val name = username.trim()
        if (!Regex("^[A-Za-z0-9_.]{3,24}$").matches(name)) return "3 to 24 letters, numbers, _ or ."
        repeat(4) {
            val profile = SocialProfile(uid, name, displayName.trim().take(40), newFriendCode())
            val result = runCatching { c.from("profiles").insert(NewProfile(profile.id, profile.username, profile.displayName, profile.friendCode)) }
            if (result.isSuccess) {
                _state.value = SocialState.Ready(profile)
                afterReady()
                return null
            }
            val msg = result.exceptionOrNull()?.message.orEmpty()
            // a taken name won't free itself, a taken code just tries another
            if ("username" in msg) return "That username is taken"
        }
        return "Couldn't save, try again"
    }

    /** keeps the name friends see in step with your re:play profile name */
    suspend fun syncDisplayName(name: String) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val clean = name.trim().take(40)
        if (clean.isEmpty() || clean == me.displayName) return
        runCatching {
            c.from("profiles").update({ set("display_name", clean) }) { filter { eq("id", me.id) } }
            _state.value = SocialState.Ready(me.copy(displayName = clean))
        }.onFailure { Timber.w(it, "Couldn't update your name") }
    }

    private fun newFriendCode(): String = "RP-" + (1..5).map { CodeLetters.random() }.joinToString("")

    // ---- friends --------------------------------------------------------------------------------------------------

    /** sends a request to the person with this friend code, username or invite link; null when it worked */
    suspend fun addFriend(input: String): String? {
        val c = client ?: return "Not connected"
        val me = myId() ?: return "Not signed in"
        val text = input.trim().substringAfterLast('/').removePrefix("@")
        if (text.isEmpty()) return "Type a code or username"
        val target = runCatching {
            val byCode = c.from("profiles").select(ProfileColumns) { filter { eq("friend_code", text.uppercase()) } }.decodeSingleOrNull<SocialProfile>()
            byCode ?: c.from("profiles").select(ProfileColumns) { filter { eq("username", text) } }.decodeSingleOrNull<SocialProfile>()
        }.getOrElse { return "Couldn't reach the server" } ?: return "Nobody with that code or name"
        if (target.id == me) return "That's you 😭"
        // they already asked you: saying hi back accepts it
        val theirs = _requests.value.firstOrNull { it.incoming && it.profile.id == target.id }
        if (theirs != null) return accept(target.id)
        return runCatching {
            c.from("friendships").insert(Friendship(requester = me, addressee = target.id, status = "pending"))
            refreshFriends()
            null
        }.getOrElse { "Already sent or already friends" }
    }

    suspend fun accept(fromId: String): String? {
        val c = client ?: return "Not connected"
        val me = myId() ?: return "Not signed in"
        return runCatching {
            c.from("friendships").update({ set("status", "accepted") }) {
                filter { eq("requester", fromId); eq("addressee", me) }
            }
            refreshFriends()
            null
        }.getOrElse { "Couldn't accept, try again" }
    }

    /** declines a request, cancels one you sent, or removes a friend */
    suspend fun remove(otherId: String) {
        val c = client ?: return
        val me = myId() ?: return
        runCatching {
            c.from("friendships").delete {
                filter {
                    or {
                        and { eq("requester", me); eq("addressee", otherId) }
                        and { eq("requester", otherId); eq("addressee", me) }
                    }
                }
            }
        }
        refreshFriends()
    }

    /** loads your friends, their status and requests; false when it couldn't */
    suspend fun refreshFriends(): Boolean {
        val c = client ?: return false
        val me = myId() ?: return false
        return runCatching {
            val links = c.from("friendships").select().decodeList<Friendship>()
            val otherIds = links.map { if (it.requester == me) it.addressee else it.requester }.distinct()
            val profiles = if (otherIds.isEmpty()) emptyList() else
                c.from("profiles").select(ProfileColumns) { filter { isIn("id", otherIds) } }.decodeList<SocialProfile>()
            val byId = profiles.associateBy { it.id }
            val accepted = links.filter { it.status == "accepted" }.mapNotNull { byId[if (it.requester == me) it.addressee else it.requester] }
            val presences = if (accepted.isEmpty()) emptyList() else
                c.from("presence").select { filter { isIn("user_id", accepted.map { it.id }) } }.decodeList<PresenceRow>()
            val presenceById = presences.associateBy { it.userId }
            val sinceById = links.filter { it.status == "accepted" }
                .associate { (if (it.requester == me) it.addressee else it.requester) to it.createdAt }
            val newRequests = links.filter { it.status == "pending" }.mapNotNull { link ->
                val incoming = link.addressee == me
                byId[if (incoming) link.requester else link.addressee]?.let { FriendRequest(it, incoming) }
            }
            // a little heads up when someone asks or says yes, but not for what was already there on the first load
            if (loadedOnce) {
                val oldIncoming = _requests.value.filter { it.incoming }.map { it.profile.id }.toSet()
                newRequests.filter { it.incoming && it.profile.id !in oldIncoming }.forEach {
                    toast("${it.profile.displayName.ifBlank { it.profile.username }} wants to be friends 👋")
                }
                val oldFriends = _friends.value.map { it.profile.id }.toSet()
                val oldOutgoing = _requests.value.filter { !it.incoming }.map { it.profile.id }.toSet()
                accepted.filter { it.id !in oldFriends && it.id in oldOutgoing }.forEach {
                    toast("${it.displayName.ifBlank { it.username }} accepted your request 🤝")
                }
            }
            loadedOnce = true
            _friends.value = accepted.map { Friend(it, presenceById[it.id], sinceById[it.id]) }.sortedWith(friendOrder)
            fetchAvatars(profiles)
            fetchCards(accepted.map { it.id })
            fetchShowcases(accepted.map { it.id })
            _requests.value = newRequests
        }.onFailure { Timber.w(it, "Couldn't load friends") }.isSuccess
    }

    // listening first, then online, then everyone else, each by name
    private val friendOrder = compareBy<Friend>(
        { if (it.shownStatus != "offline" && it.presence?.songTitle != null) 0 else if (it.shownStatus != "offline") 1 else 2 },
        { it.profile.username.lowercase() },
    )

    private suspend fun afterReady() {
        // remember the badge on the phone, so the owner's seal shows on the card even before friends connects
        val badge = (_state.value as? SocialState.Ready)?.me?.badge.orEmpty()
        appContext?.dataStore?.edit { it[SocialBadgeKey] = badge }
        appContext?.let {
            uploadAvatar(it)
            watchCard(it)
            watchShowcase(it)
            watchBanner(it)
        }
        refreshFriends()
        listenLive()
        startHeartbeat()
        appContext?.let { publish(it) }
    }

    // friend requests and status changes come in as they happen, instead of only when the page is opened
    private suspend fun listenLive() {
        val c = client ?: return
        if (liveChannel != null) return
        val channel = c.channel("social-${myId()}")
        channel.postgresChangeFlow<PostgresAction>(schema = "public") { table = "friendships" }
            .onEach { refreshFriends() }.launchIn(scope)
        channel.postgresChangeFlow<PostgresAction>(schema = "public") { table = "presence" }
            .onEach { action ->
                val row = when (action) {
                    is PostgresAction.Insert -> runCatching { action.decodeRecord<PresenceRow>() }.getOrNull()
                    is PostgresAction.Update -> runCatching { action.decodeRecord<PresenceRow>() }.getOrNull()
                    else -> null
                } ?: return@onEach
                // a friend who just pressed play gets you a heads up (Pings decides if it's worth one)
                val before = _friends.value.firstOrNull { it.profile.id == row.userId }
                if (before != null) appContext?.let { Pings.onPresence(it, before, row) }
                _friends.value = _friends.value.map { if (it.profile.id == row.userId) it.copy(presence = row) else it }.sortedWith(friendOrder)
            }.launchIn(scope)
        // friends' emoji reactions arrive on the same channel
        Reactions.listen(channel, scope)
        // and songs they send you
        appContext?.let { Pings.listen(it, channel, scope) }
        runCatching { channel.subscribe() }.onFailure { Timber.w(it, "Live friends updates are off") }
        liveChannel = channel
    }

    // ---- your own status --------------------------------------------------------------------------------------------

    private data class Playing(val id: String, val title: String, val artist: String, val artwork: String?)

    @Volatile private var playing: Playing? = null
    // when music last played, so an "online" with nothing on for a while shows as idle, like discord does
    @Volatile private var lastPlayingAt = System.currentTimeMillis()
    @Volatile private var lastSent: PresenceRow? = null

    /** the player tells this what's on; nothing is sent when it's the same as last time */
    fun nowPlaying(context: Context, id: String?, title: String?, artist: String?, artwork: String?) {
        playing = if (id != null && title != null) Playing(id, title, artist.orEmpty(), artwork) else null
        if (playing != null) lastPlayingAt = System.currentTimeMillis()
        if (_state.value is SocialState.Ready) scope.launch { publish(context.applicationContext) }
    }

    /**
     * Offline mode was turned on: tells friends you've gone offline one last time, then stops checking in and
     * listening until it's turned off again (which calls [start]).
     */
    fun pauseForOffline() {
        scope.launch {
            lock.withLock {
                heartbeat?.cancel()
                heartbeat = null
                val c = client
                val me = myId()
                if (c != null && me != null && _state.value is SocialState.Ready) {
                    runCatching {
                        kotlinx.coroutines.withTimeoutOrNull(5_000) {
                            c.from("presence").upsert(PresenceRow(userId = me, status = SocialStatus.INVISIBLE.wire, updatedAt = Instant.now().toString()))
                        }
                    }
                }
                liveChannel?.let { ch -> runCatching { c?.realtime?.removeChannel(ch) } }
                liveChannel = null
                lastSent = null
                _state.value = SocialState.Failed(OfflineMessage)
            }
        }
    }

    /** sends your status again now, after a setting changed */
    fun republish(context: Context) {
        if (_state.value is SocialState.Ready) scope.launch { publish(context.applicationContext, force = true) }
    }

    private suspend fun publish(context: Context, force: Boolean = false) = sendLock.withLock { send(context, force) }

    // reads what's playing only once it's this send's turn, so the last send out is always the newest song
    private suspend fun send(context: Context, force: Boolean) {
        val c = client ?: return
        val me = myId() ?: return
        val picked = SocialStatus.of(context.dataStore.get(SocialStatusKey, SocialStatus.ONLINE.name))
        val quiet = playing == null && System.currentTimeMillis() - lastPlayingAt > AutoIdleMs
        val status = if (picked == SocialStatus.ONLINE && quiet) SocialStatus.IDLE else picked
        val share = context.dataStore.get(SocialShareListeningKey, true)
        val song = playing.takeIf { share && status != SocialStatus.INVISIBLE }
        val jam = ListenTogether.hostingCode().takeIf { status != SocialStatus.INVISIBLE }
        val row = PresenceRow(
            userId = me,
            status = status.wire,
            songId = song?.id,
            songTitle = song?.title,
            songArtist = song?.artist,
            songArtwork = song?.artwork,
            jamCode = jam,
            updatedAt = Instant.now().toString(),
        )
        if (!force && lastSent?.copy(updatedAt = null) == row.copy(updatedAt = null)) return
        runCatching { c.from("presence").upsert(row) }
            .onSuccess { lastSent = row }
            .onFailure { Timber.w(it, "Couldn't send your status") }
    }

    private fun startHeartbeat() {
        if (heartbeat?.isActive == true) return
        heartbeat = scope.launch {
            while (isActive) {
                delay(HeartbeatMs)
                appContext?.let { publish(it, force = true) }
            }
        }
    }

    // ---- pictures ---------------------------------------------------------------------------------------------------

    // downloads the pictures of people whose picture changed since last time (or that haven't been seen yet)
    private suspend fun fetchAvatars(people: List<SocialProfile>) {
        val c = client ?: return
        val stale = people.filter { it.avatarAt != null && avatarVersions[it.id] != it.avatarAt }
        if (stale.isEmpty()) return
        runCatching {
            val rows = c.from("profiles").select(io.github.jan.supabase.postgrest.query.Columns.raw("id,avatar")) {
                filter { isIn("id", stale.map { it.id }) }
            }.decodeList<AvatarRow>()
            val next = _avatars.value.toMutableMap()
            rows.forEach { row ->
                val bytes = row.avatar?.let { runCatching { android.util.Base64.decode(it, android.util.Base64.DEFAULT) }.getOrNull() }
                if (bytes != null) next[row.id] = bytes else next.remove(row.id)
            }
            stale.forEach { avatarVersions[it.id] = it.avatarAt }
            _avatars.value = next
        }.onFailure { Timber.w(it, "Couldn't load friends' pictures") }
    }

    // the friends extras below fail quietly when the server hasn't had their part of schema.sql yet,
    // so an older server just means plain cards and no Blend, never a broken friends tab

    private suspend fun fetchCards(ids: List<String>) {
        val c = client ?: return
        if (ids.isEmpty()) return
        runCatching {
            val rows = c.from("profiles").select(io.github.jan.supabase.postgrest.query.Columns.raw("id,card")) {
                filter { isIn("id", ids) }
            }.decodeList<CardRow>()
            _cards.value = rows.mapNotNull { row -> row.card?.takeIf { it.isNotBlank() }?.let { row.id to it } }.toMap()
        }.onFailure { Timber.w(it, "Couldn't load friends' cards") }
    }

    /** sends your card's look whenever you change it in edit profile, a moment after you stop picking */
    private fun watchCard(context: Context) {
        if (cardWatch?.isActive == true) return
        cardWatch = scope.launch {
            context.dataStore.data
                .map { cardWire(it[com.mochyy.mochymusic.constants.IdCardFinishKey], it[com.mochyy.mochymusic.constants.IdCardCustomKey]) }
                .distinctUntilChanged()
                .collectLatest { wire ->
                    delay(1_500)
                    uploadCard(context, wire)
                }
        }
    }

    private fun cardWire(finish: String?, custom: String?): String {
        val name = finish?.takeIf { it.isNotBlank() } ?: "GRAPHITE"
        return if (name == "CUSTOM") "CUSTOM|${custom.orEmpty()}" else name
    }

    private suspend fun uploadCard(context: Context, wire: String) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val prefs = context.dataStore
        if (wire == prefs.get(SocialCardSentKey, "")) return
        runCatching {
            c.from("profiles").update({ set("card", wire.take(40)) }) { filter { eq("id", me.id) } }
            prefs.edit { it[SocialCardSentKey] = wire }
        }.onFailure { Timber.w(it, "Couldn't send your card") }
    }

    private suspend fun fetchShowcases(ids: List<String>) {
        val c = client ?: return
        if (ids.isEmpty()) return
        runCatching {
            val rows = c.from("profiles").select(io.github.jan.supabase.postgrest.query.Columns.raw("id,showcase")) {
                filter { isIn("id", ids) }
            }.decodeList<ShowcaseRow>()
            _showcases.value = rows.mapNotNull { row ->
                val json = row.showcase ?: return@mapNotNull null
                if (json is kotlinx.serialization.json.JsonNull) return@mapNotNull null
                Showcase.decode(json.toString())?.let { row.id to it }
            }.toMap()
            appContext?.let { Banners.keepOnly(it, ids) }
        }.onFailure { Timber.w(it, "Couldn't load friends' showcases") }
    }

    /** sends your showcase a moment after you change it in the profile editor */
    private fun watchShowcase(context: Context) {
        if (showcaseWatch?.isActive == true) return
        showcaseWatch = scope.launch {
            context.dataStore.data
                .map { Showcase.toSend(it[SocialShowcaseKey].orEmpty(), it[SocialBannerSentKey]) }
                .distinctUntilChanged()
                .collectLatest { wire ->
                    // nothing to show and nothing sent before
                    if (wire == "{}" && context.dataStore.get(SocialShowcaseSentKey, "").isBlank()) return@collectLatest
                    delay(1_500)
                    uploadShowcase(context, wire)
                }
        }
    }

    /** friends see your banner too: sends it whenever you pick another one, then tells them through the showcase */
    private fun watchBanner(context: Context) {
        if (bannerWatch?.isActive == true) return
        bannerWatch = scope.launch {
            context.dataStore.data
                .map { it[com.mochyy.mochymusic.constants.ProfileBannerKey].orEmpty() }
                .distinctUntilChanged()
                .collectLatest { path ->
                    // a couple of tries for a shaky connection; after that the next start tries again
                    for (wait in listOf(1_500L, 30_000L, 180_000L)) {
                        delay(wait)
                        if (uploadBanner(context, path)) break
                    }
                }
        }
    }

    private suspend fun uploadBanner(context: Context, path: String): Boolean {
        val wire = Banners.wireFor(path).orEmpty()
        val sent = context.dataStore.get(SocialBannerSentKey, "")
        if (wire == sent) return true
        if (Banners.isOwn(wire)) {
            if (!Banners.send(context, path)) return false
        } else if (Banners.isOwn(sent) && !Banners.remove(context)) return false
        context.dataStore.edit { it[SocialBannerSentKey] = wire }
        return true
    }

    private suspend fun uploadShowcase(context: Context, wire: String) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val prefs = context.dataStore
        if (wire == prefs.get(SocialShowcaseSentKey, "")) return
        if (wire.length > 7_500) return
        runCatching {
            val json = kotlinx.serialization.json.Json.parseToJsonElement(wire)
            c.from("profiles").update({ set("showcase", json) }) { filter { eq("id", me.id) } }
            prefs.edit { it[SocialShowcaseSentKey] = wire }
        }.onFailure { Timber.w(it, "Couldn't send your showcase") }
    }

    /** your 50 most played songs of the last month, or of all time when the month is quiet, most played first */
    suspend fun localTaste(database: com.mochyy.mochymusic.db.MusicDatabase): List<TasteSong> {
        val now = System.currentTimeMillis()
        val month = database.mostPlayedSongs(fromTimeStamp = now - 30L * 24 * 60 * 60_000L, limit = 50).first()
        val picked = if (month.size >= 15) month else database.mostPlayedSongs(fromTimeStamp = 0L, limit = 50).first()
        return picked.map { song ->
            TasteSong(
                id = song.id,
                title = song.title.take(120),
                artist = song.artists.joinToString(", ") { it.name }.take(120),
                art = song.thumbnailUrl?.take(400),
            )
        }
    }

    /** sends your taste for friends' Blends, at most every six hours unless [force]d, and only when it changed */
    suspend fun uploadTaste(context: Context, database: com.mochyy.mochymusic.db.MusicDatabase, force: Boolean = false) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val prefs = context.dataStore
        val now = System.currentTimeMillis()
        val sent = prefs.get(SocialTasteSentKey, "").split('|', limit = 2)
        val sentAt = sent.getOrNull(0)?.toLongOrNull() ?: 0L
        if (!force && now - sentAt < 6 * 60 * 60_000L) return
        runCatching {
            val songs = localTaste(database)
            if (songs.isEmpty()) return
            val ids = songs.joinToString(",") { it.id }.hashCode().toString()
            if (ids != sent.getOrNull(1)) {
                c.from("tastes").upsert(TasteRow(userId = me.id, songs = songs, updatedAt = Instant.now().toString()))
            }
            prefs.edit { it[SocialTasteSentKey] = "$now|$ids" }
        }.onFailure { Timber.w(it, "Couldn't send your taste for Blend") }
    }

    /** several friends' tastes for Blend in one ask, by their id; someone without one yet is just missing */
    suspend fun tastesOf(userIds: List<String>): Result<Map<String, List<TasteSong>>> {
        val c = client ?: return Result.failure(IllegalStateException("Not connected"))
        if (userIds.isEmpty()) return Result.success(emptyMap())
        return runCatching {
            c.from("tastes").select { filter { isIn("user_id", userIds) } }.decodeList<TasteRow>()
                .filter { it.songs.isNotEmpty() }
                .associate { it.userId to it.songs }
        }.onFailure { Timber.w(it, "Couldn't load tastes for Blend") }
    }

    /** someone's taste for Blend: their songs, null when they have none yet, or a failure when it couldn't be read */
    suspend fun tasteOf(userId: String): Result<List<TasteSong>?> {
        val c = client ?: return Result.failure(IllegalStateException("Not connected"))
        return runCatching {
            c.from("tastes").select { filter { eq("user_id", userId) } }.decodeSingleOrNull<TasteRow>()?.songs?.takeIf { it.isNotEmpty() }
        }.onFailure { Timber.w(it, "Couldn't load a taste for Blend") }
    }

    /** sends a small copy of your profile picture when it changed; gifs send their first frame */
    suspend fun uploadAvatar(context: Context) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val prefs = context.dataStore
        val path = prefs.get(com.mochyy.mochymusic.constants.ProfilePicUriKey, "")
        val file = path.takeIf { it.isNotBlank() }?.removePrefix("file://")?.let { java.io.File(it) }
        val version = file?.takeIf { it.exists() }?.let { "${it.absolutePath}:${it.length()}:${it.lastModified()}" } ?: ""
        if (version == prefs.get(SocialAvatarSentKey, "")) return
        runCatching {
            val encoded = file?.takeIf { it.exists() }?.let { smallJpeg(it) }
            c.from("profiles").update({
                set("avatar", encoded)
                set("avatar_at", java.time.Instant.now().toString())
            }) { filter { eq("id", me.id) } }
            prefs.edit { it[SocialAvatarSentKey] = version }
        }.onFailure { Timber.w(it, "Couldn't send your picture") }
    }

    // a 192px square crop as a jpeg, around 15kb, written as base64 text for the database
    private fun smallJpeg(file: java.io.File): String? {
        val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeFile(file.absolutePath, bounds)
        val shortest = minOf(bounds.outWidth, bounds.outHeight).takeIf { it > 0 } ?: return null
        var sample = 1
        while (shortest / (sample * 2) >= 192) sample *= 2
        val full = android.graphics.BitmapFactory.decodeFile(file.absolutePath, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        val side = minOf(full.width, full.height)
        val square = android.graphics.Bitmap.createBitmap(full, (full.width - side) / 2, (full.height - side) / 2, side, side)
        val small = android.graphics.Bitmap.createScaledBitmap(square, 192, 192, true)
        val out = java.io.ByteArrayOutputStream()
        small.compress(android.graphics.Bitmap.CompressFormat.JPEG, 82, out)
        return android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
    }

    // ---- the weekly leaderboard ---------------------------------------------------------------------------------

    private fun weekStart(weeksAgo: Long = 0): java.time.LocalDate =
        java.time.LocalDate.now().with(java.time.temporal.TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY)).minusWeeks(weeksAgo)

    // the library stores play times as local clock time written down as utc, so a local day boundary is read the same way
    private fun java.time.LocalDate.stored(): Long = atStartOfDay().toInstant(java.time.ZoneOffset.UTC).toEpochMilli()

    /** sends this week's and last week's listening minutes, worked out from the library; nothing goes out while you hide your music */
    suspend fun uploadWeeks(context: Context, database: com.mochyy.mochymusic.db.MusicDatabase) {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        val status = SocialStatus.of(context.dataStore.get(SocialStatusKey, SocialStatus.ONLINE.name))
        if (!context.dataStore.get(SocialShareListeningKey, true) || status == SocialStatus.INVISIBLE) return
        runCatching {
            val rows = (0L..1L).map { ago ->
                val start = weekStart(ago)
                val ms = database.listeningTotal(start.stored(), start.plusWeeks(1).stored())
                WeekRow(me.id, start.toString(), (ms / 60_000L).toInt().coerceIn(0, 10_080))
            }
            c.from("listening_weeks").upsert(rows)
        }.onFailure { Timber.w(it, "Couldn't send your week") }
    }

    /** loads you and your friends' minutes for this week and last, ranked */
    suspend fun refreshBoard() {
        val c = client ?: return
        val me = (_state.value as? SocialState.Ready)?.me ?: return
        runCatching {
            val people = listOf(me) + _friends.value.map { it.profile }
            val thisWeek = weekStart().toString()
            val lastWeek = weekStart(1).toString()
            val rows = c.from("listening_weeks").select {
                filter {
                    isIn("user_id", people.map { it.id })
                    isIn("week_start", listOf(thisWeek, lastWeek))
                }
            }.decodeList<WeekRow>()
            fun ranks(week: String) = rows.filter { it.weekStart == week && it.minutes > 0 }
                .sortedByDescending { it.minutes }.mapIndexed { i, r -> r.userId to i + 1 }.toMap()
            val before = ranks(lastWeek)
            val now = rows.filter { it.weekStart == thisWeek && it.minutes > 0 }.sortedByDescending { it.minutes }
            val byId = people.associateBy { it.id }
            _board.value = now.mapIndexedNotNull { i, r ->
                val p = byId[r.userId] ?: return@mapIndexedNotNull null
                BoardEntry(r.userId, p.displayName.ifBlank { p.username }, r.userId == me.id, r.minutes, i + 1, before[r.userId], p.badge == "owner")
            }
        }.onFailure { Timber.w(it, "Couldn't load the leaderboard") }
    }

    /** shares the code as text and a tap-to-open link */
    fun inviteText(me: SocialProfile): String =
        "Add me on Re:Play 🎧 my code is ${me.friendCode}\nreplay://add/${me.friendCode}"
}
