// how much data has gone through your proxy, by day, counted on this phone (paid proxies charge by the gigabyte)

package com.mochyy.mochymusic.utils

import android.content.Context
import android.content.SharedPreferences
import com.mochyy.mochymusic.backend.CatalogBackend
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import okhttp3.Interceptor
import okhttp3.Response
import okhttp3.ResponseBody.Companion.asResponseBody
import okio.Buffer
import okio.ForwardingSource
import okio.buffer
import java.time.LocalDate

/** counts what arrives through the proxy; the small extras of every connection aren't in it, so a provider can say a little more */
object ProxyMeter : Interceptor {
    private const val WriteEvery = 400_000L
    private const val KeepDays = 62

    private var file: SharedPreferences? = null
    private var waiting = 0L
    private var written = 0L

    private val _month = MutableStateFlow(0L)
    /** bytes since the first of the month */
    val month: StateFlow<Long> = _month.asStateFlow()

    fun attach(context: Context) {
        file = context.applicationContext.getSharedPreferences("proxy_meter", Context.MODE_PRIVATE)
        _month.value = countMonth()
    }

    override fun intercept(chain: Interceptor.Chain): Response {
        val response = chain.proceed(chain.request())
        val way = chain.connection()?.route()?.proxy
        if (way == null || way != CatalogBackend.proxy) return response
        val body = response.body
        val counted = object : ForwardingSource(body.source()) {
            override fun read(sink: Buffer, byteCount: Long): Long =
                super.read(sink, byteCount).also { if (it > 0) add(it) }
        }
        return response.newBuilder().body(counted.buffer().asResponseBody(body.contentType(), body.contentLength())).build()
    }

    // kept in hand and written now and then: a song arrives in hundreds of little pieces
    @Synchronized
    private fun add(bytes: Long) {
        waiting += bytes
        val now = System.currentTimeMillis()
        if (waiting < WriteEvery && now - written < 5_000) return
        val store = file ?: return
        val today = LocalDate.now().toString()
        val edit = store.edit().putLong(today, store.getLong(today, 0) + waiting)
        val oldest = LocalDate.now().minusDays(KeepDays.toLong()).toString()
        store.all.keys.filter { it < oldest }.forEach(edit::remove)
        edit.apply()
        waiting = 0
        written = now
        _month.value = countMonth()
    }

    private fun countMonth(): Long {
        val month = LocalDate.now().toString().take(7)
        return file?.all.orEmpty().entries.sumOf { (day, bytes) -> if (day.startsWith(month)) bytes as? Long ?: 0L else 0L }
    }

    /** a new month may have started since the last byte */
    fun refresh() {
        _month.value = countMonth()
    }

    /** the last days, oldest first */
    fun lastDays(count: Int): List<Pair<LocalDate, Long>> {
        val today = LocalDate.now()
        return (count - 1 downTo 0).map { back -> today.minusDays(back.toLong()).let { it to (file?.getLong(it.toString(), 0L) ?: 0L) } }
    }

    @Synchronized
    fun reset() {
        waiting = 0
        file?.edit()?.clear()?.apply()
        _month.value = 0
    }
}
