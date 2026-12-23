package com.medyaindir.medya_indir

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Thread-safe bridge forwarding download progress and incoming share intents
 * from background services or Activity lifecycle callbacks into Flutter.
 */
object DownloadEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var sink: EventChannel.EventSink? = null
    private val pendingEvents = ArrayDeque<Map<String, Any?>>()

    fun attach(eventSink: EventChannel.EventSink?) {
        sink = eventSink
        if (eventSink != null) {
            synchronized(pendingEvents) {
                while (pendingEvents.isNotEmpty()) {
                    val event = pendingEvents.removeFirst()
                    mainHandler.post { sink?.success(event) }
                }
            }
        }
    }

    fun emit(event: Map<String, Any?>) {
        val currentSink = sink
        if (currentSink != null) {
            mainHandler.post {
                try {
                    currentSink.success(event)
                } catch (_: Throwable) {
                    // Ignore if sink detached concurrently
                }
            }
        } else {
            synchronized(pendingEvents) {
                if (pendingEvents.size > 100) pendingEvents.removeFirst()
                pendingEvents.addLast(event)
            }
        }
    }
}
