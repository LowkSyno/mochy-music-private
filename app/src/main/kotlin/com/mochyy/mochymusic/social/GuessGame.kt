// guess the song: one phone hosts a game, picks a category, and everyone who joins with the code hears the same clip.
// the first person to pick (or type) the right song gets the point. the host runs the game and sends its whole state
// over a supabase broadcast channel; the others only show it and send their answers back. no tables, nothing saved

package com.mochyy.mochymusic.social

import android.os.SystemClock
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.module.catalog.PlaylistItem
import com.mochyy.mochymusic.module.catalog.SearchFilter
import com.mochyy.mochymusic.module.catalog.SongItem
import io.github.jan.supabase.realtime.RealtimeChannel
import io.github.jan.supabase.realtime.broadcast
import io.github.jan.supabase.realtime.broadcastFlow
import io.github.jan.supabase.realtime.channel
import io.github.jan.supabase.realtime.realtime
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import com.mochyy.mochymusic.ui.player.findOfficialMusicVideoId
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.Serializable
import timber.log.Timber
import java.text.Normalizer

/** a song the game can play: only what's needed to play it and to show it at the end of a round */
@Serializable
data class GuessSong(
    val id: String,
    val title: String,
    val artist: String,
    val artwork: String? = null,
    val durationSec: Int = -1,
)

@Serializable
data class GuessOption(val id: String, val title: String, val artist: String)

/** [score] is points: faster right answers are worth more, and a run of wins adds a streak bonus */
@Serializable
data class GuessPlayer(
    val id: String,
    val name: String,
    val score: Int = 0,
    /** rounds won in a row right now */
    val streak: Int = 0,
    val bestStreak: Int = 0,
    val wins: Int = 0,
    /** their quickest right answer this game */
    val fastestMs: Long? = null,
    /** the one 50/50 each player gets per game is spent */
    val fiftyUsed: Boolean = false,
)

/** the answer, shown to everyone once a round is over */
@Serializable
data class GuessReveal(
    val song: GuessSong,
    val winnerId: String? = null,
    val winnerName: String? = null,
    /** how long the winner took, from the moment the clip started */
    val winnerMs: Long? = null,
    /** what the round was worth to the winner, streak bonus included */
    val points: Int = 0,
    /** the winner's run of wins, counting this one */
    val streak: Int = 0,
    /** the song's official music video, found by the host while the clip played; each phone loads its own picture of it */
    val videoId: String? = null,
    /** in picking mode, who picked what (player id to option id), only sent once the round is over */
    val picks: Map<String, String> = emptyMap(),
    /** this round counted twice */
    val double: Boolean = false,
    /** the winner used their 50/50 to get it */
    val fifty: Boolean = false,
)

/** a quick emoji anyone can throw at the screen; it goes straight to every phone, the host doesn't keep it */
@Serializable
data class GuessReaction(val userId: String, val name: String = "", val emoji: String)

/** the emojis on the reaction bar */
val GuessReactions = listOf("🔥", "😭", "💀", "🤯", "👏", "🫡")

object GuessPhase {
    const val Lobby = "lobby"
    const val Countdown = "countdown"
    const val Playing = "playing"
    const val Reveal = "reveal"
    const val Done = "done"
}

