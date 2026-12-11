// MochyDj.kt

package com.mochyy.mochymusic.dj

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.compose.runtime.Immutable
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.db.MusicDatabase
import com.mochyy.mochymusic.db.entities.Song
import com.mochyy.mochymusic.extensions.toMediaItem
import com.mochyy.mochymusic.playback.PlayerConnection
import com.mochyy.mochymusic.playback.queues.ListQueue
import com.mochyy.mochymusic.utils.dataStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset
import java.util.Locale

/**
 * Mochy DJ: a set built from your own listening, cut into short runs (what you have on repeat, throwbacks,
 * fresh finds, deep likes, all-timers) with a voice between them saying what's coming, like a radio host.
 * The voice is the phone's own text to speech, so nothing leaves the phone, and the music ducks under it.
 */
object MochyDj {
    enum class Run(val title: String) {
        Rotation("On repeat"),
        Throwbacks("Throwbacks"),
        Fresh("Fresh finds"),
        Likes("Deep in your likes"),
        AllTime("All-timers"),
    }

    @Immutable
    data class Segment(val run: Run, val ids: List<String>, val line: String, val cover: String?)

    @Immutable
    data class Session(val segments: List<Segment>) {
        val ids: Set<String> = segments.flatMap { it.ids }.toSet()
        fun segmentOf(id: String?): Segment? = segments.firstOrNull { id in it.ids }
    }

    /** what the dj is saying, and how far into it the voice is (in characters) for the captions */
    @Immutable
    data class Caption(val text: String, val spokenTo: Int, val done: Boolean = false)

    private val _session = MutableStateFlow<Session?>(null)
    val session: StateFlow<Session?> = _session.asStateFlow()

    private val _current = MutableStateFlow<Segment?>(null)
    val current: StateFlow<Segment?> = _current.asStateFlow()

    private val _caption = MutableStateFlow<Caption?>(null)
    val caption: StateFlow<Caption?> = _caption.asStateFlow()

    private val _starting = MutableStateFlow(false)
    val starting: StateFlow<Boolean> = _starting.asStateFlow()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var watch: Job? = null
    private var captionClear: Job? = null
    private var connection: PlayerConnection? = null
    private var appContext: Context? = null

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    // the phone has no working text to speech: captions only
    private var ttsFailed = false
    private var pendingLine: String? = null
    private var focus: AudioFocusRequest? = null

    // songs per run, and the fewest a run needs to be played at all
    private const val RunSize = 5
    private const val RunMinimum = 2

    /** builds a set and starts it; null when it's playing, otherwise why it couldn't */
    suspend fun start(context: Context, playerConnection: PlayerConnection): String? {
        if (_starting.value) return null
        // a guest's player follows the room's host, a dj set would fight it
        if (com.mochyy.mochymusic.social.ListenTogether.isGuest()) return "Leave the listening room first, the host is picking the songs"
        _starting.value = true
        try {
            appContext = context.applicationContext
            val name = context.dataStore.data.first()[UsernameKey].orEmpty().trim().substringBefore(' ')
            val runs = withContext(Dispatchers.IO) { pickRuns(playerConnection.database) }
            if (runs.sumOf { it.second.size } < 6) return "Play a few more songs first so your DJ gets your taste"

            val segments = runs.map { (run, songs) ->
                Segment(run, songs.map { it.id }, lineFor(run, songs), songs.firstOrNull()?.song?.thumbnailUrl)
            }
            val session = Session(segments)
            val all = runs.flatMap { it.second }
            stopWatching()
            _session.value = session
            _current.value = segments.first()
            connection = playerConnection
            playerConnection.playQueue(
                ListQueue(title = "Mochy DJ", items = all.map { it.toMediaItem() }, disableShuffle = true),
            )
            ensureTts(context.applicationContext)
            speak("${opening(name)} ${segments.first().line}")
            watch(playerConnection, session)
            return null
        } catch (e: Exception) {
            return "The DJ couldn't start: ${e.message ?: e.javaClass.simpleName}"
        } finally {
            _starting.value = false
        }
    }

