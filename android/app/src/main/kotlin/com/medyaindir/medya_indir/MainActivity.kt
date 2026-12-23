package com.medyaindir.medya_indir

import android.content.Intent
import android.os.Bundle
import androidx.core.content.FileProvider
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDL.UpdateChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.medyaindir.app/engine"
        private const val EVENT_CHANNEL = "com.medyaindir.app/events"
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var initialSharedText: String? = null
    @Volatile
    private var engineInitialized = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialSharedText = extractSharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractSharedText(intent)
        if (!shared.isNullOrBlank()) {
            DownloadEventBus.emit(
                mapOf(
                    "type" to "shared_text",
                    "text" to shared
                )
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    DownloadEventBus.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    DownloadEventBus.attach(null)
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "initEngine" -> {
                        scope.launch {
                            try {
                                val version = withContext(Dispatchers.IO) {
                                    ensureInitialized()
                                    YoutubeDL.getInstance().version(applicationContext) ?: "0.17.4"
                                }
                                result.success(mapOf("ok" to true, "version" to version))
                            } catch (e: Throwable) {
                                result.error("INIT_FAILED", formatError(e, "Motor başlatılamadı."), null)
                            }
                        }
                    }

                    "getEngineVersion" -> {
                        scope.launch {
                            val ver = withContext(Dispatchers.IO) {
                                try {
                                    ensureInitialized()
                                    YoutubeDL.getInstance().version(applicationContext) ?: "Bilinmiyor"
                                } catch (_: Throwable) {
                                    "Başlatılmadı"
                                }
                            }
                            result.success(ver)
                        }
                    }

                    "updateEngine" -> {
                        scope.launch {
                            try {
                                val res = withContext(Dispatchers.IO) {
                                    ensureInitialized()
                                    val status = YoutubeDL.getInstance().updateYoutubeDL(
                                        applicationContext,
                                        UpdateChannel.STABLE
                                    )
                                    val version = YoutubeDL.getInstance().version(applicationContext) ?: ""
                                    mapOf(
                                        "status" to (status?.name ?: "DONE"),
                                        "version" to version
                                    )
                                }
                                result.success(res)
                            } catch (e: Throwable) {
                                result.error("UPDATE_FAILED", formatError(e, "Güncelleme başarısız."), null)
                            }
                        }
                    }

                    "extractInfo" -> {
                        val url = call.argument<String>("url").orEmpty()
                        scope.launch {
                            try {
                                val data = withContext(Dispatchers.IO) {
                                    ensureInitialized()
                                    MediaExtractor.extract(url)
                                }
                                result.success(data)
                            } catch (e: Throwable) {
                                result.error("EXTRACT_FAILED", formatError(e, "Bağlantı analiz edilemedi."), null)
                            }
                        }
                    }

                    "startDownload" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null) {
                            result.error("INVALID_ARGS", "İndirme parametreleri geçersiz.", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                withContext(Dispatchers.IO) { ensureInitialized() }
                                val typedArgs = args.entries.associate { it.key.toString() to it.value }
                                DownloadForegroundService.startTask(applicationContext, typedArgs)
                                result.success(true)
                            } catch (e: Throwable) {
                                result.error("START_FAILED", formatError(e, "İndirme başlatılamadı."), null)
                            }
                        }
                    }

                    "cancelDownload" -> {
                        val taskId = call.argument<String>("taskId").orEmpty()
                        if (taskId.isNotBlank()) {
                            DownloadForegroundService.cancelTask(applicationContext, taskId)
                        }
                        result.success(true)
                    }

                    "getInitialSharedText" -> {
                        val text = initialSharedText
                        initialSharedText = null
                        result.success(text)
                    }

                    "openFileExternal" -> {
                        val path = call.argument<String>("path").orEmpty()
                        val mime = call.argument<String>("mimeType").orEmpty().ifBlank { "*/*" }
                        try {
                            val file = File(path)
                            if (!file.exists()) {
                                result.error("NOT_FOUND", "Dosya bulunamadı.", null)
                                return@setMethodCallHandler
                            }
                            val uri = FileProvider.getUriForFile(
                                applicationContext,
                                "${applicationContext.packageName}.fileprovider",
                                file
                            )
                            val openIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, mime)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(Intent.createChooser(openIntent, "Şununla aç"))
                            result.success(true)
                        } catch (e: Throwable) {
                            result.error("OPEN_FAILED", formatError(e, "Dosya açılamadı."), null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun formatError(e: Throwable, fallback: String): String {
        val cause = e.cause
        val msg = e.message?.takeIf { it.isNotBlank() }
        val causeMsg = cause?.message?.takeIf { it.isNotBlank() }
        return when {
            msg != null && causeMsg != null && causeMsg != msg ->
                "${e.javaClass.simpleName}: $msg ($causeMsg)"
            msg != null -> "${e.javaClass.simpleName}: $msg"
            cause != null -> "${e.javaClass.simpleName}: ${cause.javaClass.simpleName} ${causeMsg.orEmpty()}".trim()
            else -> "$fallback (${e.javaClass.simpleName})"
        }.take(350)
    }

    @Synchronized
    private fun ensureInitialized() {
        if (engineInitialized) return
        YoutubeDL.getInstance().init(applicationContext)
        FFmpeg.getInstance().init(applicationContext)
        engineInitialized = true
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent == null) return null
        return if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
            intent.getStringExtra(Intent.EXTRA_TEXT)
        } else null
    }

    override fun onDestroy() {
        super.onDestroy()
        scope.cancel()
    }
}