/** everything a player needs to draw the game; the host sends a fresh one on every change and every few seconds */
@Serializable
data class GuessSnapshot(
    val seq: Long = 0,
    val phase: String = GuessPhase.Lobby,
    val category: String = "",
    /** true: everyone types the name; false: everyone picks one of four */
    val typed: Boolean = false,
    val round: Int = 0,
    val rounds: Int = 0,
    val songId: String? = null,
    val clipStartMs: Long = 0,
    val options: List<GuessOption> = emptyList(),
    /** how long this phase still has, counted from when the snapshot was sent */
    val leftMs: Long = 0,
    val reveal: GuessReveal? = null,
    val players: List<GuessPlayer> = emptyList(),
    /** who already used their one pick this round */
    val answered: List<String> = emptyList(),
    /** how many wrong names each player typed this round, so their phone can shake */
    val misses: Map<String, Int> = emptyMap(),
    val hostId: String = "",
    val hostName: String = "",
    /** how long each clip plays */
    val clipMs: Long = ClipMs,
    /** in typing mode, clues that turn up as the clip runs: the artist, then the title's first letters */
    val hints: List<String> = emptyList(),
    /** changes with every new game, so each phone counts a finished game once in its own stats */
    val gameId: Long = 0,
    /** this round's points count twice: the last round of a longer game */
    val double: Boolean = false,
    /** the two wrong options each player's 50/50 took away this round */
    val cuts: Map<String, List<String>> = emptyMap(),
    /** every round played so far, for the setlist at the end */
    val history: List<GuessRound> = emptyList(),
    /**
     * the round's music video, sent as soon as the host finds it so every phone can load it while people still guess;
     * it gives nothing away that [songId] doesn't already, and nothing on screen shows it before the answer
     */
    val videoId: String? = null,
)

/** one finished round, kept small for the setlist on the final page */
@Serializable
data class GuessRound(
    val song: GuessSong,
    val winnerId: String? = null,
    val winnerName: String? = null,
    val winnerMs: Long? = null,
    val points: Int = 0,
)

@Serializable
data class GuessHello(val userId: String, val name: String = "")

@Serializable
data class GuessAnswer(
    val userId: String,
    val name: String = "",
    val round: Int,
    val optionId: String? = null,
    val text: String? = null,
    /** asks the host for a 50/50 instead of answering */
    val fifty: Boolean = false,
)

/** the game you're in, for the screen */
data class GuessSession(
    /** the code friends join with; null in a solo game */
    val code: String?,
    val hosting: Boolean,
    val myId: String,
    val snapshot: GuessSnapshot,
    /** when the current phase ends, on this phone's clock (SystemClock.elapsedRealtime) */
    val phaseEndsAt: Long,
    /** set once the host left, so the screen can say so */
    val ended: Boolean = false,
)

/** the categories on the setup page; [query] is what's searched on youtube music for the online ones */
enum class GuessCategory(val label: String, val query: String?) {
    Likes("Your likes", null),
    MostPlayed("Your most played", null),
    Hits("Today's hits", "today's top hits"),
    Pop("Pop", "pop hits"),
    HipHop("Hip-hop", "hip hop hits"),
    RnB("R&B", "r&b hits"),
    Throwbacks("Throwbacks", "throwback hits"),
    TwoThousands("2000s", "2000s hits"),
    TwentyTens("2010s", "2010s hits"),
    Nineties("90s", "90s hits"),
    Rock("Rock", "rock classics"),
    Latin("Latin", "latin hits"),
    KPop("K-pop", "k-pop hits"),
    Viral("Viral", "viral hits"),
    Anime("Anime", "anime openings"),
}

// the clip plays this long before the round is over without a winner, unless the host picks another length
internal const val ClipMs = 20_000L
/** the clip lengths the host can pick from */
val GuessClipLengths = listOf(10_000L, 20_000L, 30_000L)
private const val CountdownMs = 3_000L
private const val RevealMs = 5_500L
// a reveal with the music video stays up a bit longer so there's time to actually watch it
private const val VideoRevealMs = 9_000L
// games this long end on a double points round
private const val DoubleFromRounds = 5
private const val RepeatMs = 2_500L
private const val HelloEveryMs = 8_000L
// a player quiet for longer than this has left, so the round doesn't wait on their pick
private const val GoneMs = 25_000L
private const val GameLetters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
private const val SoloId = "me"

object GuessGame {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var channel: RealtimeChannel? = null
    private var loops = mutableListOf<Job>()
    private var game: Job? = null

    private val _session = MutableStateFlow<GuessSession?>(null)
    val session: StateFlow<GuessSession?> = _session

    private val _reactions = MutableSharedFlow<GuessReaction>(extraBufferCapacity = 16)
    /** emojis thrown by anyone in the game, yours included */
    val reactions: SharedFlow<GuessReaction> = _reactions
    private var lastReactAt = 0L

