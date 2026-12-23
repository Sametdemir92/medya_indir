package com.medyaindir.medya_indir

import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.regex.Pattern

object MediaExtractor {
    private const val DESKTOP_UA =
        "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"

    private val IMAGE_EXTENSIONS = setOf("jpg", "jpeg", "png", "webp", "gif", "bmp", "avif")

    fun extract(rawUrl: String): Map<String, Any?> {
        val url = rawUrl.trim()
        require(url.startsWith("http://") || url.startsWith("https://")) {
            "Geçerli bir http/https bağlantısı giriniz."
        }

        // Fast path: direct image URL
        if (isDirectImageUrl(url)) {
            return buildDirectImageResult(url)
        }

        // Fast path: Reddit gallery / post JSON for reliable multi-image carousels
        if (url.contains("reddit.com/", ignoreCase = true) && !url.contains("v.redd.it")) {
            val redditResult = tryExtractRedditJson(url)
            if (redditResult != null) return redditResult
        }

        // Primary path: yt-dlp --dump-single-json
        var ytdlpError: String? = null
        try {
            val json = runYtDlpDumpJson(url)
            if (json != null) {
                val parsed = parseYtDlpJson(json, url)
                if (parsed != null) return parsed
            }
        } catch (e: Throwable) {
            ytdlpError = e.message?.take(400)
        }

        // Fallback path: OpenGraph / Twitter Card / JSON-LD image & video carousel scraper
        val fallback = tryExtractFromHtml(url)
        if (fallback != null) return fallback

        val detail = if (!ytdlpError.isNullOrBlank()) {
            " ($ytdlpError)"
        } else {
            ""
        }
        throw IllegalStateException(
            "Bu bağlantıdan indirilebilir video veya görsel bulunamadı. Bağlantının herkese açık olduğundan emin olun.$detail"
        )
    }

    private fun runYtDlpDumpJson(url: String): JSONObject? {
        val request = YoutubeDLRequest(url).apply {
            addOption("--dump-single-json")
            addOption("--no-warnings")
            addOption("--no-call-home")
            addOption("--socket-timeout", "15")
            addOption("--extractor-retries", "2")
            addOption("--playlist-end", "30")
            addOption("--user-agent", DESKTOP_UA)
        }
        val response = YoutubeDL.getInstance().execute(request)
        val out = response.out.trim()
        if (out.isEmpty()) return null
        val jsonStart = out.indexOf('{')
        if (jsonStart < 0) return null
        return JSONObject(out.substring(jsonStart))
    }

    private fun parseYtDlpJson(json: JSONObject, sourceUrl: String): Map<String, Any?>? {
        val entries = json.optJSONArray("entries")
        if (entries != null && entries.length() > 0) {
            val items = mutableListOf<Map<String, Any?>>()
            for (i in 0 until entries.length()) {
                val entry = entries.optJSONObject(i) ?: continue
                val entryMap = parseSingleEntry(entry, sourceUrl, i)
                if (entryMap != null) items.add(entryMap)
            }
            if (items.size == 1) {
                return items.first() + mapOf(
                    "sourceUrl" to sourceUrl,
                    "isCarousel" to false,
                    "platform" to detectPlatform(sourceUrl, json.optString("extractor_key"))
                )
            }
            if (items.size > 1) {
                val title = json.optString("title").ifBlank { "Medya Galerisi (${items.size})" }
                val uploader = json.optString("uploader").ifBlank { json.optString("channel") }
                val thumb = json.optString("thumbnail")
                    .ifBlank { items.firstOrNull()?.get("thumbnail") as? String ?: "" }
                return mapOf(
                    "id" to json.optString("id").ifBlank { sourceUrl.hashCode().toString() },
                    "title" to title,
                    "uploader" to uploader,
                    "durationSeconds" to 0,
                    "thumbnail" to thumb,
                    "sourceUrl" to sourceUrl,
                    "platform" to detectPlatform(sourceUrl, json.optString("extractor_key")),
                    "mediaType" to "carousel",
                    "isCarousel" to true,
                    "videoFormats" to emptyList<Map<String, Any?>>(),
                    "audioFormats" to emptyList<Map<String, Any?>>(),
                    "images" to items.map { entry ->
                        val isVideo = (entry["mediaType"] == "video")
                        val bestUrl = entry["directUrl"] as? String
                            ?: entry["thumbnail"] as? String
                            ?: entry["sourceUrl"] as? String
                            ?: sourceUrl
                        mapOf(
                            "id" to (entry["id"] ?: ""),
                            "title" to (entry["title"] ?: title),
                            "url" to (entry["sourceUrl"] ?: bestUrl),
                            "directUrl" to bestUrl,
                            "thumbnail" to (entry["thumbnail"] ?: ""),
                            "width" to (entry["width"] ?: 0),
                            "height" to (entry["height"] ?: 0),
                            "ext" to (entry["ext"] ?: if (isVideo) "mp4" else "jpg"),
                            "mediaType" to (entry["mediaType"] ?: "video"),
                            "fileSizeBytes" to (entry["fileSizeBytes"] ?: 0L),
                            "isYtDlpItem" to (entry["isYtDlpItem"] ?: true)
                        )
                    }
                )
            }
        }
        return parseSingleEntry(json, sourceUrl, 0)
    }