    /** jumps to the start of the next run, the dj introducing it */
    fun switchItUp() {
        val session = _session.value ?: return
        val playerConnection = connection ?: return
        val now = _current.value
        val index = session.segments.indexOf(now)
        val next = session.segments.getOrNull(index + 1) ?: session.segments.firstOrNull() ?: return
        val player = playerConnection.player
        val first = next.ids.first()
        val at = (0 until player.mediaItemCount).firstOrNull { player.getMediaItemAt(it).mediaId == first } ?: return
        player.seekTo(at, 0L)
        if (!player.isPlaying) player.play()
    }

    /** ends the set's voice and captions; the songs already queued keep playing */
    fun stop() {
        stopWatching()
        _session.value = null
        _current.value = null
        hideCaption()
        tts?.stop()
        releaseFocus()
    }

    private fun stopWatching() {
        watch?.cancel()
        watch = null
    }

    // follows what plays: a run's first song gets its intro, and a song from outside the set ends the dj
    private fun watch(playerConnection: PlayerConnection, session: Session) {
        watch = scope.launch {
            playerConnection.service.currentMediaMetadata
                .map { it?.id }
                .distinctUntilChanged()
                .drop(1)
                .collect { id ->
                    if (id == null) return@collect
                    val segment = session.segmentOf(id)
                    if (segment == null) {
                        stop()
                        return@collect
                    }
                    val changed = segment != _current.value
                    _current.value = segment
                    if (changed && segment.ids.first() == id) speak(segment.line)
                }
        }
    }

    // ---- what it plays ----------------------------------------------------------------------------------------------

    private suspend fun pickRuns(db: MusicDatabase): List<Pair<Run, List<Song>>> {
        val now = LocalDateTime.now().toInstant(ZoneOffset.UTC).toEpochMilli()
        val day = 86_400_000L
        val used = HashSet<String>()
        fun List<Song>.fresh(): List<Song> = filter { used.add(it.id) }

        val recent = db.mostPlayedSongs(now - 14 * day, limit = 25).first().shuffled()
        val rotation = recent.take(RunSize * 2).fresh().take(RunSize)

        val throwbacks = db.forgottenFavorites().first().shuffled().fresh().take(RunSize)

        // songs related to what's on repeat that haven't been played yet
        val seeds = recent.take(4)
        val fresh = seeds.flatMap { runCatching { db.relatedSongs(it.id) }.getOrDefault(emptyList()) }
            .filter { it.song.totalPlayTime == 0L }
            .distinctBy { it.id }
            .shuffled()
            .fresh()
            .take(RunSize)

        val likes = db.likedSongsByPlayTimeAsc().first().take(60).shuffled().fresh().take(RunSize)
        val allTime = db.mostPlayedSongs(0L, limit = 40).first().shuffled().fresh().take(RunSize)

        val runs = listOf(
            Run.Rotation to rotation,
            Run.Fresh to fresh,
            Run.Throwbacks to throwbacks,
            Run.Likes to likes,
            Run.AllTime to allTime,
        ).filter { it.second.size >= RunMinimum }
        // never two quiet runs in a row at the start: lead with the strongest
        return runs.sortedByDescending { if (it.first == Run.Rotation) 1 else 0 }
    }

    // ---- what it says -----------------------------------------------------------------------------------------------

    private fun opening(name: String): String {
        val hour = LocalTime.now().hour
        val greet = when (hour) {
            in 5..11 -> "Good morning"
            in 12..16 -> "Good afternoon"
            in 17..21 -> "Good evening"
            else -> "Up late, huh"
        }
        val who = if (name.isNotBlank()) ", $name" else ""
        return listOf(
            "$greet$who. It's your Mochy DJ.",
            "Hey$who, Mochy DJ here. $greet.",
            "$greet$who. Mochy DJ on the decks.",
        ).random()
    }

    private fun lineFor(run: Run, songs: List<Song>): String {
        val first = songs.firstOrNull()
        val title = first?.song?.title?.let(::cleanTitle).orEmpty()
        val artist = first?.artists?.firstOrNull()?.name.orEmpty()
        val opener = if (title.isNotBlank() && artist.isNotBlank()) "$title by $artist" else title
        return when (run) {
            Run.Rotation -> listOf(
                "Starting with what you've had on repeat lately. Here's $opener.",
                "You've been looping these all week, so let's start there. $opener.",
            )
            Run.Throwbacks -> listOf(
                "Let's take it back. These were on your rotation a while ago. Starting with $opener.",
                "Throwback time. It's been a minute since you played $opener.",
            )
            Run.Fresh -> listOf(
                "Now something new. Picked these off what you've been playing. First up, $opener.",
                "Fresh finds, songs you haven't heard yet but probably should. Here's $opener.",
            )
            Run.Likes -> listOf(
                "Digging into your likes now, some you haven't heard in a while. $opener.",
                "From your liked songs, the ones that don't get played enough. Starting with $opener.",
            )
            Run.AllTime -> listOf(
                "And these are your all-timers. You know every word. $opener.",
                "Closing on your all-time favourites. Here's $opener.",
            )
        }.random()
    }