    // ---- host-only state ----
    private var snap = GuessSnapshot()
    private var pool: List<GuessSong> = emptyList()
    private var current: GuessSong? = null
    private var clipStartedAt = 0L
    private var phaseEndsAt = 0L
    private var roundOver: CompletableDeferred<Unit>? = null
    private var revealSkip: CompletableDeferred<Unit>? = null
    private val lastSeen = HashMap<String, Long>()
    // who picked what this round; only goes out with the reveal so nobody can copy
    private val picks = HashMap<String, String>()
    private val fiftyThisRound = HashSet<String>()

    private fun myName(): String =
        (Social.state.value as? SocialState.Ready)?.me?.let { it.displayName.ifBlank { it.username } }?.ifBlank { null } ?: "You"

    private fun myId(): String = Social.myId() ?: SoloId

    /** true when friends can join; a solo game works without it */
    fun canPlayWithFriends(): Boolean = Social.client() != null && Social.myId() != null

    /** starts a game with you as the host and an empty lobby; with [withFriends] false nobody else can join */
    suspend fun host(withFriends: Boolean): Boolean {
        leave()
        val me = myId()
        snap = GuessSnapshot(hostId = me, hostName = myName(), players = listOf(GuessPlayer(me, myName())))
        if (!withFriends) {
            publish(code = null)
            return true
        }
        val client = Social.client() ?: return false
        val code = (1..5).map { GameLetters.random() }.joinToString("")
        return runCatching {
            val ch = client.channel("guess-$code") { broadcast { receiveOwnBroadcasts = false } }
            ch.broadcastFlow<GuessHello>(event = "hello").onEach { hello ->
                lastSeen[hello.userId] = SystemClock.elapsedRealtime()
                if (snap.players.none { it.id == hello.userId }) {
                    snap = snap.copy(players = snap.players + GuessPlayer(hello.userId, hello.name.ifBlank { "Friend" }))
                }
                send()
            }.launchIn(scope)
            ch.broadcastFlow<GuessHello>(event = "bye").onEach { bye ->
                lastSeen.remove(bye.userId)
                // someone who leaves the lobby before it starts leaves the list too; once scored they stay on the board
                if (snap.phase == GuessPhase.Lobby) snap = snap.copy(players = snap.players.filter { it.id != bye.userId })
                send()
                checkAllAnswered()
            }.launchIn(scope)
            ch.broadcastFlow<GuessAnswer>(event = "answer").onEach { handleAnswer(it) }.launchIn(scope)
            ch.broadcastFlow<GuessReaction>(event = "react").onEach { _reactions.tryEmit(it) }.launchIn(scope)
            ch.subscribe(blockUntilSubscribed = true)
            channel = ch
            publish(code)
            loops += scope.launch {
                while (isActive) {
                    delay(RepeatMs)
                    send()
                }
            }
            true
        }.onFailure { Timber.w(it, "Couldn't start a guess the song game") }.getOrDefault(false)
    }

    /** joins a friend's game by its code; null when it worked, else what went wrong */
    suspend fun join(input: String): String? {
        val client = Social.client() ?: return "Friends isn't connected yet"
        val me = Social.myId() ?: return "Sign in on the Friends tab first"
        val code = input.trim().substringAfterLast('/').uppercase()
        if (code.length < 4) return "That code looks off"
        leave()
        return runCatching {
            val ch = client.channel("guess-$code") { broadcast { receiveOwnBroadcasts = false } }
            ch.broadcastFlow<GuessSnapshot>(event = "state").onEach { s -> follow(code, s) }.launchIn(scope)
            ch.broadcastFlow<GuessReaction>(event = "react").onEach { _reactions.tryEmit(it) }.launchIn(scope)
            ch.broadcastFlow<GuessHello>(event = "end").onEach {
                _session.value = _session.value?.copy(ended = true)
            }.launchIn(scope)
            ch.subscribe(blockUntilSubscribed = true)
            channel = ch
            _session.value = GuessSession(
                code = code, hosting = false, myId = me,
                snapshot = GuessSnapshot(phase = GuessPhase.Lobby), phaseEndsAt = 0L,
            )
            loops += scope.launch {
                while (isActive) {
                    runCatching { ch.broadcast(event = "hello", message = GuessHello(me, myName())) }
                    delay(HelloEveryMs)
                }
            }
            // nothing heard back in a while: the code is wrong or the host is gone
            loops += scope.launch {
                delay(12_000)
                if (_session.value?.snapshot?.hostId.isNullOrEmpty()) _session.value = _session.value?.copy(ended = true)
            }
            null
        }.getOrElse {
            Timber.w(it, "Couldn't join a guess the song game")
            "Couldn't join, try again"
        }
    }

