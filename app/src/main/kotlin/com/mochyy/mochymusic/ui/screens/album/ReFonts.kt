// ReFonts.kt
// the fonts someone added from their own files (.ttf or .otf), kept in the app's folder so the ReEditor can set any
// album's title or text in them; plus the one place that turns a font key into something Compose can draw

package com.mochyy.mochymusic.ui.screens.album

import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import java.io.File

/** one font someone added: its file and the name it's shown by */
data class ReFont(val key: String, val name: String, val file: File)

object ReFonts {
    private const val Folder = "re_fonts"
    // a font file is a few hundred KB; anything far bigger isn't one
    private const val MaxFontBytes = 15L * 1024 * 1024
    private const val FilePrefix = "file:"

    private val _all = MutableStateFlow<List<ReFont>>(emptyList())
    val all: StateFlow<List<ReFont>> = _all.asStateFlow()
    private val families = HashMap<String, FontFamily>()
    @Volatile private var loaded = false

    /** loading a font from a file needs android 8; older phones keep the built-in ones */
    val supported: Boolean get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O

    fun load(context: Context) {
        if (loaded) return
        loaded = true
        refresh(context)
    }

    private fun refresh(context: Context) {
        val folder = File(context.applicationContext.filesDir, Folder)
        _all.value = folder.listFiles().orEmpty()
            .filter { it.isFile && (it.extension.equals("ttf", true) || it.extension.equals("otf", true)) }
            .sortedBy { it.nameWithoutExtension.lowercase() }
            .map { ReFont(FilePrefix + it.name, it.nameWithoutExtension.replace('_', ' '), it) }
    }

    /** copies a font from the phone's files; its name, or null when it isn't a font this phone can read */
    suspend fun add(context: Context, uri: Uri): String? = withContext(Dispatchers.IO) {
        if (!supported) return@withContext null
        runCatching {
            val app = context.applicationContext
            val shown = app.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            } ?: "Font.ttf"
            val ext = shown.substringAfterLast('.', "ttf").lowercase().takeIf { it == "ttf" || it == "otf" } ?: "ttf"
            val base = shown.substringBeforeLast('.').replace(Regex("[^A-Za-z0-9 _-]"), "").trim().ifEmpty { "Font" }.replace(' ', '_')
            val folder = File(app.filesDir, Folder).apply { mkdirs() }
            var out = File(folder, "$base.$ext")
            var n = 2
            while (out.exists()) out = File(folder, "${base}_${n++}.$ext")
            app.contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output ->
                    val copied = input.copyTo(output)
                    if (copied > MaxFontBytes) error("too big")
                }
            } ?: return@runCatching null
            // reading it once makes sure it really is a font before it shows up in the list
            android.graphics.Typeface.Builder(out).build() ?: run {
                out.delete()
                return@runCatching null
            }
            refresh(app)
            out.nameWithoutExtension.replace('_', ' ')
        }.getOrElse {
            null
        }
    }

    fun delete(context: Context, font: ReFont) {
        families.remove(font.key)
        font.file.delete()
        refresh(context)
    }

    /** the family for a font key: a built-in [TitleFont] name or one of the added files; null when it's gone */
    fun family(key: String?): FontFamily? {
        if (key.isNullOrEmpty()) return null
        if (!key.startsWith(FilePrefix)) return TitleFont.entries.firstOrNull { it.name == key }?.family
        if (!supported) return null
        families[key]?.let { return it }
        val file = _all.value.firstOrNull { it.key == key }?.file ?: return null
        return runCatching { FontFamily(Font(file)) }.getOrNull()?.also { families[key] = it }
    }

    /** the weight a key is drawn at: the built-ins have their own, an added font draws as it is */
    fun weight(key: String?): FontWeight? =
        if (key == null || key.startsWith(FilePrefix)) null else TitleFont.entries.firstOrNull { it.name == key }?.weight

    /** what a key is called in a list */
    fun label(key: String?): String = when {
        key.isNullOrEmpty() -> "App"
        key.startsWith(FilePrefix) -> _all.value.firstOrNull { it.key == key }?.name ?: "Missing font"
        else -> TitleFont.entries.firstOrNull { it.name == key }?.label ?: "App"
    }
}
