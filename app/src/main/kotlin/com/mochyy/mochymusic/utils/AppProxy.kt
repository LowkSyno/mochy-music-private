// the proxy from settings for everything that talks to youtube, read on each request so a change needs no restart

package com.mochyy.mochymusic.utils

import androidx.datastore.preferences.core.Preferences
import com.mochyy.mochymusic.constants.ProxyEnabledKey
import com.mochyy.mochymusic.constants.ProxyPasswordKey
import com.mochyy.mochymusic.constants.ProxyTypeKey
import com.mochyy.mochymusic.constants.ProxyUrlKey
import com.mochyy.mochymusic.constants.ProxyUsernameKey
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.extensions.toEnum
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.ConnectionPool
import okhttp3.Credentials
import okhttp3.Dispatcher
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.net.Authenticator
import java.net.InetSocketAddress
import java.net.PasswordAuthentication
import java.net.Proxy
import java.net.ProxySelector
import java.net.SocketAddress
import java.net.URI
import java.util.concurrent.TimeUnit

data class ProxyConfig(
    val type: Proxy.Type,
    val address: InetSocketAddress,
    val username: String,
    val password: String,
) {
    val hasLogin: Boolean get() = username.isNotEmpty() || password.isNotEmpty()
}

object AppProxy {
    @Volatile
    var current: ProxyConfig? = null
        private set

    // one pool and dispatcher for every client in the app, so dozens of helpers don't each spin up their own thread pools
    internal val connectionPool = ConnectionPool()
    internal val dispatcher = Dispatcher().apply {
        maxRequests = 64
        maxRequestsPerHost = 10
    }