    /** the host's start button: loads the category, then plays [rounds] rounds */
    fun start(database: MusicDatabase, category: GuessCategory, artist: String?, rounds: Int, typed: Boolean, clipMs: Long = ClipMs, onFail: (String) -> Unit) {
        if (_session.value?.hosting != true || game?.isActive == true) return
        val label = artist?.takeIf { it.isNotBlank() }?.trim() ?: category.label
        game = scope.launch {
            snap = snap.copy(
                phase = GuessPhase.Countdown, category = label, typed = typed, round = 0, rounds = rounds,
                players = snap.players.map { it.copy(score = 0, streak = 0, bestStreak = 0, wins = 0, fastestMs = null, fiftyUsed = false) },
                reveal = null, songId = null, options = emptyList(), hints = emptyList(), history = emptyList(), cuts = emptyMap(), double = false,
                clipMs = clipMs.coerceIn(5_000L, 30_000L), gameId = System.currentTimeMillis(),
            )
            setPhaseLeft(CountdownMs)
            send()
            val songs = withContext(Dispatchers.IO) { loadSongs(database, category, artist) }
            if (songs.size < 4) {
                snap = snap.copy(phase = GuessPhase.Lobby)
                send()
                onFail(if (artist != null) "Couldn't find enough songs by $label" else "Not enough songs in $label yet")
                return@launch
            }
            pool = songs
            val total = rounds.coerceAtMost(songs.size)
            snap = snap.copy(rounds = total)
            for (r in 0 until total) {
                if (!isActive) return@launch
                playRound(r, total)
            }
            current = null
            snap = snap.copy(phase = GuessPhase.Done, songId = null, options = emptyList(), answered = emptyList(), misses = emptyMap(), cuts = emptyMap(), double = false)
            setPhaseLeft(0)
            send()
        }
    }

    /** back to the lobby after a game, keeping everyone who's still here */
    fun again() {
        if (_session.value?.hosting != true) return
        game?.cancel()
        snap = snap.copy(phase = GuessPhase.Lobby, round = 0, songId = null, options = emptyList(), reveal = null, answered = emptyList(), misses = emptyMap(), hints = emptyList(), cuts = emptyMap(), double = false)
        setPhaseLeft(0)
        send()
    }

    /** you pick one of the four (picking mode) */
    fun pick(optionId: String) {
        val s = _session.value ?: return
        if (s.snapshot.phase != GuessPhase.Playing || s.snapshot.typed || s.myId in s.snapshot.answered) return
        answer(GuessAnswer(s.myId, myName(), s.snapshot.round, optionId = optionId))
    }

    /** spends your one 50/50 of the game: two wrong picks go away, and a right answer is worth a bit less */
    fun fifty() {
        val s = _session.value ?: return
        val snap = s.snapshot
        if (snap.phase != GuessPhase.Playing || snap.typed || s.myId in snap.answered || s.myId in snap.cuts) return
        if (snap.players.firstOrNull { it.id == s.myId }?.fiftyUsed == true) return
        answer(GuessAnswer(s.myId, myName(), snap.round, fifty = true))
    }

    /** the host moves on from the answer early */
    fun skipReveal() {
        if (_session.value?.hosting == true && snap.phase == GuessPhase.Reveal) revealSkip?.complete(Unit)
    }

