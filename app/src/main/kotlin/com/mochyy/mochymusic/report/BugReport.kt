// BugReport.kt
// shake to report: what the person typed, the phone and app version, the last crash and the app's recent
// warnings, scrubbed of passwords and tokens, sent to the friends server or shared as text

package com.mochyy.mochymusic.report

import android.content.Context
import android.content.Intent
import android.os.Build
import com.mochyy.mochymusic.BuildConfig
import com.mochyy.mochymusic.constants.SmoothModeKey
import com.mochyy.mochymusic.social.Social
import com.mochyy.mochymusic.utils.CrashHandler
import com.mochyy.mochymusic.utils.OfflineMode
import com.mochyy.mochymusic.utils.dataStore
import com.mochyy.mochymusic.utils.get
import io.github.jan.supabase.postgrest.from
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import timber.log.Timber
import java.io.File

/** the app's last warnings and errors, kept in memory only, so a report can say what just went wrong */
object ReportLog : Timber.Tree() {
    private const val MaxLines = 200
    private val lines = ArrayDeque<String>()
    private val time = java.time.format.DateTimeFormatter.ofPattern("HH:mm:ss")

    // only warnings and errors: they're rare, so keeping them costs nothing
    override fun isLoggable(tag: String?, priority: Int): Boolean = priority >= android.util.Log.WARN

    override fun log(priority: Int, tag: String?, message: String, t: Throwable?) {
        val level = if (priority >= android.util.Log.ERROR) "E" else "W"
        val head = "${java.time.LocalTime.now().format(time)} $level ${tag.orEmpty()} ${message.take(400)}"
        val cause = t?.let { e -> "\n    " + e.stackTraceToString().lineSequence().take(8).joinToString("\n    ") }.orEmpty()
        synchronized(lines) {
            lines.addLast(head + cause)
            while (lines.size > MaxLines) lines.removeFirst()
        }
    }

    fun recent(): String = synchronized(lines) { lines.joinToString("\n") }
}

@Serializable
private data class BugReportRow(
    val message: String,
    val device: String,
    @SerialName("app_version") val appVersion: String,
    val log: String?,
)

data class BugReport(val message: String, val device: String, val appVersion: String, val log: String?) {
    /** the whole thing as plain text, for sharing */
    fun asText(): String = buildString {
        appendLine("Re:Play bug report")
        appendLine()
        appendLine(message)
        appendLine()
        appendLine("Phone: $device")
        appendLine("App: $appVersion")
        if (!log.isNullOrBlank()) {
            appendLine()
            append(log)
        }
    }

    companion object {
        /** gathers the report; [withLog] adds the last crash and the recent warnings */
        fun build(context: Context, message: String, withLog: Boolean): BugReport {
            val device = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})".take(300)
            val version = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) ${BuildConfig.BUILD_TYPE}".take(80)
            val log = if (!withLog) null else buildString {
                // a crash from the last three days, the most likely reason someone is reporting
                val crash = File(context.filesDir, CrashHandler.LAST_CRASH_FILE)
                if (crash.exists() && System.currentTimeMillis() - crash.lastModified() < 3 * 86_400_000L) {
                    appendLine("--- last crash ---")
                    appendLine(runCatching { crash.readText() }.getOrDefault("").take(20_000))
                }
                // how smooth each screen ran, so "it lags" says where and how badly
                val lag = LagMeter.summary()
                if (lag.isNotBlank()) {
                    appendLine("--- smoothness ---")
                    appendLine("Smooth mode: ${if (context.dataStore.get(SmoothModeKey, false)) "on" else "off"}")
                    appendLine(lag)
                }
                val recent = ReportLog.recent()
                if (recent.isNotBlank()) {
                    appendLine("--- recent warnings ---")
                    append(recent.takeLast(36_000))
                }
            }.let { CrashHandler.sanitizeCrashLog(it) }.takeIf { it.isNotBlank() }?.take(60_000)
            return BugReport(message.trim().take(2000), device, version, log)
        }
    }
}

object BugReports {
    /** true when this build has a server to send to and you're signed in to it */
    fun canSend(): Boolean = Social.client() != null && Social.myId() != null && !OfflineMode.isOn

    /** sends it; null when it arrived, else why it didn't */
    suspend fun send(report: BugReport): String? {
        if (OfflineMode.isOn) return "Offline mode is on"
        val client = Social.client() ?: return "This build has no report server"
        if (Social.myId() == null) return "Not signed in to the friends server yet"
        return withContext(Dispatchers.IO) {
            runCatching {
                withTimeoutOrNull(15_000) {
                    client.from("bug_reports").insert(BugReportRow(report.message, report.device, report.appVersion, report.log))
                    true
                } ?: return@withContext "The server took too long"
                null
            }.getOrElse { e ->
                Timber.w(e, "Couldn't send a bug report")
                val msg = e.message.orEmpty()
                when {
                    "Too many reports" in msg -> "That's a lot of reports today, try again tomorrow"
                    "bug_reports" in msg || "does not exist" in msg || "permission denied" in msg ->
                        "The server isn't set up for reports yet (run the new lines in backend/supabase/schema.sql)"
                    else -> msg.lineSequence().firstOrNull { it.isNotBlank() }?.take(120) ?: "Couldn't reach the server"
                }
            }
        }
    }

    /** hands the report to any app as text (mail, a chat, notes) */
    fun share(context: Context, report: BugReport) {
        val intent = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_SUBJECT, "Re:Play bug report")
            .putExtra(Intent.EXTRA_TEXT, report.asText().take(90_000))
        context.startActivity(Intent.createChooser(intent, "Send bug report").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