    // shared base client so callers can use newBuilder() instead of allocating fresh pools and executors
    val sharedClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .dispatcher(dispatcher)
            .connectionPool(connectionPool)
            .followSslRedirects(false)
            .followAppProxy()
            .build()
    }

    /** covers go straight out, the proxy's data is spent on songs and searches only */
    @Volatile
    var coversDirect = false

    // the phone's own proxy setting, kept from before mochy's selector took the default's place
    private val phoneSelector: ProxySelector? = ProxySelector.getDefault()

    private fun phones(uri: URI?): List<Proxy> =
        (ProxySelector.getDefault().takeUnless { it === youTubeSelector } ?: phoneSelector)?.select(uri) ?: listOf(Proxy.NO_PROXY)

    // with no proxy of ours the phone's own proxy setting still counts, as it did before
    internal val selector = object : ProxySelector() {
        override fun select(uri: URI?): List<Proxy> {
            val host = uri?.host.orEmpty()
            val proxy = CatalogBackend.proxy ?: return phones(uri)
            // a server at home or on this phone is never behind the proxy
            if (isAtHome(host) || (coversDirect && isCoverHost(host))) return phones(uri)
            return listOf(proxy)
        }

        override fun connectFailed(uri: URI?, address: SocketAddress?, error: IOException?) = Unit
    }

    // A source pack brings a network client of its own, which asks java's default selector. Without this its searches and
    // song lookups went straight out while the songs came through the proxy, and youtube refuses a song asked for from one
    // address and fetched from another. It can't sign in to an http proxy, so one with a login still isn't used here.
    private val youTubeSelector = object : ProxySelector() {
        override fun select(uri: URI?): List<Proxy> {
            val proxy = CatalogBackend.proxy?.takeIf { it.type() == Proxy.Type.SOCKS || CatalogBackend.proxyAuth == null }
            return if (proxy != null && isYouTubeHost(uri?.host.orEmpty())) listOf(proxy) else phones(uri)
        }

        override fun connectFailed(uri: URI?, address: SocketAddress?, error: IOException?) = Unit
    }

    /** before anything builds a network client: a client keeps the selector that was there when it was made */
    fun takeOverDefaults() {
        ProxySelector.setDefault(youTubeSelector)
    }

    private fun isYouTubeHost(host: String): Boolean = YouTubeHosts.any { host == it || host.endsWith(".$it") }

    private fun isCoverHost(host: String): Boolean = CoverHosts.any { host == it || host.endsWith(".$it") }

    internal fun isAtHome(host: String): Boolean {
        if (host == "localhost" || HomeNames.any { host.endsWith(it) }) return true
        if (host.startsWith("[")) return host == "[::1]" || host.startsWith("[fe80", true) || host.startsWith("[fd", true) || host.startsWith("[fc", true)
        val parts = host.split('.').map { it.toIntOrNull() ?: return false }
        if (parts.size != 4) return false
        return when (parts[0]) {
            10, 127 -> true
            100 -> parts[1] in 64..127
            172 -> parts[1] in 16..31
            192 -> parts[1] == 168
            else -> false
        }
    }

    /** what the settings say, with or without the switch on, null while the address isn't host:port */
    fun configFrom(settings: Preferences, requireEnabled: Boolean = true): ProxyConfig? {
        if (requireEnabled && settings[ProxyEnabledKey] != true) return null
        val address = parseAddress(settings[ProxyUrlKey].orEmpty()) ?: return null
        return ProxyConfig(
            type = settings[ProxyTypeKey].toEnum(defaultValue = Proxy.Type.HTTP),
            address = address,
            username = settings[ProxyUsernameKey].orEmpty(),
            password = settings[ProxyPasswordKey].orEmpty(),
        )
    }

    // what the settings want; while it's resting everything goes straight out without touching them
    @Volatile
    private var wanted: ProxyConfig? = null

    @Volatile
    private var resting = false

    /** sends youtube through config, or straight out when it's null, false when nothing changed */
    fun apply(config: ProxyConfig?): Boolean {
        wanted = config
        return push()
    }

    /** true goes straight out for now, false back through the proxy */
    fun rest(on: Boolean): Boolean {
        resting = on
        return push()
    }

    @Synchronized
    private fun push(): Boolean {
        val config = wanted.takeUnless { resting }
        if (config == current) return false
        CatalogBackend.proxyAuth = config?.takeIf { it.type == Proxy.Type.HTTP && it.hasLogin }
            ?.let { Credentials.basic(it.username, it.password) }
        useSocksLogin(config)
        CatalogBackend.proxy = config?.let { Proxy(it.type, it.address) }
        current = config
        connectionPool.evictAll()
        // a guest session belongs to the address it was started from
        if (CatalogBackend.cookie == null) CatalogBackend.clearGuestSession()
        return true
    }

    /** reads "1.2.3.4:8080", "proxy.example.com:1080" or "[2001:db8::1]:3128", skipping a pasted scheme or login in front */
    fun parseAddress(text: String): InetSocketAddress? {
        val hostPort = text.trim().substringAfter("://").substringAfterLast('@').trimEnd('/')
        val port = hostPort.substringAfterLast(':', "").toIntOrNull()?.takeIf { it in 1..65535 } ?: return null
        val host = if (hostPort.startsWith("[")) {
            hostPort.substringAfter('[').substringBefore(']')
        } else {
            hostPort.substringBeforeLast(':')
        }
        if (host.isBlank()) return null
        // unresolved: the proxy's name is looked up when connecting, never here on the main thread
        return InetSocketAddress.createUnresolved(host, port)
    }

    /** the address as people write it, an ipv6 host in brackets so its port stays readable */
    fun addressLabel(address: InetSocketAddress): String =
        if (':' in address.hostString) "[${address.hostString}]:${address.port}" else "${address.hostString}:${address.port}"

    /** asks google for an empty page through config (straight out when it's null), how many ms it took or why it failed */
    suspend fun check(config: ProxyConfig?, patienceSeconds: Long = 10): Result<Long> = alone(config) {
        val client = clientThrough(config, patienceSeconds)
        val started = System.nanoTime()
        client.newCall(Request.Builder().url("https://connectivitycheck.gstatic.com/generate_204").build()).execute().use { response ->
            if (!response.isSuccessful) throw ProxyRefusedException(response.code)
        }
        TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - started)
    }

    /** the country a proxy comes out in ("US"), from cloudflare's plain trace page, null when it doesn't say */
    suspend fun countryOf(config: ProxyConfig): String? = alone(config) {
        clientThrough(config, 8).newCall(Request.Builder().url("https://www.cloudflare.com/cdn-cgi/trace").build()).execute().use { response ->
            response.body.string().lineSequence().firstOrNull { it.startsWith("loc=") }
                ?.removePrefix("loc=")?.trim()?.uppercase()?.takeIf { it.length == 2 && it.all { c -> c in 'A'..'Z' } }
        }
    }.getOrNull()

    private fun clientThrough(config: ProxyConfig?, patienceSeconds: Long): OkHttpClient = sharedClient.newBuilder()
        .apply {
            // a test says how the proxy is doing, it isn't something to rescue or count
            interceptors().remove(ProxyWatch)
            networkInterceptors().remove(ProxyMeter)
        }
        .proxy(config?.let { Proxy(it.type, it.address) } ?: Proxy.NO_PROXY)
        .proxyAuthenticator { _, response ->
            if (config == null || config.type != Proxy.Type.HTTP || !config.hasLogin || response.request.header(ProxyAuthHeader) != null) {
                null
            } else {
                response.request.newBuilder().header(ProxyAuthHeader, Credentials.basic(config.username, config.password)).build()
            }
        }
        .connectTimeout(patienceSeconds, TimeUnit.SECONDS)
        .readTimeout(patienceSeconds, TimeUnit.SECONDS)
        .callTimeout(patienceSeconds * 2, TimeUnit.SECONDS)
        .build()

    // java knows one socks login at a time, so those tests wait their turn and hand the one in use back its own
    private val socksTurn = Mutex()

    private suspend fun <T> alone(config: ProxyConfig?, work: () -> T): Result<T> = withContext(Dispatchers.IO) {
        if (config == null || config.type != Proxy.Type.SOCKS || !config.hasLogin || config == current) return@withContext runCatching(work)
        socksTurn.withLock {
            useSocksLogin(config)
            try {
                runCatching(work)
            } finally {
                useSocksLogin(current)
            }
        }
    }

    // socks has no header for a login so java asks this one global authenticator instead, strictly scoped to proxy challenges matching the configured socks host and port so credentials never leak to http 401 servers
    private fun useSocksLogin(config: ProxyConfig?) {
        val login = config?.takeIf { it.type == Proxy.Type.SOCKS && it.hasLogin }
        Authenticator.setDefault(
            login?.let { cfg ->
                val expectedHost = cfg.address.hostString
                val expectedPort = cfg.address.port
                object : Authenticator() {
                    override fun getPasswordAuthentication(): PasswordAuthentication? {
                        if (requestorType != RequestorType.PROXY) return null
                        if (requestingPort != expectedPort) return null
                        val hostMatches = requestingHost?.equals(expectedHost, ignoreCase = true) == true ||
                            requestingSite?.hostAddress?.equals(expectedHost, ignoreCase = true) == true
                        if (!hostMatches) return null
                        return PasswordAuthentication(cfg.username, cfg.password.toCharArray())
                    }
                }
            },
        )
    }
}

