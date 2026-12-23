package com.medyaindir.medya_indir

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

data class PublishedMedia(
    val path: String,
    val contentUri: String?,
    val mimeType: String,
    val sizeBytes: Long
)

object MediaStorePublisher {
    private const val FOLDER_NAME = "MedyaIndir"

    fun guessMimeType(file: File, mediaKind: String): String {
        val ext = file.extension.lowercase()
        val fromMap = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
        if (!fromMap.isNullOrBlank()) return fromMap
        return when (mediaKind) {
            "audio" -> if (ext == "mp3") "audio/mpeg" else "audio/mp4"
            "image" -> when (ext) {
                "png" -> "image/png"
                "webp" -> "image/webp"
                "gif" -> "image/gif"
                else -> "image/jpeg"
            }
            else -> if (ext == "webm") "video/webm" else "video/mp4"
        }
    }

    fun publish(
        context: Context,
        sourceFile: File,
        displayName: String,
        mediaKind: String,
        saveToGallery: Boolean
    ): PublishedMedia {
        val safeName = sanitizeFileName(displayName)
        val mimeType = guessMimeType(sourceFile, mediaKind)
        val sizeBytes = sourceFile.length()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val (collection, baseDir) = when {
                !saveToGallery -> MediaStore.Downloads.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_DOWNLOADS
                mediaKind == "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MOVIES
                mediaKind == "audio" -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MUSIC
                mediaKind == "image" -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_PICTURES
                else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_DOWNLOADS
            }

            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "$baseDir/$FOLDER_NAME")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val resolver = context.contentResolver
            val uri = resolver.insert(collection, values)
            if (uri != null) {
                try {
                    resolver.openOutputStream(uri)?.use { out ->
                        FileInputStream(sourceFile).use { input ->
                            input.copyTo(out, bufferSize = 64 * 1024)
                        }
                    }
                    values.clear()
                    values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)

                    // Keep a local playable path inside app Downloads/files dir only if query fails;
                    // otherwise resolve actual filesystem path for video_player / File preview.
                    val resolvedPath = queryRealPath(context, uri) ?: sourceFile.absolutePath
                    if (resolvedPath != sourceFile.absolutePath && File(resolvedPath).exists()) {
                        sourceFile.delete()
                    }
                    return PublishedMedia(
                        path = resolvedPath,
                        contentUri = uri.toString(),
                        mimeType = mimeType,
                        sizeBytes = sizeBytes
                    )
                } catch (_: Throwable) {
                    resolver.delete(uri, null, null)
                }
            }
        } else {
            val baseDir = when {
                !saveToGallery -> Environment.DIRECTORY_DOWNLOADS
                mediaKind == "video" -> Environment.DIRECTORY_MOVIES
                mediaKind == "audio" -> Environment.DIRECTORY_MUSIC
                mediaKind == "image" -> Environment.DIRECTORY_PICTURES
                else -> Environment.DIRECTORY_DOWNLOADS
            }
            val targetDir = File(
                Environment.getExternalStoragePublicDirectory(baseDir),
                FOLDER_NAME
            ).apply { mkdirs() }
            val targetFile = uniqueFile(targetDir, safeName)
            try {
                FileInputStream(sourceFile).use { input ->
                    FileOutputStream(targetFile).use { out ->
                        input.copyTo(out, bufferSize = 64 * 1024)
                    }
                }
                sourceFile.delete()
                MediaScannerConnection.scanFile(
                    context,
                    arrayOf(targetFile.absolutePath),
                    arrayOf(mimeType),
                    null
                )
                return PublishedMedia(
                    path = targetFile.absolutePath,
                    contentUri = null,
                    mimeType = mimeType,
                    sizeBytes = targetFile.length()
                )
            } catch (_: Throwable) {
                // Fall back to keeping sourceFile in app-scoped directory
            }
        }

        return PublishedMedia(
            path = sourceFile.absolutePath,
            contentUri = null,
            mimeType = mimeType,
            sizeBytes = sizeBytes
        )
    }

    private fun queryRealPath(context: Context, uri: android.net.Uri): String? {
        return try {
            context.contentResolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DATA),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(MediaStore.MediaColumns.DATA)
                    if (idx >= 0) cursor.getString(idx) else null
                } else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun uniqueFile(dir: File, name: String): File {
        var candidate = File(dir, name)
        if (!candidate.exists()) return candidate
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var i = 1
        while (candidate.exists()) {
            candidate = File(dir, "${stem}_$i$ext")
            i++
        }
        return candidate
    }

    fun sanitizeFileName(raw: String): String {
        val cleaned = raw
            .replace(Regex("[\\\\/:*?\"<>|\\r\\n\\t]+"), "_")
            .replace(Regex("\\s+"), " ")
            .trim(' ', '.', '_')
        return if (cleaned.isEmpty()) "medya_${System.currentTimeMillis()}" else cleaned.take(120)
    }
}