    private fun parseSingleEntry(json: JSONObject, sourceUrl: String, index: Int): Map<String, Any?>? {
        val title = json.optString("title")
            .ifBlank { json.optString("fulltitle") }
            .ifBlank { "Medya ${index + 1}" }
        val uploader = json.optString("uploader")
            .ifBlank { json.optString("channel") }
            .ifBlank { json.optString("creator") }
        val duration = json.optDouble("duration", 0.0).toInt().coerceAtLeast(0)
        val thumb = pickBestThumbnail(json)
        val extractorKey = json.optString("extractor_key")
        val entryUrl = json.optString("webpage_url").ifBlank { json.optString("url") }.ifBlank { sourceUrl }
        val platform = detectPlatform(entryUrl, extractorKey)
        val formats = json.optJSONArray("formats") ?: JSONArray()

        val videoFormats = mutableListOf<Map<String, Any?>>()
        val audioFormats = mutableListOf<Map<String, Any?>>()
        var bestAudioSize = 0L
        var bestAudioAbr = 0.0

        for (i in 0 until formats.length()) {
            val f = formats.optJSONObject(i) ?: continue
            val ext = f.optString("ext").lowercase(Locale.ROOT)
            val vcodec = f.optString("vcodec", "none")
            val acodec = f.optString("acodec", "none")
            val hasVideo = vcodec.isNotBlank() && vcodec != "none"
            val hasAudio = acodec.isNotBlank() && acodec != "none"
            val size = f.optLong("filesize", 0L)
                .let { if (it > 0) it else f.optLong("filesize_approx", 0L) }
            val abr = f.optDouble("abr", 0.0)
            if (hasAudio && !hasVideo) {
                if (size > bestAudioSize) bestAudioSize = size
                if (abr > bestAudioAbr) bestAudioAbr = abr
            }
        }

        if (bestAudioSize == 0L && bestAudioAbr > 0.0 && duration > 0) {
            bestAudioSize = ((bestAudioAbr * 1000.0 / 8.0) * duration).toLong()
        }

        for (i in 0 until formats.length()) {
            val f = formats.optJSONObject(i) ?: continue
            val formatId = f.optString("format_id")
            val ext = f.optString("ext").lowercase(Locale.ROOT)
            if (ext == "mhtml" || formatId.startsWith("sb")) continue

            val vcodec = f.optString("vcodec", "none")
            val acodec = f.optString("acodec", "none")
            val hasVideo = vcodec.isNotBlank() && vcodec != "none"
            val hasAudio = acodec.isNotBlank() && acodec != "none"
            val width = f.optInt("width", 0)
            val height = f.optInt("height", 0)
            val fps = f.optDouble("fps", 0.0).toInt()
            val tbr = f.optDouble("tbr", 0.0)
            val abr = f.optDouble("abr", 0.0)
            val protocol = f.optString("protocol")
            val rawSize = f.optLong("filesize", 0L)
                .let { if (it > 0) it else f.optLong("filesize_approx", 0L) }
            val estimatedSize = if (rawSize > 0L) {
                rawSize
            } else if (tbr > 0.0 && duration > 0) {
                ((tbr * 1000.0 / 8.0) * duration).toLong()
            } else {
                0L
            }

            if (hasVideo) {
                val requiresMerge = !hasAudio
                val totalEstimate = if (requiresMerge && estimatedSize > 0L) {
                    estimatedSize + bestAudioSize
                } else {
                    estimatedSize
                }
                val qualityLabel = when {
                    height >= 2160 -> "2160p 4K"
                    height >= 1440 -> "1440p 2K"
                    height >= 1080 -> "1080p Full HD"
                    height >= 720 -> "720p HD"
                    height >= 480 -> "480p SD"
                    height >= 360 -> "360p"
                    height > 0 -> "${height}p"
                    else -> f.optString("format_note").ifBlank { "En İyi Kalite" }
                }
                videoFormats.add(
                    mapOf(
                        "formatId" to formatId,
                        "label" to qualityLabel,
                        "ext" to if (ext.isBlank()) "mp4" else ext,
                        "width" to width,
                        "height" to height,
                        "fps" to fps,
                        "vcodec" to vcodec,
                        "acodec" to acodec,
                        "hasAudio" to hasAudio,
                        "requiresMerge" to requiresMerge,
                        "fileSizeBytes" to totalEstimate,
                        "tbr" to tbr,
                        "protocol" to protocol,
                        "isDirectImage" to false
                    )
                )
            } else if (hasAudio) {
                val bitrate = if (abr > 0.0) abr.toInt() else tbr.toInt()
                audioFormats.add(
                    mapOf(
                        "formatId" to formatId,
                        "label" to if (bitrate > 0) "$bitrate kbps ${ext.uppercase(Locale.ROOT)}" else ext.uppercase(Locale.ROOT),
                        "ext" to if (ext.isBlank()) "m4a" else ext,
                        "bitrateKbps" to bitrate,
                        "acodec" to acodec,
                        "fileSizeBytes" to estimatedSize,
                        "targetFormat" to (if (ext == "m4a" || ext == "mp3") ext else "m4a")
                    )
                )
            }
        }

        // Check if this single entry is actually an image (e.g. Twitter/Reddit image)
        val singleExt = json.optString("ext").lowercase(Locale.ROOT)
        val directUrl = json.optString("url")
        if (videoFormats.isEmpty() && audioFormats.isEmpty()) {
            if (singleExt in IMAGE_EXTENSIONS || isDirectImageUrl(directUrl)) {
                return mapOf(
                    "id" to json.optString("id").ifBlank { entryUrl.hashCode().toString() },
                    "title" to title,
                    "uploader" to uploader,
                    "durationSeconds" to 0,
                    "thumbnail" to (thumb.ifBlank { directUrl }),
                    "sourceUrl" to sourceUrl,
                    "directUrl" to directUrl.ifBlank { thumb },
                    "platform" to platform,
                    "mediaType" to "image",
                    "ext" to if (singleExt.isBlank()) "jpg" else singleExt,
                    "width" to json.optInt("width", 0),
                    "height" to json.optInt("height", 0),
                    "fileSizeBytes" to json.optLong("filesize", 0L),
                    "isCarousel" to false,
                    "isYtDlpItem" to false,
                    "videoFormats" to emptyList<Map<String, Any?>>(),
                    "audioFormats" to emptyList<Map<String, Any?>>(),
                    "images" to listOf(
                        mapOf(
                            "id" to json.optString("id").ifBlank { "img_0" },
                            "title" to title,
                            "url" to directUrl.ifBlank { thumb },
                            "directUrl" to directUrl.ifBlank { thumb },
                            "thumbnail" to thumb.ifBlank { directUrl },
                            "width" to json.optInt("width", 0),
                            "height" to json.optInt("height", 0),
                            "ext" to if (singleExt.isBlank()) "jpg" else singleExt,
                            "mediaType" to "image",
                            "fileSizeBytes" to json.optLong("filesize", 0L),
                            "isYtDlpItem" to false
                        )
                    )
                )
            }
            if (directUrl.isNotBlank() && directUrl.startsWith("http")) {
                videoFormats.add(
                    mapOf(
                        "formatId" to "best",
                        "label" to "En İyi Kalite",
                        "ext" to if (singleExt.isBlank()) "mp4" else singleExt,
                        "width" to json.optInt("width", 0),
                        "height" to json.optInt("height", 0),
                        "fps" to 0,
                        "vcodec" to "auto",
                        "acodec" to "auto",
                        "hasAudio" to true,
                        "requiresMerge" to false,
                        "fileSizeBytes" to json.optLong("filesize", 0L),
                        "tbr" to 0.0,
                        "protocol" to "https",
                        "isDirectImage" to false
                    )
                )
            } else {
                return null
            }
        }

        // Deduplicate video formats: keep best MP4/stream per resolution height
        val dedupedVideos = videoFormats
            .groupBy { (it["height"] as? Int ?: 0) }
            .values
            .map { group ->
                group.sortedWith(
                    compareByDescending<Map<String, Any?>> { (it["ext"] as? String) == "mp4" }
                        .thenByDescending { (it["hasAudio"] as? Boolean) == true }
                        .thenByDescending { it["fps"] as? Int ?: 0 }
                        .thenByDescending { it["tbr"] as? Double ?: 0.0 }
                ).first()
            }
            .sortedByDescending { it["height"] as? Int ?: 0 }

        // Ensure clean MP3 & M4A audio presets for Snaptube-like UX
        val curatedAudio = mutableListOf<Map<String, Any?>>()
        if (videoFormats.isNotEmpty() || audioFormats.isNotEmpty()) {
            curatedAudio.add(
                mapOf(
                    "formatId" to "bestaudio/best",
                    "label" to "MP3 • 320 kbps (Yüksek)",
                    "ext" to "mp3",
                    "bitrateKbps" to 320,
                    "acodec" to "mp3",
                    "fileSizeBytes" to estimateAudioSize(duration, 320),
                    "targetFormat" to "mp3"
                )
            )
            curatedAudio.add(
                mapOf(
                    "formatId" to "bestaudio/best",
                    "label" to "MP3 • 192 kbps (Dengeli)",
                    "ext" to "mp3",
                    "bitrateKbps" to 192,
                    "acodec" to "mp3",
                    "fileSizeBytes" to estimateAudioSize(duration, 192),
                    "targetFormat" to "mp3"
                )
            )
            curatedAudio.add(
                mapOf(
                    "formatId" to "bestaudio/best",
                    "label" to "MP3 • 128 kbps (Kompakt)",
                    "ext" to "mp3",
                    "bitrateKbps" to 128,
                    "acodec" to "mp3",
                    "fileSizeBytes" to estimateAudioSize(duration, 128),
                    "targetFormat" to "mp3"
                )
            )
            curatedAudio.add(
                mapOf(
                    "formatId" to "bestaudio[ext=m4a]/bestaudio/best",
                    "label" to "M4A • Orijinal Kalite",
                    "ext" to "m4a",
                    "bitrateKbps" to bestAudioAbr.toInt().let { if (it > 0) it else 128 },
                    "acodec" to "aac",
                    "fileSizeBytes" to if (bestAudioSize > 0) bestAudioSize else estimateAudioSize(duration, 128),
                    "targetFormat" to "m4a"
                )
            )
        }

        val images = mutableListOf<Map<String, Any?>>()
        if (thumb.isNotBlank()) {
            images.add(
                mapOf(
                    "id" to "thumb_0",
                    "title" to "$title - Kapak",
                    "url" to thumb,
                    "directUrl" to thumb,
                    "thumbnail" to thumb,
                    "width" to json.optInt("width", 0),
                    "height" to json.optInt("height", 0),
                    "ext" to guessImageExt(thumb),
                    "mediaType" to "image",
                    "fileSizeBytes" to 0L,
                    "isYtDlpItem" to false
                )
            )
        }

        return mapOf(
            "id" to json.optString("id").ifBlank { entryUrl.hashCode().toString() },
            "title" to title,
            "uploader" to uploader,
            "durationSeconds" to duration,
            "thumbnail" to thumb,
            "sourceUrl" to entryUrl,
            "directUrl" to directUrl,
            "platform" to platform,
            "mediaType" to if (dedupedVideos.isNotEmpty()) "video" else "audio",
            "ext" to if (singleExt.isBlank()) "mp4" else singleExt,
            "width" to json.optInt("width", 0),
            "height" to json.optInt("height", 0),
            "fileSizeBytes" to (dedupedVideos.firstOrNull()?.get("fileSizeBytes") ?: 0L),
            "isCarousel" to false,
            "isYtDlpItem" to true,
            "videoFormats" to dedupedVideos,
            "audioFormats" to curatedAudio,
            "images" to images
        )
    }

