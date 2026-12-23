package com.medyaindir.medya_indir

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

class DownloadForegroundService : Service() {
    companion object {
        const val CHANNEL_PROGRESS = "medya_indir_progress"
        const val CHANNEL_COMPLETE = "medya_indir_complete"
        const val ACTION_START = "com.medyaindir.medya_indir.ACTION_START_DOWNLOAD"
        const val ACTION_CANCEL = "com.medyaindir.medya_indir.ACTION_CANCEL_DOWNLOAD"
        const val EXTRA_TASK_ID = "taskId"
        const val EXTRA_URL = "url"
        const val EXTRA_DIRECT_URL = "directUrl"
        const val EXTRA_TITLE = "title"
        const val EXTRA_MEDIA_KIND = "mediaKind"
        const val EXTRA_FORMAT_ID = "formatId"
        const val EXTRA_TARGET_EXT = "targetExt"
        const val EXTRA_REQUIRES_MERGE = "requiresMerge"
        const val EXTRA_AUDIO_BITRATE = "audioBitrate"
        const val EXTRA_IS_DIRECT = "isDirect"
        const val EXTRA_SAVE_TO_GALLERY = "saveToGallery"
        const val EXTRA_PREFER_MP4 = "preferMp4"
        const val EXTRA_QUALITY_LABEL = "qualityLabel"

        private const val SUMMARY_NOTIFICATION_ID = 1001
        private val activeJobs = ConcurrentHashMap<String, Job>()
        private val canceledIds = ConcurrentHashMap.newKeySet<String>()

        fun startTask(context: Context, args: Map<String, Any?>) {
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_TASK_ID, args["taskId"] as? String ?: "")
                putExtra(EXTRA_URL, args["url"] as? String ?: "")
                putExtra(EXTRA_DIRECT_URL, args["directUrl"] as? String ?: "")
                putExtra(EXTRA_TITLE, args["title"] as? String ?: "Medya")
                putExtra(EXTRA_MEDIA_KIND, args["mediaKind"] as? String ?: "video")
                putExtra(EXTRA_FORMAT_ID, args["formatId"] as? String ?: "best")
                putExtra(EXTRA_TARGET_EXT, args["targetExt"] as? String ?: "mp4")
                putExtra(EXTRA_REQUIRES_MERGE, args["requiresMerge"] as? Boolean ?: false)
                putExtra(EXTRA_AUDIO_BITRATE, (args["audioBitrate"] as? Number)?.toInt() ?: 0)
                putExtra(EXTRA_IS_DIRECT, args["isDirect"] as? Boolean ?: false)
                putExtra(EXTRA_SAVE_TO_GALLERY, args["saveToGallery"] as? Boolean ?: true)
                putExtra(EXTRA_PREFER_MP4, args["preferMp4"] as? Boolean ?: true)
                putExtra(EXTRA_QUALITY_LABEL, args["qualityLabel"] as? String ?: "")
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun cancelTask(context: Context, taskId: String) {
            canceledIds.add(taskId)
            try {
                YoutubeDL.getInstance().destroyProcessById(taskId)
            } catch (_: Throwable) {
            }
            activeJobs[taskId]?.cancel()
            DownloadEventBus.emit(
                mapOf(
                    "type" to "download_progress",
                    "taskId" to taskId,
                    "status" to "canceled",
                    "progress" to 0.0,
                    "etaSeconds" to -1,
                    "speedText" to "İptal edildi"
                )
            )
            val intent = Intent(context, DownloadForegroundService::class.java).apply {
                action = ACTION_CANCEL
                putExtra(EXTRA_TASK_ID, taskId)
            }
            context.startService(intent)
        }
    }

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private lateinit var notifManager: NotificationManager