    /** throws an emoji on everyone's screen; a quick tapper can't flood the game */
    fun react(emoji: String) {
        val s = _session.value ?: return
        val now = SystemClock.elapsedRealtime()
        if (now - lastReactAt < 350L) return
        lastReactAt = now
        val r = GuessReaction(s.myId, myName(), emoji)
        _reactions.tryEmit(r)
        val ch = channel ?: return
        scope.launch { runCatching { ch.broadcast(event = "react", message = r) } }
    }

    /** you type a name (typing mode); wrong names cost nothing but time */
    fun type(text: String) {
        val s = _session.value ?: return
        if (s.snapshot.phase != GuessPhase.Playing || !s.snapshot.typed || text.isBlank()) return
        answer(GuessAnswer(s.myId, myName(), s.snapshot.round, text = text.trim().take(120)))
    }

    private fun answer(a: GuessAnswer) {
        val s = _session.value ?: return
        if (s.hosting) {
            handleAnswer(a)
            return
        }
        // a guest's pick shows straight away, before the host's answer comes back
        if (!a.optionId.isNullOrEmpty() && !a.fifty) {
            _session.value = s.copy(snapshot = s.snapshot.copy(answered = s.snapshot.answered + a.userId))
        }
        val ch = channel ?: return
        scope.launch { runCatching { ch.broadcast(event = "answer", message = a) } }
    }

    /** leaves the game; a host leaving ends it for everyone */
    fun leave() {
        val wasHosting = _session.value?.hosting == true
        val ch = channel
        channel = null
        game?.cancel()
        game = null
        loops.forEach { it.cancel() }
        loops.clear()
        lastSeen.clear()
        roundOver = null
        revealSkip = null
        current = null
        _session.value = null
        if (ch != null) scope.launch {
            val me = myId()
            runCatching { ch.broadcast(event = if (wasHosting) "end" else "bye", message = GuessHello(me)) }
            runCatching { Social.client()?.realtime?.removeChannel(ch) }
        }
    }

    // ---- the host's game ----

    private suspend fun playRound(r: Int, total: Int) {
        val song = pool[r]
        current = song
        val others = pool.filter { it.id != song.id && !sameTitle(it.title, song.title) }.shuffled().take(3)
        val options = (others + song).shuffled().map { GuessOption(it.id, it.title, it.artist) }
        picks.clear()
        fiftyThisRound.clear()
        snap = snap.copy(
            phase = GuessPhase.Countdown, round = r + 1, rounds = total, songId = song.id,
            clipStartMs = clipStart(song.durationSec), options = if (snap.typed) emptyList() else options,
            reveal = null, answered = emptyList(), misses = emptyMap(), hints = emptyList(), cuts = emptyMap(),
            double = total >= DoubleFromRounds && r == total - 1, videoId = null,
        )
        // the music video for the reveal is looked up while the round runs, so it's ready the moment the answer shows
        val video = scope.async(Dispatchers.IO) {
            runCatching { withTimeoutOrNull(12_000L) { findOfficialMusicVideoId(song.title, song.artist.substringBefore(',').trim()) } }.getOrNull()
        }
        scope.launch {
            val id = video.await() ?: return@launch
            if (current?.id == song.id && snap.songId == song.id && snap.videoId == null) {
                snap = snap.copy(videoId = id)
                send()
            }
        }
        setPhaseLeft(CountdownMs)
        send()
        delay(CountdownMs)

        val over = CompletableDeferred<Unit>()
        roundOver = over
        clipStartedAt = SystemClock.elapsedRealtime()
        val clip = snap.clipMs
        snap = snap.copy(phase = GuessPhase.Playing)
        setPhaseLeft(clip)
        send()
        // typing is harder than picking, so clues drop in while the clip plays: who sings it, then the title's first letters
        val clues = if (snap.typed) scope.launch {
            delay((clip * 0.4).toLong())
            if (snap.phase != GuessPhase.Playing || snap.reveal != null) return@launch
            snap = snap.copy(hints = listOf("By ${song.artist.substringBefore(',').trim()}"))
            send()
            delay((clip * 0.3).toLong())
            if (snap.phase != GuessPhase.Playing || snap.reveal != null) return@launch
            snap = snap.copy(hints = snap.hints + maskTitle(song.title))
            send()
        } else null
        withTimeoutOrNull(clip) { over.await() }
        clues?.cancel()
        roundOver = null

        if (snap.reveal == null) snap = snap.copy(reveal = GuessReveal(song))
        // a second more for the video lookup if it's nearly there; a reveal never waits long on it
        val videoId = snap.videoId ?: withTimeoutOrNull(1_200L) { video.await() }.also { if (it == null) video.cancel() }
        // whoever didn't take this round loses their run
        val winner = snap.reveal?.winnerId
        val reveal = snap.reveal!!.copy(videoId = videoId, picks = HashMap(picks), double = snap.double)
        snap = snap.copy(
            players = snap.players.map { if (it.id != winner) it.copy(streak = 0) else it },
            reveal = reveal,
            history = snap.history + GuessRound(song, reveal.winnerId, reveal.winnerName, reveal.winnerMs, reveal.points),
            cuts = emptyMap(),
        )
        snap = snap.copy(phase = GuessPhase.Reveal)
        val stay = if (videoId != null) VideoRevealMs else RevealMs
        setPhaseLeft(stay)
        send()
        val skip = CompletableDeferred<Unit>()
        revealSkip = skip
        withTimeoutOrNull(stay) { skip.await() }
        revealSkip = null
    }

