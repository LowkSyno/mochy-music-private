/*
 * Re:Play profile banners friends can see. A built-in banner is only a name; your own picture or gif goes to a private
 * folder on the friends server, one file per person, that only accepted friends can open.
 * Built on top of Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
 */
package com.mochyy.mochymusic.social

import android.content.Context
import com.mochyy.mochymusic.ui.screens.profile.ProfileBanner
import com.mochyy.mochymusic.utils.ChristmasBanner
import com.mochyy.mochymusic.utils.OfflineMode
import io.github.jan.supabase.auth.auth
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import timber.log.Timber
import java.io.File
import java.util.concurrent.TimeUnit

object Banners {
    /** the server's own limit for one file */
    private const val MaxBytes = 10L * 1024 * 1024
    private const val Folder = "friend_banners"
    private val OwnWire = Regex("""own:(\d{1,16})\.(jpg|png|gif|webp)""")
    private const val BuiltInWire = "xmas:"

    private val http by lazy { OkHttpClient.Builder().callTimeout(2, TimeUnit.MINUTES).readTimeout(30, TimeUnit.SECONDS).writeTimeout(60, TimeUnit.SECONDS).build() }
    private val fetching = Mutex()

    /** what friends are told about the banner in [path]: "xmas:SnowyNight", "own:1734000000000.gif", or null for none */
    fun wireFor(path: String?): String? {
        if (path.isNullOrBlank()) return null
        ProfileBanner.christmasOn(path)?.let { return BuiltInWire + it.name }
        return clean("own:" + File(path).name.removePrefix(ProfileBanner.Prefix))
    }

    /** [wire] when it's one this app understands, else null; it comes from another phone, so nothing else gets through */
    fun clean(wire: String?): String? = wire?.takeIf { OwnWire.matches(it) || builtIn(it) != null }

    fun builtIn(wire: String?): ChristmasBanner? {
        if (wire?.startsWith(BuiltInWire) != true) return null
        return ChristmasBanner.entries.firstOrNull { it.name == wire.removePrefix(BuiltInWire) }
    }

    fun isOwn(wire: String?): Boolean = wire != null && OwnWire.matches(wire)

    /** the name keeps the banner prefix, which is what lets a gif or webp keep moving */
    private fun cached(context: Context, person: String, wire: String): File {
        val who = person.filter { it.isLetterOrDigit() || it == '-' }.take(40)
        return File(File(context.cacheDir, Folder), "${ProfileBanner.Prefix}${who}_${wire.substringAfter(':')}")
    }

    /** a friend's banner as a file ready to show, loaded once per banner; null when there's none or it couldn't be read */
    suspend fun of(context: Context, friendId: String, wire: String?): File? = withContext(Dispatchers.IO) {
        val known = clean(wire) ?: return@withContext null
        builtIn(known)?.let { return@withContext builtInFile(context, it) }
        val file = cached(context, friendId, known)
        fetching.withLock {
            if (file.length() > 0) return@withLock file
            if (OfflineMode.isOn) return@withLock null
            val part = File(file.path + ".part")
            runCatching {
                file.parentFile?.mkdirs()
                val ask = request(context, "object/authenticated/banners/$friendId/banner?v=${known.filter { it.isDigit() }}") ?: return@withLock null
                http.newCall(ask.get().build()).execute().use { answer ->
                    if (!answer.isSuccessful) error("server said ${answer.code}")
                    val body = answer.body
                    if (body.contentLength() > MaxBytes) error("too big")
                    var total = 0L
                    part.outputStream().use { out ->
                        body.byteStream().use { input ->
                            val chunk = ByteArray(32 * 1024)
                            while (true) {
                                val read = input.read(chunk)
                                if (read < 0) break
                                total += read
                                if (total > MaxBytes) error("too big")
                                out.write(chunk, 0, read)
                            }
                        }
                    }
                }
                // the one this replaces isn't needed anymore
                val mine = file.name.substringBeforeLast('_') + "_"
                file.parentFile?.listFiles()?.filter { it.name.startsWith(mine) && it != part }?.forEach { it.delete() }
                check(part.renameTo(file)) { "couldn't keep it" }
                file
            }.onFailure {
                part.delete()
                if (it is kotlinx.coroutines.CancellationException) throw it
                Timber.w("Couldn't load a friend's banner: ${it.javaClass.simpleName} ${it.message?.take(60)}")
            }.getOrNull()
        }
    }

    // the app carries these itself, so showing one never needs the internet
    private fun builtInFile(context: Context, banner: ChristmasBanner): File? = runCatching {
        val moves = android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P
        val file = File(File(context.cacheDir, Folder), "${ProfileBanner.Prefix}builtin_${banner.name}.${if (moves) "webp" else "jpg"}")
        if (file.length() > 0) return file
        file.parentFile?.mkdirs()
        val part = File(file.path + ".part")
        context.resources.openRawResource(if (moves) banner.loop else banner.still).use { input -> part.outputStream().use { input.copyTo(it) } }
        part.renameTo(file)
        file.takeIf { it.length() > 0 }
    }.onFailure { Timber.w(it, "Couldn't open a built-in banner") }.getOrNull()

    /** sends the picture in [path] to your own spot; false when it didn't get there */
    internal suspend fun send(context: Context, path: String): Boolean = withContext(Dispatchers.IO) {
        val file = File(path)
        if (!file.exists() || file.length() !in 1..MaxBytes) return@withContext false
        val me = Social.myId() ?: return@withContext false
        val type = when (file.extension.lowercase()) {
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "png" -> "image/png"
            else -> "image/jpeg"
        }
        runCatching {
            val ask = request(context, "object/banners/$me/banner") ?: return@withContext false
            http.newCall(ask.header("x-upsert", "true").header("cache-control", "no-cache").post(file.asRequestBody(type.toMediaType())).build()).execute().use {
                if (!it.isSuccessful) Timber.w("Couldn't send your banner: server said ${it.code}")
                it.isSuccessful
            }
        }.onFailure { Timber.w("Couldn't send your banner: ${it.javaClass.simpleName}") }.getOrDefault(false)
    }

    /** takes your picture off the server */
    internal suspend fun remove(context: Context): Boolean = withContext(Dispatchers.IO) {
        val me = Social.myId() ?: return@withContext false
        runCatching {
            val ask = request(context, "object/banners/$me/banner") ?: return@withContext false
            // already gone is fine too
            http.newCall(ask.delete().build()).execute().use { it.isSuccessful || it.code == 404 || it.code == 400 }
        }.getOrDefault(false)
    }

    /** forgets the pictures of people who aren't friends anymore */
    internal fun keepOnly(context: Context, friends: Collection<String>) {
        File(context.cacheDir, Folder).listFiles()?.forEach { file ->
            val who = file.name.removePrefix(ProfileBanner.Prefix).substringBefore('_')
            if (who != "builtin" && who !in friends) file.delete()
        }
    }

    private fun request(context: Context, path: String): Request.Builder? {
        val (url, key) = Social.config(context) ?: return null
        val token = Social.client()?.auth?.currentAccessTokenOrNull() ?: return null
        return Request.Builder().url("$url/storage/v1/$path").header("apikey", key).header("Authorization", "Bearer $token")
    }
}
