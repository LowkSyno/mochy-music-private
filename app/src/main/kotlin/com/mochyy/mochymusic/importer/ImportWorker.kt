// ImportWorker.kt
// keeps the phone from closing the app in the middle of an import, and starts it again if it did

package com.mochyy.mochymusic.importer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ForegroundInfo
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.mochyy.mochymusic.R
import dagger.hilt.EntryPoint
import dagger.hilt.InstallIn
import dagger.hilt.android.EntryPointAccessors
import dagger.hilt.components.SingletonComponent
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import timber.log.Timber
import java.util.concurrent.TimeUnit

/** the import runs in [MusicImportService]; this only holds the app open beside it with a notification that shows how far it is */
class ImportWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val imports = EntryPointAccessors.fromApplication(applicationContext, ImportEntryPoint::class.java).imports()
        if (!imports.isRunning && !imports.resume()) return Result.success()
        show(imports.progress.value)
        var last = -1
        while (imports.isRunning) {
            delay(CHECK_MS)
            val progress = imports.progress.value
            if (progress.processedTracks != last) {
                last = progress.processedTracks
                show(progress)
            }
        }
        // still saved means it stopped before the end (youtube had enough, or no internet): once more in a while
        return if (PendingImport.of(applicationContext).exists) Result.retry() else Result.success()
    }

    private suspend fun show(progress: ImportProgress) {
        val notification = notification(progress)
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ForegroundInfo(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            ForegroundInfo(NOTIFICATION_ID, notification)
        }
        try {
            setForeground(info)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // android doesn't always allow it from the background; the import goes on without it
            Timber.w(e, "Import runs without its notification")
        }
    }

    private fun notification(progress: ImportProgress): Notification {
        val context = applicationContext
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, context.getString(R.string.import_running_channel), NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        return NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.mochy_notification)
            .setContentTitle(context.getString(R.string.import_running_title))
            .setContentText(context.getString(R.string.import_running_count, progress.processedTracks, progress.totalTracks))
            .setProgress(progress.totalTracks, progress.processedTracks, progress.totalTracks == 0)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .build()
    }

    @EntryPoint
    @InstallIn(SingletonComponent::class)
    interface ImportEntryPoint {
        fun imports(): MusicImportService
    }

    companion object {
        private const val WORK_NAME = "music_import"
        private const val CHANNEL = "music_import_running"
        private const val NOTIFICATION_ID = 4243
        private const val CHECK_MS = 2_000L

        fun start(context: Context) {
            val request = OneTimeWorkRequestBuilder<ImportWorker>()
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setBackoffCriteria(BackoffPolicy.LINEAR, 10, TimeUnit.MINUTES)
                .build()
            runCatching { WorkManager.getInstance(context).enqueueUniqueWork(WORK_NAME, ExistingWorkPolicy.REPLACE, request) }
                .onFailure { Timber.w(it, "Couldn't hold the app open for an import") }
        }
    }
}