    private fun handleAnswer(a: GuessAnswer) {
        val song = current ?: return
        if (_session.value?.hosting != true || snap.phase != GuessPhase.Playing || a.round != snap.round || snap.reveal != null) return
        lastSeen[a.userId] = SystemClock.elapsedRealtime()
        if (snap.players.none { it.id == a.userId }) {
            snap = snap.copy(players = snap.players + GuessPlayer(a.userId, a.name.ifBlank { "Friend" }))
        }
        if (a.fifty) {
            val p = snap.players.firstOrNull { it.id == a.userId } ?: return
            if (snap.typed || p.fiftyUsed || a.userId in snap.answered || a.userId in snap.cuts) return
            val gone = snap.options.filter { it.id != song.id }.shuffled().take(2).map { it.id }
            fiftyThisRound += a.userId
            snap = snap.copy(
                players = snap.players.map { if (it.id == a.userId) it.copy(fiftyUsed = true) else it },
                cuts = snap.cuts + (a.userId to gone),
            )
            send()
            return
        }
        val right = if (snap.typed) {
            isRightGuess(a.text.orEmpty(), song.title)
        } else {
            if (a.userId in snap.answered) return
            snap = snap.copy(answered = snap.answered + a.userId)
            a.optionId?.let { picks[a.userId] = it }
            a.optionId == song.id
        }
        if (right) {
            val name = snap.players.firstOrNull { it.id == a.userId }?.name ?: a.name
            val took = SystemClock.elapsedRealtime() - clipStartedAt
            val streak = (snap.players.firstOrNull { it.id == a.userId }?.streak ?: 0) + 1
            val usedFifty = a.userId in fiftyThisRound
            val base = roundPoints(took, snap.clipMs, streak)
            // a 50/50 answer is worth 60%, the double round twice
            val points = ((if (usedFifty) base * 6 / 10 else base) * (if (snap.double) 2 else 1) / 10) * 10
            snap = snap.copy(
                players = snap.players.map {
                    if (it.id != a.userId) it else it.copy(
                        score = it.score + points,
                        streak = streak,
                        bestStreak = maxOf(it.bestStreak, streak),
                        wins = it.wins + 1,
                        fastestMs = minOf(it.fastestMs ?: Long.MAX_VALUE, took),
                    )
                },
                reveal = GuessReveal(song, a.userId, name, took, points, streak, fifty = usedFifty),
            )
            send()
            roundOver?.complete(Unit)
            return
        }
        if (snap.typed) snap = snap.copy(misses = snap.misses + (a.userId to (snap.misses[a.userId] ?: 0) + 1))
        send()
        checkAllAnswered()
    }