    override fun onCreate() {
        super.onCreate()
        notifManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        ensureChannels()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
                if (taskId.isBlank()) return START_NOT_STICKY
                val title = intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { "Medya" }
                promoteToForeground(title, "Hazırlanıyor...", 0, true, taskId)
                launchDownload(intent, taskId, title)
            }
            ACTION_CANCEL -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
                if (taskId.isNotBlank()) {
                    notifManager.cancel(notificationIdFor(taskId))
                }
                maybeStopService()
            }
        }
        return START_NOT_STICKY
    }

    private fun launchDownload(intent: Intent, taskId: String, title: String) {
        canceledIds.remove(taskId)
        val url = intent.getStringExtra(EXTRA_URL).orEmpty()
        val directUrl = intent.getStringExtra(EXTRA_DIRECT_URL).orEmpty()
        val mediaKind = intent.getStringExtra(EXTRA_MEDIA_KIND).orEmpty().ifBlank { "video" }
        val formatId = intent.getStringExtra(EXTRA_FORMAT_ID).orEmpty().ifBlank { "best" }
        val targetExt = intent.getStringExtra(EXTRA_TARGET_EXT).orEmpty().ifBlank {
            when (mediaKind) {
                "audio" -> "mp3"
                "image" -> "jpg"
                else -> "mp4"
            }
        }
        val requiresMerge = intent.getBooleanExtra(EXTRA_REQUIRES_MERGE, false)
        val audioBitrate = intent.getIntExtra(EXTRA_AUDIO_BITRATE, 0)
        val isDirect = intent.getBooleanExtra(EXTRA_IS_DIRECT, false)
        val saveToGallery = intent.getBooleanExtra(EXTRA_SAVE_TO_GALLERY, true)
        val preferMp4 = intent.getBooleanExtra(EXTRA_PREFER_MP4, true)
        val qualityLabel = intent.getStringExtra(EXTRA_QUALITY_LABEL).orEmpty()

        val job = serviceScope.launch {
            val workDir = File(getExternalFilesDir(null) ?: filesDir, "work/$taskId").apply { mkdirs() }
            val notifId = notificationIdFor(taskId)
            try {
                emitProgress(taskId, "downloading", 0.0, -1, "Başlatılıyor...")
                updateProgressNotification(notifId, taskId, title, "İndirme başlatılıyor...", 0, true)

                val downloadedFile = if (isDirect || mediaKind == "image") {
                    val fetchUrl = directUrl.ifBlank { url }
                    downloadDirectHttp(fetchUrl, workDir, title, targetExt, taskId, notifId)
                } else {
                    downloadWithYtDlp(
                        url = url,
                        workDir = workDir,
                        title = title,
                        mediaKind = mediaKind,
                        formatId = formatId,
                        targetExt = targetExt,
                        requiresMerge = requiresMerge,
                        audioBitrate = audioBitrate,
                        preferMp4 = preferMp4,
                        taskId = taskId,
                        notifId = notifId
                    )
                }

                if (canceledIds.contains(taskId)) {
                    throw CancellationException("İndirme iptal edildi.")
                }

                if (downloadedFile == null || !downloadedFile.exists() || downloadedFile.length() == 0L) {
                    throw IllegalStateException("İndirilen dosya oluşturulamadı.")
                }

                val safeTitle = MediaStorePublisher.sanitizeFileName(title)
                val finalExt = downloadedFile.extension.ifBlank { targetExt }
                val suffix = if (qualityLabel.isNotBlank() && mediaKind != "image") {
                    " [${MediaStorePublisher.sanitizeFileName(qualityLabel).take(20)}]"
                } else ""
                val displayName = "$safeTitle$suffix.$finalExt"

                val published = MediaStorePublisher.publish(
                    context = applicationContext,
                    sourceFile = downloadedFile,
                    displayName = displayName,
                    mediaKind = mediaKind,
                    saveToGallery = saveToGallery
                )

                notifManager.cancel(notifId)
                showCompleteNotification(taskId, title, published.mimeType)
                DownloadEventBus.emit(
                    mapOf(
                        "type" to "download_progress",
                        "taskId" to taskId,
                        "status" to "completed",
                        "progress" to 100.0,
                        "etaSeconds" to 0,
                        "speedText" to "Tamamlandı",
                        "localPath" to published.path,
                        "contentUri" to published.contentUri,
                        "mimeType" to published.mimeType,
                        "fileSizeBytes" to published.sizeBytes
                    )
                )
            } catch (e: CancellationException) {
                notifManager.cancel(notifId)
                DownloadEventBus.emit(
                    mapOf(
                        "type" to "download_progress",
                        "taskId" to taskId,
                        "status" to "canceled",
                        "progress" to 0.0,
                        "etaSeconds" to -1,
                        "speedText" to "İptal edildi"
                    )
                )
            } catch (e: Throwable) {
                notifManager.cancel(notifId)
                if (!canceledIds.contains(taskId)) {
                    val msg = e.message?.take(300) ?: "Bilinmeyen indirme hatası."
                    showErrorNotification(taskId, title, msg)
                    DownloadEventBus.emit(
                        mapOf(
                            "type" to "download_progress",
                            "taskId" to taskId,
                            "status" to "failed",
                            "progress" to 0.0,
                            "etaSeconds" to -1,
                            "speedText" to "Hata",
                            "error" to msg
                        )
                    )
                }
            } finally {
                workDir.deleteRecursively()
                activeJobs.remove(taskId)
                canceledIds.remove(taskId)
                maybeStopService()
            }
        }
        activeJobs[taskId] = job
    }

    private fun downloadDirectHttp(
        urlString: String,
        workDir: File,
        title: String,
        preferredExt: String,
        taskId: String,
        notifId: Int
    ): File {
        var currentUrl = urlString
        var conn: HttpURLConnection? = null
        for (redirect in 0..5) {
            conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15000
                readTimeout = 30000
                instanceFollowRedirects = true
                setRequestProperty(
                    "User-Agent",
                    "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
                )
            }
            val code = conn.responseCode
            if (code in 300..399) {
                val loc = conn.getHeaderField("Location") ?: break
                currentUrl = URL(URL(currentUrl), loc).toString()
                conn.disconnect()
                continue
            }
            break
        }
        val activeConn = conn ?: throw IllegalStateException("Bağlantı kurulamadı.")
        if (activeConn.responseCode !in 200..299) {
            throw IllegalStateException("Sunucu yanıtı başarısız: HTTP ${activeConn.responseCode}")
        }

        val mime = activeConn.contentType?.substringBefore(';')?.trim()?.lowercase(Locale.ROOT).orEmpty()
        val detectedExt = when (mime) {
            "image/png" -> "png"
            "image/webp" -> "webp"
            "image/gif" -> "gif"
            "image/jpeg", "image/jpg" -> "jpg"
            "video/mp4" -> "mp4"
            "video/webm" -> "webm"
            "audio/mpeg" -> "mp3"
            "audio/mp4" -> "m4a"
            else -> preferredExt.ifBlank { "jpg" }
        }

        val safeName = MediaStorePublisher.sanitizeFileName(title)
        val outFile = File(workDir, "$safeName.$detectedExt")
        val total = activeConn.contentLengthLong
        var downloaded = 0L
        var lastEmit = 0L
        val buffer = ByteArray(32 * 1024)

        activeConn.inputStream.use { input ->
            FileOutputStream(outFile).use { output ->
                while (true) {
                    if (canceledIds.contains(taskId)) {
                        throw CancellationException("İptal edildi.")
                    }
                    val read = input.read(buffer)
                    if (read == -1) break
                    output.write(buffer, 0, read)
                    downloaded += read

                    val now = System.currentTimeMillis()
                    if (now - lastEmit > 250) {
                        lastEmit = now
                        val progress = if (total > 0) (downloaded * 100.0 / total).coerceIn(0.0, 99.0) else -1.0
                        val sizeText = formatBytes(downloaded) + (if (total > 0) " / ${formatBytes(total)}" else "")
                        emitProgress(taskId, "downloading", if (progress < 0) 0.0 else progress, -1, sizeText)
                        updateProgressNotification(
                            notifId,
                            taskId,
                            title,
                            sizeText,
                            progress.toInt().coerceAtLeast(0),
                            progress < 0
                        )
                    }
                }
            }
        }
        activeConn.disconnect()
        emitProgress(taskId, "downloading", 99.0, 0, "Galeriye kaydediliyor...")
        return outFile
    }

    private fun downloadWithYtDlp(
        url: String,
        workDir: File,
        title: String,
        mediaKind: String,
        formatId: String,
        targetExt: String,
        requiresMerge: Boolean,
        audioBitrate: Int,
        preferMp4: Boolean,
        taskId: String,
        notifId: Int
    ): File? {
        val safeTemplate = MediaStorePublisher.sanitizeFileName(title).take(80)
        val request = YoutubeDLRequest(url).apply {
            addOption("-o", "${workDir.absolutePath}/$safeTemplate.%(ext)s")
            addOption("--no-playlist")
            addOption("--no-warnings")
            addOption("--no-mtime")
            addOption("--retries", "5")
            addOption("--fragment-retries", "5")
            addOption("--socket-timeout", "20")
            addOption(
                "--user-agent",
                "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
            )

            if (mediaKind == "audio") {
                addOption("-f", formatId.ifBlank { "bestaudio/best" })
                addOption("-x")
                val fmt = if (targetExt == "m4a") "m4a" else "mp3"
                addOption("--audio-format", fmt)
                if (fmt == "mp3") {
                    val q = when (audioBitrate) {
                        320 -> "320K"
                        192 -> "192K"
                        128 -> "128K"
                        else -> "0"
                    }
                    addOption("--audio-quality", q)
                }
            } else {
                val selector = when {
                    formatId.isBlank() || formatId == "best" ->
                        if (preferMp4) "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best" else "bestvideo+bestaudio/best"
                    requiresMerge ->
                        if (preferMp4) "$formatId+bestaudio[ext=m4a]/$formatId+bestaudio/best" else "$formatId+bestaudio/best"
                    else -> "$formatId/best"
                }
                addOption("-f", selector)
                if (preferMp4 && (requiresMerge || targetExt == "mp4" || formatId == "best")) {
                    addOption("--merge-output-format", "mp4")
                }
            }
        }

        var lastEmit = 0L
        YoutubeDL.getInstance().execute(request, taskId) { progress, etaInSeconds, line ->
            val now = System.currentTimeMillis()
            if (now - lastEmit > 250 || progress >= 100f) {
                lastEmit = now
                val pct = progress.toDouble().coerceIn(0.0, 99.0)
                val speedMatch = Regex("""at\s+([^\s]+/s)""").find(line)
                val statusText = when {
                    line.contains("[Merger]", ignoreCase = true) || line.contains("[ExtractAudio]", ignoreCase = true) ->
                        "Dönüştürülüyor..."
                    speedMatch != null -> speedMatch.groupValues[1]
                    etaInSeconds > 0 -> "${etaInSeconds}s kaldı"
                    else -> "${pct.toInt()}%"
                }
                emitProgress(taskId, "downloading", pct, etaInSeconds, statusText)
                updateProgressNotification(
                    notifId,
                    taskId,
                    title,
                    if (etaInSeconds > 0) "${pct.toInt()}% • $statusText • ${etaInSeconds}s" else "${pct.toInt()}% • $statusText",
                    pct.toInt(),
                    pct <= 0.0
                )
            }
        }

        return workDir.listFiles()
            ?.filter { it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl") && !it.name.endsWith(".temp") }
            ?.maxByOrNull { it.length() }
    }

    private fun emitProgress(
        taskId: String,
        status: String,
        progress: Double,
        etaSeconds: Long,
        speedText: String
    ) {
        DownloadEventBus.emit(
            mapOf(
                "type" to "download_progress",
                "taskId" to taskId,
                "status" to status,
                "progress" to progress,
                "etaSeconds" to etaSeconds,
                "speedText" to speedText
            )
        )
    }

    private fun promoteToForeground(
        title: String,
        text: String,
        progress: Int,
        indeterminate: Boolean,
        taskId: String
    ) {
        val notification = buildProgressNotification(taskId, title, text, progress, indeterminate)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceCompat.startForeground(
                this,
                SUMMARY_NOTIFICATION_ID,
                notification,
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                } else 0
            )
        } else {
            startForeground(SUMMARY_NOTIFICATION_ID, notification)
        }
    }

    private fun updateProgressNotification(
        notifId: Int,
        taskId: String,
        title: String,
        text: String,
        progress: Int,
        indeterminate: Boolean
    ) {
        notifManager.notify(
            notifId,
            buildProgressNotification(taskId, title, text, progress, indeterminate)
        )
    }

    private fun buildProgressNotification(
        taskId: String,
        title: String,
        text: String,
        progress: Int,
        indeterminate: Boolean
    ): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val cancelIntent = Intent(this, DownloadCancelReceiver::class.java).apply {
            putExtra(EXTRA_TASK_ID, taskId)
        }
        val cancelPending = PendingIntent.getBroadcast(
            this,
            taskId.hashCode(),
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_PROGRESS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, progress, indeterminate)
            .setContentIntent(openPending)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "İptal", cancelPending)
            .build()
    }

    private fun showCompleteNotification(taskId: String, title: String, mimeType: String) {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pending = PendingIntent.getActivity(
            this,
            taskId.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, CHANNEL_COMPLETE)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("İndirme tamamlandı")
            .setContentText("$title ($mimeType)")
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
        notifManager.notify(notificationIdFor(taskId) + 50000, notification)
    }

    private fun showErrorNotification(taskId: String, title: String, error: String) {
        val notification = NotificationCompat.Builder(this, CHANNEL_COMPLETE)
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setContentTitle("İndirme başarısız: $title")
            .setContentText(error)
            .setAutoCancel(true)
            .build()
        notifManager.notify(notificationIdFor(taskId) + 60000, notification)
    }

    private fun maybeStopService() {
        if (activeJobs.isEmpty()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val progressChannel = NotificationChannel(
                CHANNEL_PROGRESS,
                "Aktif İndirmeler",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Devam eden video, ses ve görsel indirme ilerlemesi"
            }
            val completeChannel = NotificationChannel(
                CHANNEL_COMPLETE,
                "İndirme Bildirimleri",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Tamamlanan ve hatalı indirme bildirimleri"
            }
            notifManager.createNotificationChannel(progressChannel)
            notifManager.createNotificationChannel(completeChannel)
        }
    }

    private fun notificationIdFor(taskId: String): Int =
        2000 + (taskId.hashCode() and 0x7FFF)

    private fun formatBytes(bytes: Long): String {
        val mb = bytes / (1024.0 * 1024.0)
        return if (mb >= 1.0) String.format(Locale.US, "%.1f MB", mb)
        else String.format(Locale.US, "%.0f KB", bytes / 1024.0)
    }

    override fun onDestroy() {
        super.onDestroy()
        serviceScope.cancel()
    }
}
