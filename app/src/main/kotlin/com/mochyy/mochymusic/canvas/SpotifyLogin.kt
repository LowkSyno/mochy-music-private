// the person's own spotify sign-in, which spotify wants before it shows a canvas. the cookie stays on this phone, sealed with
// the app's other secrets, and only ever goes back to spotify.
// the way in is ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord

package com.mochyy.mochymusic.canvas

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.datastore.preferences.core.edit
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.mochyy.mochymusic.constants.SpotifyCanvasCookieKey
import com.mochyy.mochymusic.importer.account.DESKTOP_USER_AGENT
import com.mochyy.mochymusic.importer.account.SPOTIFY_TOKEN_HEADER
import com.mochyy.mochymusic.ui.screens.settings.importsync.BRIDGE_NAME
import com.mochyy.mochymusic.ui.screens.settings.importsync.HOOK_JS
import com.mochyy.mochymusic.ui.screens.settings.importsync.SpotifySessionProbeJs
import com.mochyy.mochymusic.ui.screens.settings.importsync.hideAppIdentity
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import java.util.UUID
import java.util.concurrent.atomic.AtomicReference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject

/** what spotify's servers want with every question: who's asking, and from which app */
internal class SpotifyPass(val token: String, val client: String?, val until: Long)

internal class SpotifyLoginException(val trouble: CanvasTrouble) : Exception(trouble.name)

object SpotifyLogin {
    private const val Player = "https://open.spotify.com"
    private const val PlayerWaitMs = 25_000L
    // the player asks for its second key right after the first
    private const val ClientWaitMs = 5_000L
    // the page starts out as nobody until it has seen the cookie
    private const val NobodyWaitMs = 8_000L
    private const val PassLifeMs = 50L * 60 * 1000
    private const val RetryMs = 2L * 60 * 1000

    private val lock = Mutex()
    @Volatile private var pass: SpotifyPass? = null
    @Volatile private var expired: String? = null
    @Volatile private var retryAt = 0L

    fun isSignedIn(context: Context): Boolean = cookie(context) != null

    private fun cookie(context: Context): String? = context.dataStore[SpotifyCanvasCookieKey]?.takeIf { it.isNotBlank() }

    /** true once kept; false for something that can't be spotify's cookie */
    suspend fun signIn(context: Context, pasted: String): Boolean {
        val cookie = cookieIn(pasted) ?: return false
        forgetPass()
        context.dataStore.edit { it[SpotifyCanvasCookieKey] = cookie }
        return true
    }

    suspend fun signOut(context: Context) {
        forgetPass()
        context.dataStore.edit { it.remove(SpotifyCanvasCookieKey) }
    }

    private fun forgetPass() {
        pass = null
        expired = null
        retryAt = 0L
    }

    // people paste the bare value, "sp_dc=…" or a whole line of cookies
    internal fun cookieIn(pasted: String): String? {
        val text = pasted.trim().trim('"')
        val value = if ("sp_dc" in text) {
            Regex("""sp_dc["']?\s*[=:\t ]\s*["']?([A-Za-z0-9_\-.%]+)""").find(text)?.groupValues?.get(1)
        } else text
        return value?.takeIf { it.length in 40..600 && it.all { c -> c.isLetterOrDigit() || c in "_-.%" } }
    }

    internal fun drop(old: SpotifyPass) {
        if (pass === old) pass = null
    }

    internal suspend fun pass(context: Context): SpotifyPass = lock.withLock {
        val cookie = cookie(context) ?: throw SpotifyLoginException(CanvasTrouble.SignedOut)
        val now = System.currentTimeMillis()
        pass?.let { if (now < it.until) return@withLock it }
        if (expired == cookie) throw SpotifyLoginException(CanvasTrouble.LoginExpired)
        if (now < retryAt) throw SpotifyLoginException(CanvasTrouble.LoginStuck)
        val seen = withContext(Dispatchers.Main) { openPlayer(context.applicationContext, cookie) }
        val token = seen.token
        if (token == null) {
            if (seen.nobody) {
                expired = cookie
                throw SpotifyLoginException(CanvasTrouble.LoginExpired)
            }
            retryAt = now + RetryMs
            throw SpotifyLoginException(CanvasTrouble.LoginStuck)
        }
        val client = seen.client ?: runInterruptible(Dispatchers.IO) { askForClient(seen) }
        SpotifyPass(token, client, System.currentTimeMillis() + PassLifeMs).also { pass = it }
    }

    // ---- the player, opened out of sight ----

    private class Seen {
        var token: String? = null
        var client: String? = null
        var clientId: String? = null
        var version: String? = null
        // spotify answered, but as a visitor
        var nobody = false
    }