    // in picking mode a round ends early once everyone still here has used their pick
    private fun checkAllAnswered() {
        if (snap.typed || snap.phase != GuessPhase.Playing) return
        val now = SystemClock.elapsedRealtime()
        val here = snap.players.map { it.id }.filter { it == snap.hostId || now - (lastSeen[it] ?: 0L) < GoneMs }
        if (here.all { it in snap.answered }) roundOver?.complete(Unit)
    }

    private fun setPhaseLeft(ms: Long) {
        phaseEndsAt = SystemClock.elapsedRealtime() + ms
    }

    private fun publish(code: String?) {
        _session.value = GuessSession(code, hosting = true, myId = myId(), snapshot = snap, phaseEndsAt = phaseEndsAt)
    }

    private fun send() {
        val left = (phaseEndsAt - SystemClock.elapsedRealtime()).coerceAtLeast(0)
        snap = snap.copy(seq = snap.seq + 1, leftMs = left)
        _session.value = _session.value?.copy(snapshot = snap, phaseEndsAt = phaseEndsAt) ?: return
        val ch = channel ?: return
        val out = snap
        scope.launch {
            runCatching { ch.broadcast(event = "state", message = out) }
                .onFailure { Timber.w(it, "Guess the song message didn't go out") }
        }
    }

    // ---- a guest following along ----

    private fun follow(code: String, s: GuessSnapshot) {
        val now = _session.value ?: return
        // messages can arrive out of order; an older one never rolls the screen back
        if (s.seq <= now.snapshot.seq && now.snapshot.hostId.isNotEmpty()) return
        // keep my own pick lit while the host's answer to it is still on its way
        val mine = now.myId.takeIf { it in now.snapshot.answered && s.round == now.snapshot.round && s.phase == GuessPhase.Playing }
        val merged = if (mine != null && mine !in s.answered) s.copy(answered = s.answered + mine) else s
        _session.value = now.copy(code = code, snapshot = merged, phaseEndsAt = SystemClock.elapsedRealtime() + s.leftMs)
    }

    // ---- songs ----

    private suspend fun loadSongs(database: MusicDatabase, category: GuessCategory, artist: String?): List<GuessSong> {
        val list = runCatching {
            when {
                !artist.isNullOrBlank() -> onlineSongs(artist.trim(), byArtist = true)
                category == GuessCategory.Likes -> database.randomLikedSongs(80).filter { !it.song.isLocal }.map {
                    GuessSong(it.song.id, it.song.title, it.artists.joinToString { a -> a.name }, it.song.thumbnailUrl, it.song.duration)
                }
                category == GuessCategory.MostPlayed -> database.mostPlayedSongs(0L, limit = 80).first().filter { !it.song.isLocal }.map {
                    GuessSong(it.song.id, it.song.title, it.artists.joinToString { a -> a.name }, it.song.thumbnailUrl, it.song.duration)
                }
                else -> onlineSongs(category.query ?: category.label, byArtist = false)
            }
        }.onFailure { Timber.w(it, "Couldn't load songs for guess the song") }.getOrDefault(emptyList())
        // one of each title, so two versions of the same song never sit side by side as "different" answers
        return list.filter { it.title.isNotBlank() }.distinctBy { normalizeTitle(it.title).ifEmpty { it.id } }.shuffled()
    }

