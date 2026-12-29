// every proxy you've saved, how each is doing, and what happens when the one in use dies

package com.mochyy.mochymusic.utils

import android.content.Context
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import com.mochyy.mochymusic.R
import com.mochyy.mochymusic.backend.CatalogBackend
import com.mochyy.mochymusic.constants.ProxyActiveKey
import com.mochyy.mochymusic.constants.ProxyCoversDirectKey
import com.mochyy.mochymusic.constants.ProxyDirectWhenDownKey
import com.mochyy.mochymusic.constants.ProxyEnabledKey
import com.mochyy.mochymusic.constants.ProxyFailoverKey
import com.mochyy.mochymusic.constants.ProxyLimitGbKey
import com.mochyy.mochymusic.constants.ProxyListKey
import com.mochyy.mochymusic.constants.ProxyOnlyBlockedKey
import com.mochyy.mochymusic.constants.ProxyPasswordKey
import com.mochyy.mochymusic.constants.ProxyStopAtLimitKey
import com.mochyy.mochymusic.constants.ProxyTypeKey
import com.mochyy.mochymusic.constants.ProxyUrlKey
import com.mochyy.mochymusic.constants.ProxyUsernameKey
import com.mochyy.mochymusic.ui.component.TopToaster
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import okhttp3.Interceptor
import okhttp3.Response
import timber.log.Timber
import java.io.IOException
import java.net.Proxy
import java.util.UUID

@Serializable
data class SavedProxy(
    val id: String = UUID.randomUUID().toString(),
    val name: String = "",
    val address: String = "",
    val socks: Boolean = false,
    val username: String = "",
    val password: String = "",
) {
    fun config(): ProxyConfig? = AppProxy.parseAddress(address)?.let {
        ProxyConfig(if (socks) Proxy.Type.SOCKS else Proxy.Type.HTTP, it, username, password)
    }

    // a log line or a crash note never carries the login
    override fun toString(): String = "SavedProxy($id)"
}

sealed interface ProxyHealth {
    data object Unknown : ProxyHealth
    data object Checking : ProxyHealth
    data class Up(val millis: Long) : ProxyHealth
    data class Down(val error: Throwable) : ProxyHealth
}

/** why everything goes straight out although the proxy is on */
enum class ProxyRest { None, Down, Limit, Waiting }

data class ProxyHubState(
    val proxies: List<SavedProxy> = emptyList(),
    val activeId: String? = null,
    val on: Boolean = false,
    val health: Map<String, ProxyHealth> = emptyMap(),
    /** the country each comes out in, "US" */
    val places: Map<String, String> = emptyMap(),
    val rest: ProxyRest = ProxyRest.None,
    val failover: Boolean = true,
    val directWhenDown: Boolean = true,
    val coversDirect: Boolean = false,
    /** straight out, except for a song that's blocked in your country */
    val onlyBlocked: Boolean = false,
    val limitGb: Int = 0,
    val stopAtLimit: Boolean = false,
) {
    val active: SavedProxy? get() = proxies.firstOrNull { it.id == activeId }
    fun healthOf(id: String?): ProxyHealth = id?.let(health::get) ?: ProxyHealth.Unknown
}

object ProxyHub {
    private val json = Json { ignoreUnknownKeys = true }
    private val list = ListSerializer(SavedProxy.serializer())

    private val _state = MutableStateFlow(ProxyHubState())
    val state: StateFlow<ProxyHubState> = _state.asStateFlow()

    private var app: Context? = null
    private var scope: CoroutineScope? = null
    private var rescue: Deferred<Boolean>? = null
    private var comeback: Job? = null

    @Volatile
    private var lastGood = 0L

    fun start(context: Context, scope: CoroutineScope) {
        if (app != null) return
        app = context.applicationContext
        this.scope = scope
        ProxyMeter.attach(context)
        scope.launch(Dispatchers.IO) { context.applicationContext.dataStore.data.collect(::read) }
        scope.launch(Dispatchers.IO) { ProxyMeter.month.collect(::metered) }
    }

    private suspend fun read(prefs: Preferences) {
        val saved = prefs[ProxyListKey]?.takeIf { it.isNotBlank() }?.let { text -> runCatching { json.decodeFromString(list, text) }.getOrNull() }.orEmpty()
        // the one proxy from before there was a list becomes the first on it
        val old = prefs[ProxyUrlKey].orEmpty()
        if (saved.isEmpty() && AppProxy.parseAddress(old) != null) {
            val first = SavedProxy(
                name = app?.getString(R.string.proxy_first_name).orEmpty(),
                address = old,
                socks = prefs[ProxyTypeKey] == Proxy.Type.SOCKS.name,
                username = prefs[ProxyUsernameKey].orEmpty(),
                password = prefs[ProxyPasswordKey].orEmpty(),
            )
            write(listOf(first), first)
            return
        }
        AppProxy.coversDirect = prefs[ProxyCoversDirectKey] ?: false
        _state.update {
            it.copy(
                proxies = saved,
                activeId = prefs[ProxyActiveKey]?.takeIf { id -> saved.any { p -> p.id == id } },
                on = prefs[ProxyEnabledKey] == true && saved.isNotEmpty(),
                failover = prefs[ProxyFailoverKey] ?: true,
                directWhenDown = prefs[ProxyDirectWhenDownKey] ?: true,
                coversDirect = AppProxy.coversDirect,
                onlyBlocked = prefs[ProxyOnlyBlockedKey] ?: false,
                limitGb = prefs[ProxyLimitGbKey] ?: 0,
                stopAtLimit = prefs[ProxyStopAtLimitKey] ?: false,
            )
        }
        if (_state.value.rest.let { it == ProxyRest.None || it == ProxyRest.Waiting }) rest(calm())
        metered(ProxyMeter.month.value)
    }

