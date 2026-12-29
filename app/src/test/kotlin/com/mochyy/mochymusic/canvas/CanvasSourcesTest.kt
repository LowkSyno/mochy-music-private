package com.mochyy.mochymusic.canvas

import com.google.protobuf.CodedOutputStream
import com.mochyy.mochymusic.backend.CanvasBackend
import com.mochyy.mochymusic.modules.graph.SlotItems
import com.mochyy.mochymusic.playback.StreamFacts
import com.mochyy.mochymusic.ui.player.styles.MeltBadge
import com.mochyy.mochymusic.utils.vpnCosts
import java.io.ByteArrayOutputStream
import java.util.Base64
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CanvasSourcesTest {
    private val track = "spotify:track:4uLU6hMCjMI75M1A2tKUQC"

    // ---- spotify ----

    @Test fun `the canvas link comes out of spotify's answer`() {
        val url = "https://canvaz.scdn.co/upload/artist/x/video/y.cnvs.mp4"
        assertEquals(SpotifyCanvasQuery.Answer.Found(url), SpotifyCanvasQuery.canvasIn("""{"data":{"trackUnion":{"canvas":{"url":"$url","type":"VIDEO_LOOPING"}}}}"""))
    }

    @Test fun `no canvas, a still one and an old question are told apart`() {
        assertEquals(SpotifyCanvasQuery.Answer.None, SpotifyCanvasQuery.canvasIn("""{"data":{"trackUnion":{"canvas":null}}}"""))
        assertEquals(SpotifyCanvasQuery.Answer.None, SpotifyCanvasQuery.canvasIn("""{"data":{"trackUnion":{"canvas":{"url":"https://i.scdn.co/a.jpg"}}}}"""))
        assertEquals(SpotifyCanvasQuery.Answer.Failed(oldId = true), SpotifyCanvasQuery.canvasIn("""{"errors":[{"message":"PersistedQueryNotFound"}]}"""))
        assertEquals(SpotifyCanvasQuery.Answer.Failed(oldId = false), SpotifyCanvasQuery.canvasIn("<html>"))
    }

    private fun hit(name: String, artist: String, uri: String) =
        """{"item":{"data":{"uri":"$uri","name":"$name","artists":{"items":[{"profile":{"name":"$artist"}}]}}}}"""

    @Test fun `search skips a cover version by someone else`() {
        val text = """{"data":{"searchV2":{"tracksV2":{"items":[${hit("Halo", "Karaoke Band", "spotify:track:a")},${hit("Halo", "Beyoncé", "spotify:track:b")}]}}}}"""
        assertEquals("spotify:track:b", SpotifyCanvasQuery.trackIn(text, "Halo", "Beyonce"))
        assertNull(SpotifyCanvasQuery.trackIn(text, "Hello", "Adele"))
    }

    @Test fun `the public search is read the same way`() {
        val text = """{"tracks":{"items":[{"name":"Halo (feat. Nova)","uri":"$track","artists":[{"name":"Beyoncé"}]}]}}"""
        assertEquals(track, SpotifyCanvasQuery.trackInPublic(text, "Halo", "Beyoncé"))
    }

    @Test fun `today's question ids are found in the player's script`() {
        val id = "ab".repeat(32)
        assertEquals(mapOf("canvas" to id), SpotifyCanvasQuery.idsIn("""x=new n.l("canvas","query","$id",null),y=new n.l("other","query","${"cd".repeat(32)}",null)"""))
    }

    private fun message(write: CodedOutputStream.() -> Unit) = ByteArrayOutputStream().also { CodedOutputStream.newInstance(it).apply(write).flush() }.toByteArray()

    @Test fun `the older answer only counts for the song asked about`() {
        fun answer(uri: String) = message { writeByteArray(1, message { writeString(1, "id"); writeString(2, "https://canvaz.scdn.co/a.cnvs.mp4"); writeString(5, uri) }) }
        assertEquals("https://canvaz.scdn.co/a.cnvs.mp4", SpotifyCanvasQuery.canvasInOld(answer(track), track))
        assertNull(SpotifyCanvasQuery.canvasInOld(answer("spotify:track:other"), track))
        assertNull(SpotifyCanvasQuery.canvasInOld(byteArrayOf(1, 2, 3), track))
    }

    @Test fun `the cookie is taken however it was pasted`() {
        val value = "AQ" + "b".repeat(80)
        assertEquals(value, SpotifyLogin.cookieIn(" $value\n"))
        assertEquals(value, SpotifyLogin.cookieIn("sp_t=1; sp_dc=$value; other=2"))
        assertNull(SpotifyLogin.cookieIn("https://open.spotify.com"))
        assertNull(SpotifyLogin.cookieIn("my password"))
    }

    // ---- apple music ----

    private fun song(name: String, artist: String, album: String) =
        """{"attributes":{"name":"$name","artistName":"$artist","albumName":"$album","url":"https://music.apple.com/us/album/x/123?i=4"}}"""

    private fun ranked(vararg songs: String, title: String = "Halo", artist: String = "Beyoncé") =
        AppleMotion.rank(parseCanvasJson("""{"results":{"songs":{"data":[${songs.joinToString(",")}]}}}"""), title, artist, null, null).map { it.obj("attributes").text("albumName") }

    @Test fun `apple's hits need the right artist and a real album`() {
        assertEquals(listOf("I Am"), ranked(song("Halo", "Someone", "Covers"), song("Halo", "Beyoncé", "Pop Essentials"), song("Halo", "Beyoncé", "I Am")))
        assertTrue(ranked(song("Single Ladies", "Beyoncé", "I Am")).isEmpty())
    }

    @Test fun `apple's clip keeps its tall cut beside the square one`() {
        val found = AppleMotion.coverOf(parseCanvasJson("""{"motionDetailSquare":{"video":"https://a/sq.m3u8"},"motionDetailTall":{"video":"https://a/tall.m3u8"}}"""), "Halo", "B", "I Am")!!
        assertEquals("https://a/sq.m3u8", found.preferredAnimationUrl)
        assertEquals("https://a/tall.m3u8", found.tallUrl)
        assertNull(AppleMotion.coverOf(null, null, null, null))
        assertEquals("123", AppleMotion.albumId(parseCanvasJson(song("Halo", "B", "I Am"))!!))
    }

    private fun pass(kid: String, exp: Long): String {
        fun part(text: String) = Base64.getUrlEncoder().withoutPadding().encodeToString(text.encodeToByteArray())
        return part("""{"alg":"ES256","kid":"$kid"}""") + "." + part("""{"iss":"x","exp":$exp}""") + ".sig"
    }

    @Test fun `the web player's own pass is picked, never one that ran out or was refused`() {
        val now = 1_800_000_000_000L
        val old = pass("WebPlayKid", 1_700_000_000)
        val other = pass("Other", 1_900_000_000)
        val own = pass("WebPlayKid", 1_900_000_000)
        val script = "a=\"$old\",b=\"$other\",c=\"$own\""
        assertEquals(own, AppleMotion.passIn(script, now, emptySet())?.first)
        assertEquals(other, AppleMotion.passIn(script, now, setOf(own))?.first)
        assertNull(AppleMotion.passIn("a=\"$old\"", now, emptySet()))
    }

    // ---- the hand-made list ----

    @Test fun `the list only answers for its own songs`() {
        val loops = CommunityLoops.read("""{"items":[{"song":"Halo","artist":"Beyoncé","url":"https://x/1.mp4"},{"song":"Bad","artist":"B","url":"http://x"}]}""")
        assertEquals(1, loops.size)
        assertEquals("https://x/1.mp4", CommunityLoops.pick(loops, "Halo", "Beyonce")?.preferredAnimationUrl)
        assertNull(CommunityLoops.pick(loops, "Halo", "Someone"))
    }

    @Test fun `titles in other scripts still match themselves only`() {
        assertTrue(sameSong("アイドル", listOf("YOASOBI"), "アイドル", "YOASOBI"))
        assertFalse(sameSong("夜に駆ける", listOf("YOASOBI"), "アイドル", "YOASOBI"))
    }

    // ---- the order ----

    private val art = canvasOf("https://x/a.mp4", null, null, null, null)

    private fun choose(order: List<String>, says: Map<String, CanvasSay>, pack: CanvasBackend.CanvasAnswer? = CanvasBackend.CanvasAnswer(null, true), list: CanvasSay? = CanvasSay.None) = runBlocking {
        val asked = mutableListOf<String>()
        CanvasFinder.choose(order, { asked += it; says[it] ?: CanvasSay.None }, { asked += if (it) "pack" else "pack early"; pack }, { asked += "list"; list }) to asked
    }

    @Test fun `spotify first is asked first and nothing after a hit`() {
        val (answer, asked) = choose(listOf(SlotItems.CanvasSpotify, SlotItems.CanvasApple), mapOf(SlotItems.CanvasSpotify to CanvasSay(art)))
        assertEquals(art, answer.artwork)
        assertEquals(listOf(SlotItems.CanvasSpotify), asked)
    }

    @Test fun `none is only sure when everyone really answered`() {
        val order = listOf(SlotItems.CanvasApple, SlotItems.CanvasSpotify)
        assertTrue(choose(order, emptyMap()).first.sure)
        assertTrue(choose(order, mapOf(SlotItems.CanvasSpotify to CanvasSay(null, CanvasTrouble.SignedOut))).first.sure)
        assertFalse(choose(order, mapOf(SlotItems.CanvasApple to CanvasSay(null, CanvasTrouble.NoAnswer))).first.sure)
        assertFalse(choose(order, emptyMap(), pack = null).first.sure)
        assertFalse(choose(order, emptyMap(), list = null).first.sure)
    }

    // ---- the check and the badge ----

    @Test fun `the check names what's in the way`() {
        val lines = MovingCheck.linesOf(MovingSetup(covers = false, offline = false, costly = true, wifiOnly = true, saver = true)).associateBy { it.part }
        assertEquals(MovingFix.CoversOn, lines[MovingPart.Covers]?.fix)
        assertEquals(MovingFix.UseMobile, lines[MovingPart.Connection]?.fix)
        assertEquals(MovingState.Blocked, lines[MovingPart.Saver]?.state)
        assertTrue(MovingCheck.linesOf(MovingSetup(true, false, true, false, false)).all { it.state == MovingState.Good })
    }

    @Test fun `a found cover that won't play is told apart`() {
        assertEquals(MovingState.Empty, MovingCheck.playerLine(emptyList()).state)
        assertEquals(MovingState.Good, MovingCheck.playerLine(listOf(4003, 0)).state)
        assertEquals(4003, MovingCheck.playerLine(listOf(4003)).code)
    }

    @Test fun `a vpn costs what it runs over`() {
        assertFalse(vpnCosts(freeUnder = true, overMobile = false))
        assertTrue(vpnCosts(freeUnder = true, overMobile = true))
        assertTrue(vpnCosts(freeUnder = false, overMobile = false))
    }

    @Test fun `lossless is never claimed for a compressed stream`() {
        assertNull(MeltBadge.of(StreamFacts("OPUS", 48_000), 130_000))
        assertEquals(MeltBadge.High, MeltBadge.of(StreamFacts("AAC", 44_100), 256_000))
        assertNull(MeltBadge.of(StreamFacts("AAC", 44_100, fromModule = true), 256_000))
        assertEquals(MeltBadge.Lossless, MeltBadge.of(StreamFacts("FLAC", 44_100), null))
        assertEquals(MeltBadge.HiRes, MeltBadge.of(StreamFacts("FLAC", 96_000), null))
        assertEquals(MeltBadge.Atmos, MeltBadge.of(StreamFacts("DOLBY ATMOS", 48_000), null))
    }
}