    // spotify only honours a token its own web player asked for, so that page is loaded for real with the person's cookie and listened to
    @SuppressLint("SetJavaScriptEnabled", "RequiresFeature")
    private suspend fun openPlayer(context: Context, cookie: String): Seen {
        val seen = Seen()
        val news = Channel<Pair<String, String>>(Channel.UNLIMITED)
        CookieManager.getInstance().apply {
            setAcceptCookie(true)
            for (origin in listOf(Player, "https://accounts.spotify.com")) setCookie(origin, "sp_dc=$cookie; Domain=.spotify.com; Path=/; Secure")
            flush()
        }
        // with a token still kept from last time the page never asks for a new one, and there's nothing to hear
        runCatching { WebStorage.getInstance().deleteOrigin(Player) }
        val page = AtomicReference<String?>(Player)
        var view: WebView? = null
        try {
            view = WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = true
                settings.blockNetworkImage = true
                settings.allowFileAccess = false
                settings.allowContentAccess = false
                settings.userAgentString = DESKTOP_USER_AGENT
                hideAppIdentity()
                CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
                addJavascriptInterface(Listener { name, value -> if (isPlayer(page.get())) news.trySend(name to value) }, BRIDGE_NAME)
                val early = WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
                if (early) runCatching { WebViewCompat.addDocumentStartJavaScript(this, HOOK_JS, setOf(Player)) }
                webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = !isSpotify(request.url?.toString())

                    override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
                        page.set(url)
                        if (isPlayer(url)) view.evaluateJavascript(HOOK_JS, null)
                    }

                    override fun onPageFinished(view: WebView, url: String?) {
                        page.set(url)
                        if (!isPlayer(url)) return
                        view.evaluateJavascript(HOOK_JS, null)
                        view.evaluateJavascript(SpotifySessionProbeJs, null)
                    }
                }
                loadUrl("$Player/")
            }
            withTimeoutOrNull(PlayerWaitMs) {
                while (seen.token == null) {
                    val wait = if (seen.nobody) NobodyWaitMs else PlayerWaitMs
                    val (name, value) = withTimeoutOrNull(wait) { news.receive() } ?: break
                    seen.hear(name, value)
                }
            }
            if (seen.token != null && seen.client == null) withTimeoutOrNull(ClientWaitMs) {
                while (seen.client == null) news.receive().let { (name, value) -> seen.hear(name, value) }
            }
        } finally {
            runCatching {
                view?.stopLoading()
                view?.removeJavascriptInterface(BRIDGE_NAME)
                view?.destroy()
            }
        }
        return seen
    }

    private fun Seen.hear(name: String, value: String) {
        when (name.lowercase()) {
            "client-token" -> client = value
            SPOTIFY_TOKEN_HEADER -> parseCanvasJson(value)?.let { said ->
                said.text("clientId")?.let { clientId = it }
                said.text("clientVersion")?.let { version = it }
                val new = said.text("token") ?: return
                if (said.text("anonymous") == "true") nobody = true else token = new
            }
        }
    }

    private class Listener(private val tell: (String, String) -> Unit) {
        @JavascriptInterface
        fun onHeader(name: String?, value: String?, @Suppress("UNUSED_PARAMETER") url: String?) {
            if (!name.isNullOrBlank() && !value.isNullOrBlank()) tell(name, value)
        }
    }

    private fun isPlayer(url: String?): Boolean = runCatching { Uri.parse(url ?: return false).let { it.scheme == "https" && it.host == "open.spotify.com" } }.getOrDefault(false)

    private fun isSpotify(url: String?): Boolean = runCatching {
        Uri.parse(url ?: return false).let { it.scheme == "https" && (it.host == "spotify.com" || it.host?.endsWith(".spotify.com") == true) }
    }.getOrDefault(false)

    // the second key, asked for the way the page does when it wasn't heard asking
    private fun askForClient(seen: Seen): String? {
        val id = seen.clientId ?: return null
        val version = seen.version ?: return null
        val device = CookieManager.getInstance().getCookie(Player).orEmpty().split(';').map { it.trim() }
            .firstOrNull { it.startsWith("sp_t=") }?.removePrefix("sp_t=") ?: UUID.randomUUID().toString()
        val body = buildJsonObject {
            putJsonObject("client_data") {
                put("client_version", version)
                put("client_id", id)
                putJsonObject("js_sdk_data") {
                    put("device_brand", "unknown")
                    put("device_model", "unknown")
                    put("os", "android")
                    put("os_version", Build.VERSION.RELEASE.orEmpty())
                    put("device_id", device)
                    put("device_type", "smartphone")
                }
            }
        }.toString()
        return runCatching { parseCanvasJson(canvasPost("https://clienttoken.spotify.com/v1/clienttoken", body, mapOf("Accept" to "application/json"))) }
            .getOrNull().obj("granted_token").text("token")
    }
}
