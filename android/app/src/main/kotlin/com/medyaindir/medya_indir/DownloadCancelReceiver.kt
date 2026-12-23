package com.medyaindir.medya_indir

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class DownloadCancelReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra(DownloadForegroundService.EXTRA_TASK_ID) ?: return
        DownloadForegroundService.cancelTask(context, taskId)
    }
}