    private fun tryExtractRedditJson(rawUrl: String): Map<String, Any?>? {
        return try {
            val clean = rawUrl.substringBefore('?').trimEnd('/')
            val jsonUrl = if (clean.endsWith(".json")) clean else "$clean.json"
            val conn = (URL(jsonUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10000
                readTimeout = 12000
                setRequestProperty("User-Agent", "MedyaIndirAndroid/1.0")
            }
            if (conn.responseCode !in 200..299) return null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val root = JSONArray(body)
            val data = root.optJSONObject(0)
                ?.optJSONObject("data")
                ?.optJSONArray("children")
                ?.optJSONObject(0)
                ?.optJSONObject("data") ?: return null

            // Skip video posts so yt-dlp handles them with quality selection
            if (data.optBoolean("is_video", false)) return null

            val title = data.optString("title").ifBlank { "Reddit Gönderisi" }
            val author = data.optString("author")
            val images = mutableListOf<Map<String, Any?>>()

            val galleryData = data.optJSONObject("gallery_data")?.optJSONArray("items")
            val mediaMetadata = data.optJSONObject("media_metadata")
            if (galleryData != null && mediaMetadata != null) {
                for (i in 0 until galleryData.length()) {
                    val mediaId = galleryData.optJSONObject(i)?.optString("media_id") ?: continue
                    val meta = mediaMetadata.optJSONObject(mediaId) ?: continue
                    val s = meta.optJSONObject("s") ?: continue
                    val imgUrl = (s.optString("u").ifBlank { s.optString("gif") }).replace("&amp;", "&")
                    if (imgUrl.isBlank()) continue
                    images.add(
                        mapOf(
                            "id" to mediaId,
                            "title" to "$title (${i + 1})",
                            "url" to imgUrl,
                            "directUrl" to imgUrl,
                            "thumbnail" to imgUrl,
                            "width" to s.optInt("x", 0),
                            "height" to s.optInt("y", 0),
                            "ext" to guessImageExt(imgUrl),
                            "mediaType" to "image",
                            "fileSizeBytes" to 0L,
                            "isYtDlpItem" to false
                        )
                    )
                }
            } else {
                val direct = data.optString("url_overridden_by_dest").ifBlank { data.optString("url") }
                if (isDirectImageUrl(direct)) {
                    images.add(
                        mapOf(
                            "id" to data.optString("id"),
                            "title" to title,
                            "url" to direct,
                            "directUrl" to direct,
                            "thumbnail" to direct,
                            "width" to 0,
                            "height" to 0,
                            "ext" to guessImageExt(direct),
                            "mediaType" to "image",
                            "fileSizeBytes" to 0L,
                            "isYtDlpItem" to false
                        )
                    )
                }
            }

            if (images.isEmpty()) return null
            mapOf(
                "id" to data.optString("id"),
                "title" to title,
                "uploader" to author,
                "durationSeconds" to 0,
                "thumbnail" to (images.first()["thumbnail"] ?: ""),
                "sourceUrl" to rawUrl,
                "platform" to "Reddit",
                "mediaType" to if (images.size > 1) "carousel" else "image",
                "isCarousel" to (images.size > 1),
                "videoFormats" to emptyList<Map<String, Any?>>(),
                "audioFormats" to emptyList<Map<String, Any?>>(),
                "images" to images
            )
        } catch (_: Throwable) {
            null
        }
    }

    private fun tryExtractFromHtml(rawUrl: String): Map<String, Any?>? {
        return try {
            val conn = (URL(rawUrl).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10000
                readTimeout = 12000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", DESKTOP_UA)
                setRequestProperty("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
            }
            val contentType = conn.contentType?.lowercase(Locale.ROOT) ?: ""
            if (contentType.startsWith("image/")) {
                return buildDirectImageResult(conn.url.toString())
            }
            if (contentType.startsWith("video/")) {
                val finalUrl = conn.url.toString()
                return mapOf(
                    "id" to finalUrl.hashCode().toString(),
                    "title" to guessFileTitle(finalUrl),
                    "uploader" to "",
                    "durationSeconds" to 0,
                    "thumbnail" to "",
                    "sourceUrl" to finalUrl,
                    "directUrl" to finalUrl,
                    "platform" to detectPlatform(finalUrl, ""),
                    "mediaType" to "video",
                    "isCarousel" to false,
                    "isYtDlpItem" to false,
                    "videoFormats" to listOf(
                        mapOf(
                            "formatId" to "direct",
                            "label" to "Orijinal Video",
                            "ext" to "mp4",
                            "width" to 0,
                            "height" to 0,
                            "fps" to 0,
                            "vcodec" to "auto",
                            "acodec" to "auto",
                            "hasAudio" to true,
                            "requiresMerge" to false,
                            "fileSizeBytes" to conn.contentLengthLong.coerceAtLeast(0L),
                            "tbr" to 0.0,
                            "protocol" to "https",
                            "directUrl" to finalUrl
                        )
                    ),
                    "audioFormats" to emptyList<Map<String, Any?>>(),
                    "images" to emptyList<Map<String, Any?>>()
                )
            }

            val html = conn.inputStream.bufferedReader().use { it.readText().take(300_000) }
            val title = extractMeta(html, "og:title")
                ?: extractMeta(html, "twitter:title")
                ?: extractTagText(html, "title")
                ?: "Web Medyası"
            val imageUrls = linkedSetOf<String>()
            extractMetaAll(html, "og:image").forEach { imageUrls.add(unescapeHtml(it)) }
            extractMetaAll(html, "twitter:image").forEach { imageUrls.add(unescapeHtml(it)) }
            extractMetaAll(html, "og:image:secure_url").forEach { imageUrls.add(unescapeHtml(it)) }

            val videoUrl = extractMeta(html, "og:video:secure_url")
                ?: extractMeta(html, "og:video")

            val cleanImages = imageUrls.filter { it.startsWith("http") }.take(20)
            if (cleanImages.isEmpty() && videoUrl.isNullOrBlank()) return null

            val imageItems = cleanImages.mapIndexed { idx, imgUrl ->
                mapOf(
                    "id" to "og_img_$idx",
                    "title" to if (cleanImages.size > 1) "$title (${idx + 1})" else title,
                    "url" to imgUrl,
                    "directUrl" to imgUrl,
                    "thumbnail" to imgUrl,
                    "width" to 0,
                    "height" to 0,
                    "ext" to guessImageExt(imgUrl),
                    "mediaType" to "image",
                    "fileSizeBytes" to 0L,
                    "isYtDlpItem" to false
                )
            }

            val videos = mutableListOf<Map<String, Any?>>()
            if (!videoUrl.isNullOrBlank() && videoUrl.startsWith("http")) {
                videos.add(
                    mapOf(
                        "formatId" to "direct",
                        "label" to "Orijinal Video",
                        "ext" to "mp4",
                        "width" to 0,
                        "height" to 0,
                        "fps" to 0,
                        "vcodec" to "auto",
                        "acodec" to "auto",
                        "hasAudio" to true,
                        "requiresMerge" to false,
                        "fileSizeBytes" to 0L,
                        "tbr" to 0.0,
                        "protocol" to "https",
                        "directUrl" to unescapeHtml(videoUrl)
                    )
                )
            }

            mapOf(
                "id" to rawUrl.hashCode().toString(),
                "title" to unescapeHtml(title),
                "uploader" to "",
                "durationSeconds" to 0,
                "thumbnail" to (cleanImages.firstOrNull() ?: ""),
                "sourceUrl" to rawUrl,
                "platform" to detectPlatform(rawUrl, ""),
                "mediaType" to when {
                    videos.isNotEmpty() -> "video"
                    imageItems.size > 1 -> "carousel"
                    else -> "image"
                },
                "isCarousel" to (imageItems.size > 1 && videos.isEmpty()),
                "videoFormats" to videos,
                "audioFormats" to emptyList<Map<String, Any?>>(),
                "images" to imageItems
            )
        } catch (_: Throwable) {
            null
        }
    }

    private fun buildDirectImageResult(url: String): Map<String, Any?> {
        val ext = guessImageExt(url)
        val title = guessFileTitle(url)
        return mapOf(
            "id" to url.hashCode().toString(),
            "title" to title,
            "uploader" to "",
            "durationSeconds" to 0,
            "thumbnail" to url,
            "sourceUrl" to url,
            "directUrl" to url,
            "platform" to detectPlatform(url, ""),
            "mediaType" to "image",
            "isCarousel" to false,
            "isYtDlpItem" to false,
            "videoFormats" to emptyList<Map<String, Any?>>(),
            "audioFormats" to emptyList<Map<String, Any?>>(),
            "images" to listOf(
                mapOf(
                    "id" to "direct_img_0",
                    "title" to title,
                    "url" to url,
                    "directUrl" to url,
                    "thumbnail" to url,
                    "width" to 0,
                    "height" to 0,
                    "ext" to ext,
                    "mediaType" to "image",
                    "fileSizeBytes" to 0L,
                    "isYtDlpItem" to false
                )
            )
        )
    }

    private fun pickBestThumbnail(json: JSONObject): String {
        val direct = json.optString("thumbnail")
        if (direct.startsWith("http")) return direct
        val thumbs = json.optJSONArray("thumbnails") ?: return ""
        var bestUrl = ""
        var bestArea = -1
        for (i in 0 until thumbs.length()) {
            val t = thumbs.optJSONObject(i) ?: continue
            val u = t.optString("url")
            if (!u.startsWith("http")) continue
            val area = t.optInt("width", 0) * t.optInt("height", 0)
            if (area >= bestArea) {
                bestArea = area
                bestUrl = u
            }
        }
        return bestUrl
    }

    private fun estimateAudioSize(durationSec: Int, bitrateKbps: Int): Long {
        if (durationSec <= 0) return 0L
        return ((bitrateKbps * 1000.0 / 8.0) * durationSec).toLong()
    }

    private fun isDirectImageUrl(url: String): Boolean {
        val path = url.substringBefore('?').substringBefore('#').lowercase(Locale.ROOT)
        val dot = path.lastIndexOf('.')
        if (dot < 0) return false
        return path.substring(dot + 1) in IMAGE_EXTENSIONS
    }

    private fun guessImageExt(url: String): String {
        val path = url.substringBefore('?').substringBefore('#').lowercase(Locale.ROOT)
        val dot = path.lastIndexOf('.')
        if (dot >= 0) {
            val candidate = path.substring(dot + 1)
            if (candidate in IMAGE_EXTENSIONS) return if (candidate == "jpeg") "jpg" else candidate
        }
        return "jpg"
    }

    private fun guessFileTitle(url: String): String {
        val last = url.substringBefore('?').substringAfterLast('/')
        return last.substringBeforeLast('.').ifBlank { "Görsel" }
    }

    private fun detectPlatform(url: String, extractorKey: String): String {
        val lower = url.lowercase(Locale.ROOT)
        return when {
            lower.contains("youtube.com") || lower.contains("youtu.be") -> "YouTube"
            lower.contains("instagram.com") -> "Instagram"
            lower.contains("tiktok.com") -> "TikTok"
            lower.contains("twitter.com") || lower.contains("x.com") -> "X"
            lower.contains("facebook.com") || lower.contains("fb.watch") -> "Facebook"
            lower.contains("reddit.com") || lower.contains("redd.it") -> "Reddit"
            lower.contains("pinterest.") || lower.contains("pin.it") -> "Pinterest"
            lower.contains("vimeo.com") -> "Vimeo"
            lower.contains("twitch.tv") -> "Twitch"
            lower.contains("soundcloud.com") -> "SoundCloud"
            extractorKey.isNotBlank() && extractorKey != "generic" -> extractorKey
            else -> "Web"
        }
    }

    private fun extractMeta(html: String, key: String): String? =
        extractMetaAll(html, key).firstOrNull()

    private fun extractMetaAll(html: String, key: String): List<String> {
        val results = mutableListOf<String>()
        val escaped = Pattern.quote(key)
        val p1 = Pattern.compile(
            """<meta[^>]+(?:property|name)=["']$escaped["'][^>]+content=["']([^"']+)["']""",
            Pattern.CASE_INSENSITIVE
        )
        val p2 = Pattern.compile(
            """<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']$escaped["']""",
            Pattern.CASE_INSENSITIVE
        )
        listOf(p1, p2).forEach { pattern ->
            val m = pattern.matcher(html)
            while (m.find()) {
                m.group(1)?.let { results.add(it) }
            }
        }
        return results
    }

    private fun extractTagText(html: String, tag: String): String? {
        val p = Pattern.compile("""<$tag[^>]*>(.*?)</$tag>""", Pattern.CASE_INSENSITIVE or Pattern.DOTALL)
        val m = p.matcher(html)
        return if (m.find()) m.group(1)?.trim() else null
    }

    private fun unescapeHtml(raw: String): String =
        raw.replace("&amp;", "&")
            .replace("&quot;", "\"")
            .replace("&#39;", "'")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .trim()
}