    // the song the proxy is on for while it only does blocked ones
    @Volatile
    private var lentTo: String? = null

    private fun calm(): ProxyRest = if (_state.value.onlyBlocked && lentTo == null) ProxyRest.Waiting else ProxyRest.None

    /** switches the proxy on for one blocked song, false when it isn't set up for that or has a reason to rest */
    fun lend(songId: String): Boolean {
        val now = _state.value
        if (!now.on || !now.onlyBlocked || now.active == null || now.rest != ProxyRest.Waiting) return false
        lentTo = songId
        rest(ProxyRest.None)
        return true
    }

    /** [playing] is what's on now: once it's another song everything goes straight out again */
    fun giveBack(playing: String?) {
        if (lentTo == null || lentTo == playing) return
        lentTo = null
        if (_state.value.rest == ProxyRest.None) rest(calm())
    }

    // the list and the keys the network reads always change together
    private suspend fun write(proxies: List<SavedProxy>, active: SavedProxy?, on: Boolean? = null) {
        val store = app?.dataStore ?: return
        store.edit {
            it[ProxyListKey] = json.encodeToString(list, proxies)
            it[ProxyActiveKey] = active?.id.orEmpty()
            it[ProxyUrlKey] = active?.address.orEmpty()
            it[ProxyTypeKey] = (if (active?.socks == true) Proxy.Type.SOCKS else Proxy.Type.HTTP).name
            it[ProxyUsernameKey] = active?.username.orEmpty()
            it[ProxyPasswordKey] = active?.password.orEmpty()
            if (on != null) it[ProxyEnabledKey] = on
            if (active == null) it[ProxyEnabledKey] = false
        }
        // straight away too, so whatever was waiting for a new way out finds it
        val state = _state.value
        AppProxy.apply(active?.config()?.takeIf { on ?: state.on })
    }

    // ---- your list ----

    /** adds a proxy or changes one; the first one you add is the one in use */
    suspend fun save(proxy: SavedProxy) {
        val now = _state.value
        val next = if (now.proxies.any { it.id == proxy.id }) now.proxies.map { if (it.id == proxy.id) proxy else it } else now.proxies + proxy
        val active = if (now.active == null || now.activeId == proxy.id) proxy else now.active
        _state.update { it.copy(health = it.health - proxy.id, places = it.places - proxy.id) }
        write(next, active)
        scope?.launch { check(proxy) }
    }

    suspend fun remove(id: String) {
        val now = _state.value
        val left = now.proxies.filterNot { it.id == id }
        write(left, if (now.activeId == id) left.firstOrNull() else now.active)
        _state.update { it.copy(health = it.health - id, places = it.places - id) }
    }

    /** makes this the one everything goes through */
    suspend fun use(id: String) {
        val now = _state.value
        val picked = now.proxies.firstOrNull { it.id == id } ?: return
        lastGood = 0
        if (now.rest == ProxyRest.Down) rest(calm())
        write(now.proxies, picked)
    }

    suspend fun setOn(on: Boolean) {
        val now = _state.value
        val active = now.active ?: now.proxies.firstOrNull() ?: return
        rest(calm())
        write(now.proxies, active, on)
        _state.update { it.copy(on = on, activeId = active.id) }
        metered(ProxyMeter.month.value)
        if (on) check(active)
    }

    // ---- is it alive ----

    /** tests one: how quick it is and the country it comes out in */
    suspend fun check(proxy: SavedProxy): Boolean {
        val config = proxy.config() ?: return false
        say(proxy.id, ProxyHealth.Checking)
        val answer = AppProxy.check(config, 8)
        say(proxy.id, answer.fold({ ProxyHealth.Up(it) }, { ProxyHealth.Down(it) }))
        if (answer.isFailure) return false
        if (proxy.id == _state.value.activeId) lastGood = System.currentTimeMillis()
        if (proxy.id !in _state.value.places) {
            AppProxy.countryOf(config)?.let { place -> _state.update { it.copy(places = it.places + (proxy.id to place)) } }
        }
        return true
    }

    private fun say(id: String, health: ProxyHealth) = _state.update { it.copy(health = it.health + (id to health)) }

    suspend fun checkAll() = coroutineScope { _state.value.proxies.map { async { check(it) } }.awaitAll() }

