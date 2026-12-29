// spotify's own canvas for a song, asked for with the person's own sign-in.
// ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import android.content.Context
import com.mochyy.mochymusic.module.catalog.CanvasArtwork
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runInterruptible
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody

internal object SpotifyLoops {
    private const val SearchAddress = "https://api-partner.spotify.com/pathfinder/v1/query"
    private const val PublicSearch = "https://api.spotify.com/v1/search"
    private const val OldAddress = "https://spclient.wg.spotify.com/canvaz-cache/v0/canvases"
    private const val IdsRetryMs = 30L * 60 * 1000

    @Volatile private var ids: Map<String, String> = SpotifyCanvasQuery.KnownIds
    @Volatile private var idsReadAt = 0L

    suspend fun find(context: Context, title: String, artist: String): CanvasArtwork? {
        val pass = SpotifyLogin.pass(context)
        return try {
            look(pass, title, artist)
        } catch (e: CanvasWebException) {
            // an hour is up sooner on spotify's side now and then
            if (e.code != 401) throw e
            SpotifyLogin.drop(pass)
            val fresh = SpotifyLogin.pass(context)
            look(fresh, title, artist)
        }
    }

    private suspend fun look(pass: SpotifyPass, title: String, artist: String): CanvasArtwork? = runInterruptible(Dispatchers.IO) {
        val track = search(pass, title, artist) ?: return@runInterruptible null
        val url = canvas(pass, track) ?: return@runInterruptible null
        canvasOf(url, null, title, artist, null)
    }

    private fun headers(pass: SpotifyPass): Map<String, String> = buildMap {
        put("Authorization", "Bearer ${pass.token}")
        pass.client?.let { put("Client-Token", it) }
        put("App-platform", "WebPlayer")
        put("Accept", "application/json")
        put("Accept-Language", "en")
    }

    // ---- which song ----

    private fun search(pass: SpotifyPass, title: String, artist: String): String? {
        val words = "$title $artist"
        // both ways are open to this kind of sign-in, but either one turns it away now and then
        val own = runCatching { ask(SpotifyCanvasQuery.Search) { id -> playerSearch(pass, words, id) } }
        own.getOrNull()?.let { SpotifyCanvasQuery.trackIn(it, title, artist) }?.let { return it }
        val url = PublicSearch.toHttpUrl().newBuilder().addQueryParameter("q", words).addQueryParameter("type", "track").addQueryParameter("limit", "10").build().toString()
        return try {
            SpotifyCanvasQuery.trackInPublic(canvasText(url, headers(pass)), title, artist)
        } catch (e: CanvasWebException) {
            // the player's own search did answer, and it simply doesn't have the song
            if (own.isSuccess && e.code != 401) null else throw e
        }
    }

    private fun playerSearch(pass: SpotifyPass, words: String, id: String): String {
        val question = parseCanvasJson(SpotifyCanvasQuery.searchBody(words, id))
        val url = SearchAddress.toHttpUrl().newBuilder()
            .addQueryParameter("operationName", SpotifyCanvasQuery.Search)
            .addQueryParameter("variables", question.obj("variables").toString())
            .addQueryParameter("extensions", question.obj("extensions").toString())
            .build().toString()
        return canvasText(url, headers(pass))
    }

    // ---- its canvas ----

    private fun canvas(pass: SpotifyPass, track: String): String? {
        val answer = runCatching {
            SpotifyCanvasQuery.canvasIn(ask(SpotifyCanvasQuery.Canvas) { id -> canvasPost(SpotifyCanvasQuery.Address, SpotifyCanvasQuery.canvasBody(track, id), headers(pass)) })
        }
        (answer.getOrNull() as? SpotifyCanvasQuery.Answer.Found)?.let { return it.url }
        return try {
            old(pass, track)
        } catch (e: CanvasWebException) {
            if (answer.getOrNull() == SpotifyCanvasQuery.Answer.None && e.code != 401) null else throw e
        }
    }

    private fun old(pass: SpotifyPass, track: String): String? {
        val request = canvasRequest(OldAddress, headers(pass))
            .header("Accept", "application/protobuf")
            .post(SpotifyCanvasQuery.oldRequest(track).toRequestBody("application/protobuf".toMediaType()))
            .build()
        return SpotifyCanvasQuery.canvasInOld(canvasBytes(request), track)
    }

    // ---- the questions' ids ----

    // spotify renames its questions when it rebuilds the player; one it doesn't know anymore is looked up again, once
    private fun ask(name: String, send: (id: String) -> String): String {
        val known = ids.getValue(name)
        val first = runCatching { send(known) }
        val code = (first.exceptionOrNull() as? CanvasWebException)?.code
        first.getOrNull()?.let { if (!SpotifyCanvasQuery.idIsOld(it)) return it }
        if (code == null || code in RenamedCodes) {
            readIds()
            val now = ids.getValue(name)
            if (now != known) return send(now)
        }
        return first.getOrThrow()
    }

    private val RenamedCodes = setOf(400, 404, 412, 422)

    @Synchronized
    private fun readIds() {
        val now = System.currentTimeMillis()
        if (idsReadAt != 0L && now - idsReadAt < IdsRetryMs) return
        idsReadAt = now
        runCatching {
            for (script in SpotifyCanvasQuery.scriptsIn(canvasText("https://open.spotify.com/")).take(8)) {
                ids = ids + SpotifyCanvasQuery.idsIn(canvasText(script))
            }
        }
    }
}