    private suspend fun onlineSongs(query: String, byArtist: Boolean): List<GuessSong> {
        fun SongItem.toGuess() = GuessSong(id, title, artists.joinToString { it.name }, thumbnail, duration ?: -1)
        if (!byArtist) {
            // a ready-made playlist for the category gives a far better mix than a plain song search
            val playlist = CatalogBackend.search(query, SearchFilter.FILTER_FEATURED_PLAYLIST).getOrNull()
                ?.items?.filterIsInstance<PlaylistItem>()?.firstOrNull()
            val songs = playlist?.let { CatalogBackend.playlist(it.id).getOrNull()?.songs }.orEmpty()
                .filter { !it.isVideoSong }.map { it.toGuess() }
            if (songs.size >= 8) return songs
        }
        val found = CatalogBackend.search(if (byArtist) "$query songs" else query, SearchFilter.FILTER_SONG).getOrNull()
            ?.items?.filterIsInstance<SongItem>().orEmpty()
        val byThem = if (byArtist) found.filter { s -> s.artists.any { it.name.contains(query, ignoreCase = true) } } else found
        return (byThem.ifEmpty { found }).map { it.toGuess() }
    }

    // somewhere in the first half where the song has got going, never the quiet intro
    private fun clipStart(durationSec: Int): Long {
        if (durationSec <= 45) return 0L
        val from = (durationSec * 0.22).toLong()
        val to = (durationSec * 0.45).toLong().coerceAtLeast(from + 1)
        return (from until to).random() * 1000L
    }
}

// ---- points and clues ----

/** 1000 for an instant answer down to 500 at the buzzer, in tens, plus 100 for every win in a row after the first (up to 500) */
internal fun roundPoints(tookMs: Long, clipMs: Long, streak: Int): Int {
    val speed = 1f - 0.5f * (tookMs.toFloat() / clipMs.coerceAtLeast(1L)).coerceIn(0f, 1f)
    val base = (1000f * speed / 10f).toInt() * 10
    val bonus = (100 * (streak - 1)).coerceIn(0, 500)
    return base + bonus
}

/** the title with only each word's first letter showing: "Blinding Lights" turns into "B_______ L_____" */
internal fun maskTitle(title: String): String {
    val clean = title.replace(Regex("\\(.*?\\)|\\[.*?]"), "").substringBefore(" - ").trim().ifEmpty { title }
    return clean.split(' ').filter { it.isNotBlank() }.joinToString("  ") { word ->
        word.mapIndexed { i, ch -> if (i == 0 || !ch.isLetterOrDigit()) ch else '_' }.joinToString(" ")
    }
}

// ---- checking a typed name ----

/** a title boiled down for comparing: no (feat. …), no [Official Video], no accents or punctuation */
internal fun normalizeTitle(title: String): String {
    var t = title.lowercase()
    t = t.replace(Regex("\\(.*?\\)|\\[.*?]"), " ")
    t = t.substringBefore(" - ")
    t = t.replace(Regex("\\b(feat|ft|featuring|prod)\\b.*"), " ")
    t = Normalizer.normalize(t, Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "")
    t = t.replace("&", " and ").replace(Regex("[^\\p{L}\\p{N} ]"), " ").replace(Regex("\\s+"), " ").trim()
    return t
}

private fun sameTitle(a: String, b: String): Boolean = normalizeTitle(a).let { it.isNotEmpty() && it == normalizeTitle(b) }

/** a typed name counts when it's the title give or take a typo or two, with or without "the" and spaces */
internal fun isRightGuess(guess: String, title: String): Boolean {
    val g = normalizeTitle(guess).removePrefix("the ")
    val t = normalizeTitle(title).ifEmpty { title.lowercase().trim() }.removePrefix("the ")
    if (g.isEmpty() || t.isEmpty()) return false
    if (g == t || g.replace(" ", "") == t.replace(" ", "")) return true
    val allowed = when {
        t.length <= 4 -> 0
        t.length <= 8 -> 1
        t.length <= 14 -> 2
        else -> 3
    }
    return allowed > 0 && editDistance(g, t) <= allowed
}

private fun editDistance(a: String, b: String): Int {
    if (kotlin.math.abs(a.length - b.length) > 3) return 99
    var prev = IntArray(b.length + 1) { it }
    for (i in 1..a.length) {
        val row = IntArray(b.length + 1)
        row[0] = i
        for (j in 1..b.length) {
            val cost = if (a[i - 1] == b[j - 1]) 0 else 1
            row[j] = minOf(row[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost)
        }
        prev = row
    }
    return prev[b.length]
}