    // "Song (Official Video) [HD]" is said as "Song"
    private fun cleanTitle(title: String): String =
        title.replace(Regex("""\s*[(\[][^)\]]*(official|video|audio|lyric|visualizer|remaster|hd|4k|mv)[^)\]]*[)\]]""", RegexOption.IGNORE_CASE), "").trim()

    // ---- the voice --------------------------------------------------------------------------------------------------

    private fun ensureTts(context: Context) {
        if (tts != null) return
        tts = TextToSpeech(context) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            ttsFailed = !ttsReady
            if (ttsReady) tts?.apply {
                // the lines are english, so an english voice reads them, in the phone's own english if it has one
                val locale = Locale.getDefault().takeIf { it.language == "en" && isLanguageAvailable(it) >= TextToSpeech.LANG_AVAILABLE }
                    ?: Locale.US
                language = locale
                // the clearest offline voice in that language, falling back to whatever the engine picks
                runCatching {
                    voices?.filter { it.locale.language == locale.language && !it.isNetworkConnectionRequired }
                        ?.maxByOrNull { it.quality }
                        ?.let { voice = it }
                }
                setSpeechRate(1.03f)
                setPitch(1.0f)
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ASSISTANT)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) = Unit

                    override fun onRangeStart(utteranceId: String?, start: Int, end: Int, frame: Int) {
                        _caption.value = _caption.value?.copy(spokenTo = end)
                    }

                    override fun onDone(utteranceId: String?) = finished()

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) = finished()

                    override fun onError(utteranceId: String?, errorCode: Int) = finished()
                })
            }
            pendingLine?.let { line ->
                pendingLine = null
                scope.launch { if (ttsReady) speak(line) else readCaptionAlong(line) }
            }
        }
    }

    private fun speak(line: String) {
        captionClear?.cancel()
        _caption.value = Caption(line, spokenTo = 0)
        val engine = tts
        // no voice on this phone: the words still show, read at a talking pace
        if (engine == null || ttsFailed) {
            readCaptionAlong(line)
            return
        }
        // the voice is still waking up: it says this as soon as it can
        if (!ttsReady) {
            pendingLine = line
            return
        }
        requestFocus()
        engine.speak(line, TextToSpeech.QUEUE_FLUSH, null, "mochy-dj-${System.nanoTime()}")
    }

    // the captions without a voice: a word every ~third of a second
    private fun readCaptionAlong(line: String) {
        captionClear = scope.launch {
            var at = 0
            while (at < line.length) {
                delay(280)
                at = line.indexOf(' ', at + 1).let { if (it < 0) line.length else it }
                _caption.value = Caption(line, at)
            }
            _caption.value = Caption(line, line.length, done = true)
            delay(2_200)
            _caption.value = null
        }
    }

    private fun finished() {
        releaseFocus()
        captionClear?.cancel()
        captionClear = scope.launch {
            _caption.value = _caption.value?.let { it.copy(spokenTo = it.text.length, done = true) }
            delay(2_200)
            _caption.value = null
        }
    }

    /** hides the caption pill; the voice carries on */
    fun dismissCaption() = hideCaption()

    private fun hideCaption() {
        captionClear?.cancel()
        _caption.value = null
    }

    // asking for focus "may duck" turns the music down under the voice, and giving it back brings it up again
    private fun requestFocus() {
        val context = appContext ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(AudioManager::class.java) ?: return
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            .build()
        focus = request
        manager.requestAudioFocus(request)
    }

    private fun releaseFocus() {
        val context = appContext ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val request = focus ?: return
        focus = null
        context.getSystemService(AudioManager::class.java)?.abandonAudioFocusRequest(request)
    }
}