    /**
     * Something sent through the proxy failed. Finds out whether the proxy is to blame and, if it is, moves on to a backup
     * or straight out. True when the way out changed, so it's worth asking again.
     */
    suspend fun trouble(): Boolean {
        val scope = scope ?: return false
        val now = _state.value
        if (!now.on || now.rest != ProxyRest.None) return false
        // several songs and searches can fail at once; they all wait for the same answer
        val answer = synchronized(this) {
            rescue?.takeIf { it.isActive } ?: run {
                if (System.currentTimeMillis() - lastGood < 8_000) return false
                scope.async(Dispatchers.IO) { runCatching { findAnotherWay() }.getOrDefault(false) }.also { rescue = it }
            }
        }
        return answer.await()
    }

    private suspend fun findAnotherWay(): Boolean {
        val dead = _state.value.active ?: return false
        if (check(dead)) return false
        // maybe you switched it yourself while this was looking
        val now = _state.value
        if (!now.on || now.activeId != dead.id) return true
        val backup = if (now.failover) quickest(dead.id) else null
        if (backup != null) {
            use(backup.id)
            lastGood = System.currentTimeMillis()
            Timber.i("Proxy: the one in use stopped answering, a backup took over")
            toast(R.string.proxy_toast_switched, backup.name)
            return true
        }
        // no internet at all isn't the proxy's fault, and where google is blocked straight out is no way either. asked only now:
        // on a network like that a backup is exactly what helps
        if (!now.directWhenDown || AppProxy.check(null, 5).isFailure) return false
        rest(ProxyRest.Down)
        Timber.i("Proxy: none answers, going straight out for now")
        toast(R.string.proxy_toast_direct)
        waitForComeback()
        return true
    }

    private suspend fun quickest(besides: String): SavedProxy? = coroutineScope {
        _state.value.proxies.filter { it.id != besides }
            .map { async { it.takeIf { p -> check(p) } } }.awaitAll().filterNotNull()
            .minByOrNull { (_state.value.health[it.id] as? ProxyHealth.Up)?.millis ?: Long.MAX_VALUE }
    }

    // while it goes straight out: asks every minute whether one is back
    private fun waitForComeback() {
        comeback?.cancel()
        comeback = scope?.launch(Dispatchers.IO) {
            while (isActive) {
                delay(60_000)
                val now = _state.value
                val mine = now.active
                if (!now.on || now.rest != ProxyRest.Down || mine == null) return@launch
                val back = mine.takeIf { check(it) } ?: if (now.failover) quickest(mine.id) else null
                if (back == null || _state.value.rest != ProxyRest.Down) continue
                lastGood = System.currentTimeMillis()
                rest(calm(), keepWaiting = true)
                if (back.id != mine.id) write(_state.value.proxies, back)
                toast(R.string.proxy_toast_back, back.name)
                return@launch
            }
        }
    }

    private fun rest(why: ProxyRest, keepWaiting: Boolean = false) {
        _state.update { it.copy(rest = why) }
        AppProxy.rest(why != ProxyRest.None)
        if (why != ProxyRest.Down && !keepWaiting) comeback?.cancel()
    }

    private fun toast(text: Int, vararg with: Any) {
        app?.let { TopToaster.show(it.getString(text, *with), iconRes = R.drawable.wifi_proxy) }
    }

    // ---- data ----

    // new numbers on the meter: warns at 80% and at the limit, once a month each, and rests the proxy if you asked for that
    private fun metered(bytes: Long) {
        val context = app ?: return
        val now = _state.value
        val limit = now.limitGb * 1_000_000_000.0
        val used = if (limit > 0) bytes / limit else 0.0
        if (now.rest == ProxyRest.Limit && (used < 1 || !now.stopAtLimit)) rest(calm())
        if (!now.on || used < 0.8) return
        if (used >= 1 && now.stopAtLimit && now.rest != ProxyRest.Limit) rest(ProxyRest.Limit)
        val notes = context.getSharedPreferences("proxy_notes", Context.MODE_PRIVATE)
        val mark = "${java.time.LocalDate.now().toString().take(7)}-${now.limitGb}-${if (used >= 1) 100 else 80}"
        if (notes.getString("warned", null) == mark) return
        notes.edit().putString("warned", mark).apply()
        toast(if (used >= 1) R.string.proxy_toast_used_up else R.string.proxy_toast_nearly)
    }

    fun resetMeter() {
        app?.getSharedPreferences("proxy_notes", Context.MODE_PRIVATE)?.edit()?.clear()?.apply()
        ProxyMeter.reset()
    }
}

/** a request the proxy lost gets a second try once there's another way out */
object ProxyWatch : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response {
        val way = CatalogBackend.proxy
        return try {
            chain.proceed(chain.request())
        } catch (e: IOException) {
            val mine = way != null && !chain.call().isCanceled() && chain.request().body?.isOneShot() != true &&
                !AppProxy.isAtHome(chain.request().url.host)
            // another request may have found the new way out while this one was still failing on the old
            val moved = mine && (CatalogBackend.proxy != way || runBlocking { ProxyHub.trouble() })
            if (!moved || chain.call().isCanceled()) throw e
            chain.proceed(chain.request())
        }
    }
}