private const val ProxyAuthHeader = "Proxy-Authorization"

private val YouTubeHosts = listOf("youtube.com", "youtube-nocookie.com", "googlevideo.com", "youtubei.googleapis.com", "youtu.be")
private val CoverHosts = listOf("googleusercontent.com", "ytimg.com", "ggpht.com", "mzstatic.com", "scdn.co")
private val HomeNames = listOf(".localhost", ".local", ".lan", ".internal", ".home.arpa")

/** what a proxy link says: the address, and the type and login when it names them */
data class ProxyLink(val address: String, val type: Proxy.Type? = null, val username: String? = null, val password: String? = null)

/** reads what a provider hands out: "socks5://name:password@1.2.3.4:1080", "name:password@host:port" or "host:port:name:password" */
fun readProxyLink(text: String): ProxyLink? {
    val clean = text.trim().trimEnd('/')
    val parts = clean.split(':')
    if ("://" !in clean && '@' !in clean && parts.size >= 4 && !clean.startsWith("[") && parts[1].toIntOrNull() in 1..65535) {
        // a password can hold a colon itself
        return ProxyLink("${parts[0]}:${parts[1]}", null, parts[2], parts.drop(3).joinToString(":"))
    }
    val address = AppProxy.parseAddress(clean)?.let(AppProxy::addressLabel) ?: return null
    val login = clean.substringAfter("://").substringBeforeLast('@', "")
    fun plain(part: String) = runCatching { java.net.URLDecoder.decode(part.replace("+", "%2B"), "UTF-8") }.getOrDefault(part)
    return ProxyLink(
        address = address,
        type = when {
            clean.startsWith("socks", ignoreCase = true) -> Proxy.Type.SOCKS
            clean.startsWith("http", ignoreCase = true) -> Proxy.Type.HTTP
            else -> null
        },
        username = login.takeIf { it.isNotEmpty() }?.let { plain(it.substringBefore(':')) },
        password = login.takeIf { it.isNotEmpty() }?.let { plain(it.substringAfter(':', "")) },
    )
}

// the proxy or youtube answered the check with an error code, 407 means the proxy wants a sign-in
class ProxyRefusedException(val code: Int) : IOException("HTTP $code")

/** sends this client through the proxy from settings, read on every request */
fun OkHttpClient.Builder.followAppProxy(): OkHttpClient.Builder =
    apply {
        // once each, even on a client made from another that already follows it
        if (ProxyWatch !in interceptors()) addInterceptor(ProxyWatch)
        if (ProxyMeter !in networkInterceptors()) addNetworkInterceptor(ProxyMeter)
    }
        .proxySelector(AppProxy.selector)
        .proxyAuthenticator { _, response ->
            val auth = CatalogBackend.proxyAuth
            // already sent once and still refused, asking again would only loop
            if (auth == null || response.request.header(ProxyAuthHeader) != null) {
                null
            } else {
                response.request.newBuilder().header(ProxyAuthHeader, auth).build()
            }
        }
        .dispatcher(AppProxy.dispatcher)
        .connectionPool(AppProxy.connectionPool)
