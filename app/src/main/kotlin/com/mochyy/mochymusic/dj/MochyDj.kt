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
import androidx.media3.common.MediaItem
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.constants.DjTalkKey
import com.mochyy.mochymusic.constants.DjVoiceKey
import com.mochyy.mochymusic.constants.UsernameKey
import com.mochyy.mochymusic.module.catalog.SongItem
import com.mochyy.mochymusic.module.catalog.WatchEndpoint
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.utils.OfflineMode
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
import kotlinx.coroutines.withTimeoutOrNull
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
        Friends("From your friends"),
        Likes("Deep in your likes"),
        AllTime("All-timers"),
    }

    /** how much the dj talks */
    enum class Talk(val label: String, val hint: String) {
        Every("Every new run", "Introduces each run of songs"),
        Sometimes("Now and then", "Says hi, then talks every other run"),
        Captions("Captions only", "No voice, the words just show up top"),
        ;

        companion object {
            fun of(name: String?): Talk = entries.firstOrNull { it.name == name } ?: Every
        }
    }

    // one song the dj can play, from your library or from youtube music
    private data class Pick(val id: String, val title: String, val artist: String, val cover: String?, val item: () -> MediaItem)

    private fun Song.pick() = Pick(id, song.title, artists.firstOrNull()?.name.orEmpty(), song.thumbnailUrl) { toMediaItem() }
    private fun SongItem.pick() = Pick(id, title, artists.firstOrNull()?.name.orEmpty(), thumbnail) { toMediaItem() }

    @Immutable
    data class Segment(val run: Run, val ids: List<String>, val line: String, val cover: String?)

    @Immutable
    data class Session(val segments: List<Segment>) {
        val ids: Set<String> = segments.flatMap { it.ids }.toSet()
        // a song can come back in a later set, so look from where the set is now first
        fun segmentOf(id: String?, from: Int = 0): Segment? =
            segments.drop(from.coerceAtLeast(0)).firstOrNull { id in it.ids } ?: segments.firstOrNull { id in it.ids }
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
    // picking the next set while the last run of this one plays, so the dj never runs out
    private var extending: Job? = null
    private var captionClear: Job? = null
    private var connection: PlayerConnection? = null
    private var appContext: Context? = null

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    // the phone has no working text to speech: captions only
    private var ttsFailed = false
    private var pendingLine: String? = null
    private var focus: AudioFocusRequest? = null
    // the settings, read when a set starts and when they're changed
    @Volatile private var talk = Talk.Every
    @Volatile private var voiceName = ""
    private var appliedVoice: String? = null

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
            val prefs = context.dataStore.data.first()
            val name = prefs[UsernameKey].orEmpty().trim().substringBefore(' ')
            talk = Talk.of(prefs[DjTalkKey])
            voiceName = prefs[DjVoiceKey].orEmpty()
            val runs = withContext(Dispatchers.IO) { pickRuns(playerConnection.database) }
            if (runs.sumOf { it.picks.size } < 6) {
                return if (OfflineMode.isOn) "Offline mode is on and not enough songs are downloaded for a set"
                else "Play a few more songs first so your DJ gets your taste"
            }

            val segments = runs.map { r -> Segment(r.run, r.picks.map { it.id }, r.line, r.picks.firstOrNull()?.cover) }
            val session = Session(segments)
            val all = runs.flatMap { it.picks }
            stopWatching()
            _session.value = session
            _current.value = segments.first()
            connection = playerConnection
            playerConnection.playQueue(
                ListQueue(title = "Mochy DJ", items = all.map { it.item() }, disableShuffle = true),
            )
            if (talk != Talk.Captions) ensureTts(context.applicationContext)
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
        if (index == session.segments.lastIndex) extend(playerConnection)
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
        extending?.cancel()
        extending = null
    }

    // follows what plays: a run's first song gets its intro, the last run lines up the next set,
    // and a song from outside the set ends the dj
    private fun watch(playerConnection: PlayerConnection, session: Session) {
        watch = scope.launch {
            playerConnection.service.currentMediaMetadata
                .map { it?.id }
                .distinctUntilChanged()
                .drop(1)
                .collect { id ->
                    if (id == null) return@collect
                    // the set grows as it plays, so always read the latest one
                    val live = _session.value ?: session
                    val segment = live.segmentOf(id, from = live.segments.indexOf(_current.value))
                    if (segment == null) {
                        stop()
                        return@collect
                    }
                    val changed = segment != _current.value
                    _current.value = segment
                    // "now and then" skips every other intro; the run's title still changes on the card
                    val index = live.segments.indexOf(segment)
                    val quiet = talk == Talk.Sometimes && index % 2 == 1
                    if (changed && segment.ids.first() == id && !quiet) speak(segment.line)
                    if (index == live.segments.lastIndex) extend(playerConnection)
                }
        }
    }

    /** picks the next set and puts it right behind this one, so the dj keeps going like a radio station */
    private fun extend(playerConnection: PlayerConnection) {
        if (extending?.isActive == true) return
        val before = _session.value ?: return
        extending = scope.launch {
            val played = before.segments.flatMap { it.ids }
            val runs = withContext(Dispatchers.IO) {
                runCatching {
                    pickRuns(playerConnection.database, avoid = played.toSet())
                        .takeIf { r -> r.sumOf { it.picks.size } >= 6 }
                        // a small library runs dry: older songs from the set may come back, never the latest ones
                        ?: pickRuns(playerConnection.database, avoid = played.takeLast(15).toSet())
                }.getOrNull()
            }
            // stopped, or a new set started, while this one was being picked
            if (_session.value !== before) return@launch
            if (runs == null || runs.sumOf { it.picks.size } < RunMinimum) return@launch
            val player = playerConnection.player
            val last = (player.mediaItemCount - 1 downTo 0).firstOrNull { player.getMediaItemAt(it).mediaId in before.ids }
                ?: return@launch
            val added = runs.map { r -> Segment(r.run, r.picks.map { it.id }, r.line, r.picks.firstOrNull()?.cover) }
            // the first new run says the set carries on
            val linked = listOf(added.first().let { it.copy(line = "${carryOn()} ${it.line}") }) + added.drop(1)
            _session.value = Session(before.segments + linked)
            player.addMediaItems(last + 1, runs.flatMap { it.picks }.map { it.item() })
        }
    }

    // ---- what it plays ----------------------------------------------------------------------------------------------

    private class PickedRun(val run: Run, val picks: List<Pick>, val line: String)

    private suspend fun pickRuns(db: MusicDatabase, avoid: Set<String> = emptySet()): List<PickedRun> {
        val now = LocalDateTime.now().toInstant(ZoneOffset.UTC).toEpochMilli()
        val day = 86_400_000L
        val offline = OfflineMode.isOn
        // songs already in the set (when it's growing) aren't picked again
        val used = HashSet(avoid)
        // offline, only songs that are on the phone can play
        fun List<Song>.playable(): List<Song> = if (offline) filter { it.song.isDownloaded || it.song.isLocal } else this
        // up to a run's worth not picked yet; only the songs taken are marked, the rest stay free for other runs
        fun List<Pick>.fresh(): List<Pick> {
            val out = ArrayList<Pick>()
            for (p in this) {
                if (out.size == RunSize) break
                if (used.add(p.id)) out += p
            }
            return out
        }

        val recent = db.mostPlayedSongs(now - 14 * day, limit = 25).first().playable().shuffled()
        val rotation = recent.map { it.pick() }.fresh()

        val throwbacks = db.forgottenFavorites().first().playable().shuffled().map { it.pick() }.fresh().take(RunSize)

        // what friends are playing right now, the dj names them
        val friendsNow = if (offline) emptyList() else Social.friends.value
            .filter { it.shownStatus != "offline" && it.presence?.songId != null && it.presence?.songTitle != null }
            .take(RunSize)
        val friendPicks = friendsNow.mapNotNull { f ->
            val p = f.presence ?: return@mapNotNull null
            val id = p.songId ?: return@mapNotNull null
            val meta = com.mochyy.mochymusic.models.MediaMetadata(
                id, p.songTitle.orEmpty(), listOf(com.mochyy.mochymusic.models.MediaMetadata.Artist(null, p.songArtist.orEmpty())), -1, p.songArtwork,
            )
            Pick(id, p.songTitle.orEmpty(), p.songArtist.orEmpty(), p.songArtwork) { meta.toMediaItem() }
        }.fresh()
        val friendNames = friendsNow.filter { f -> friendPicks.any { it.id == f.presence?.songId } }
            .map { it.profile.displayName.ifBlank { it.profile.username }.substringBefore(' ') }

        // songs related to what's on repeat that you haven't played, topped up from youtube music when online
        val seeds = recent.take(4)
        val localFresh = seeds.flatMap { runCatching { db.relatedSongs(it.id) }.getOrDefault(emptyList()) }
            .playable()
            .filter { it.song.totalPlayTime == 0L }
            .distinctBy { it.id }
            .shuffled()
            .map { it.pick() }
            .fresh()
            .take(RunSize)
        val fresh = if (localFresh.size >= RunSize || offline) localFresh else {
            val known = HashSet<String>()
            val online = seeds.take(2).flatMap { seed ->
                withTimeoutOrNull(6_000) { CatalogBackend.next(WatchEndpoint(videoId = seed.id)).getOrNull()?.items }.orEmpty()
            }.filter { item ->
                // only songs you haven't played yet
                known.add(item.id) && (db.getSongByIdBlocking(item.id)?.song?.totalPlayTime ?: 0L) == 0L
            }.shuffled().map { it.pick() }.fresh()
            (localFresh + online).take(RunSize)
        }

        val likes = db.likedSongsByPlayTimeAsc().first().playable().take(60).shuffled().map { it.pick() }.fresh().take(RunSize)
        val allTime = db.mostPlayedSongs(0L, limit = 40).first().playable().shuffled().map { it.pick() }.fresh().take(RunSize)

        val runs = listOf(
            Run.Rotation to rotation,
            Run.Fresh to fresh,
            Run.Friends to friendPicks,
            Run.Throwbacks to throwbacks,
            Run.Likes to likes,
            Run.AllTime to allTime,
        ).filter { (run, picks) -> picks.size >= if (run == Run.Friends) 1 else RunMinimum }
        // never two quiet runs in a row at the start: lead with the strongest
        return runs.sortedByDescending { if (it.first == Run.Rotation) 1 else 0 }
            .map { (run, picks) -> PickedRun(run, picks, lineFor(run, picks, friendNames)) }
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

    // said before the first run of each new set
    private fun carryOn(): String = listOf(
        "Still here, keeping it going.",
        "We're not done yet.",
        "Let's keep this going.",
        "Staying on the decks a little longer.",
    ).random()

    private fun lineFor(run: Run, picks: List<Pick>, friendNames: List<String>): String {
        val first = picks.firstOrNull()
        val title = first?.title?.let(::cleanTitle).orEmpty()
        val artist = first?.artist.orEmpty()
        val opener = if (title.isNotBlank() && artist.isNotBlank()) "$title by $artist" else title
        val who = when (friendNames.size) {
            0 -> "your friends"
            1 -> friendNames[0]
            2 -> "${friendNames[0]} and ${friendNames[1]}"
            else -> "${friendNames[0]}, ${friendNames[1]} and the others"
        }
        val firstFriend = friendNames.firstOrNull() ?: "a friend"
        return when (run) {
            Run.Friends -> listOf(
                "Let's see what $who ${if (friendNames.size == 1) "is" else "are"} playing right now. $firstFriend's on $opener.",
                "Checking in on $who. Here's what $firstFriend has on right now, $opener.",
            )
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
                "Your all-time favourites now. Here's $opener.",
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
        // captions only, or no voice on this phone: the words still show, read at a talking pace
        if (talk == Talk.Captions || engine == null || ttsFailed) {
            readCaptionAlong(line)
            return
        }
        // the voice is still waking up: it says this as soon as it can
        if (!ttsReady) {
            pendingLine = line
            return
        }
        applyVoice(engine)
        requestFocus()
        engine.speak(line, TextToSpeech.QUEUE_FLUSH, null, "mochy-dj-${System.nanoTime()}")
    }

    // the voice picked in the dj's settings, set on the engine only when it changed
    private fun applyVoice(engine: TextToSpeech) {
        if (voiceName == appliedVoice) return
        appliedVoice = voiceName
        if (voiceName.isBlank()) return
        runCatching { engine.voices?.firstOrNull { it.name == voiceName }?.let { engine.voice = it } }
    }

    // ---- settings ---------------------------------------------------------------------------------------------------

    /** a voice you can pick: its engine name and a readable label */
    data class VoiceOption(val name: String, val label: String)

    /** the phone's offline english voices, waking the voice engine if it isn't yet; empty when the phone has none */
    suspend fun voices(context: Context): List<VoiceOption> {
        appContext = context.applicationContext
        ensureTts(context.applicationContext)
        withTimeoutOrNull(4_000) { while (!ttsReady && !ttsFailed) delay(100) }
        val engine = tts?.takeIf { ttsReady } ?: return emptyList()
        val all = runCatching { engine.voices?.toList() }.getOrNull().orEmpty()
            .filter { it.locale.language == "en" && !it.isNetworkConnectionRequired }
            .sortedWith(compareBy({ it.locale.displayCountry }, { -it.quality }, { it.name }))
        // "English (United States) · 2" reads better than "en-us-x-iol-local"
        val counts = HashMap<String, Int>()
        return all.take(16).map { v ->
            val place = v.locale.displayCountry.ifBlank { "English" }
            val n = (counts[place] ?: 0) + 1
            counts[place] = n
            VoiceOption(v.name, "$place · voice $n" + if (v.quality >= android.speech.tts.Voice.QUALITY_HIGH) " · HD" else "")
        }
    }

    /** says a short line in [name] so you can hear it before picking it */
    fun preview(context: Context, name: String) {
        appContext = context.applicationContext
        ensureTts(context.applicationContext)
        val engine = tts?.takeIf { ttsReady } ?: return
        voiceName = name
        appliedVoice = null
        if (name.isBlank()) runCatching { engine.voice = engine.defaultVoice }
        // always out loud, even with captions only picked: that's the point of a preview
        val line = "Hey, it's your Mochy DJ. This is how I'll sound."
        captionClear?.cancel()
        _caption.value = Caption(line, spokenTo = 0)
        applyVoice(engine)
        requestFocus()
        engine.speak(line, TextToSpeech.QUEUE_FLUSH, null, "mochy-dj-preview-${System.nanoTime()}")
    }

    /** remembers how much the dj talks, taking effect at its next line */
    fun setTalk(value: Talk) {
        talk = value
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
