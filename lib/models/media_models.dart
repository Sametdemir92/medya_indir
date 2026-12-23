import 'dart:convert';

enum MediaKind { video, audio, image, carousel }

enum DownloadStatus { queued, downloading, completed, failed, canceled }

class VideoFormatOption {
  const VideoFormatOption({
    required this.formatId,
    required this.label,
    required this.ext,
    required this.width,
    required this.height,
    required this.fps,
    required this.vcodec,
    required this.acodec,
    required this.hasAudio,
    required this.requiresMerge,
    required this.fileSizeBytes,
    this.directUrl,
  });

  final String formatId;
  final String label;
  final String ext;
  final int width;
  final int height;
  final int fps;
  final String vcodec;
  final String acodec;
  final bool hasAudio;
  final bool requiresMerge;
  final int fileSizeBytes;
  final String? directUrl;

  factory VideoFormatOption.fromMap(Map<dynamic, dynamic> map) {
    return VideoFormatOption(
      formatId: (map['formatId'] ?? 'best').toString(),
      label: (map['label'] ?? 'En İyi Kalite').toString(),
      ext: (map['ext'] ?? 'mp4').toString().toLowerCase(),
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      fps: (map['fps'] as num?)?.toInt() ?? 0,
      vcodec: (map['vcodec'] ?? '').toString(),
      acodec: (map['acodec'] ?? '').toString(),
      hasAudio: map['hasAudio'] == true,
      requiresMerge: map['requiresMerge'] == true,
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      directUrl: map['directUrl']?.toString(),
    );
  }

  String get resolutionText {
    if (width > 0 && height > 0) return '${width}x$height';
    if (height > 0) return '${height}p';
    return 'Otomatik';
  }

  String get codecBadge {
    final v = vcodec.toLowerCase();
    if (v.startsWith('av01')) return 'AV1';
    if (v.startsWith('vp9') || v.startsWith('vp09')) return 'VP9';
    if (v.startsWith('hev') || v.startsWith('hvc') || v.contains('265')) {
      return 'H.265';
    }
    if (v.startsWith('avc') || v.contains('264')) return 'H.264';
    return ext.toUpperCase();
  }
}

class AudioFormatOption {
  const AudioFormatOption({
    required this.formatId,
    required this.label,
    required this.ext,
    required this.bitrateKbps,
    required this.acodec,
    required this.fileSizeBytes,
    required this.targetFormat,
  });

  final String formatId;
  final String label;
  final String ext;
  final int bitrateKbps;
  final String acodec;
  final int fileSizeBytes;
  final String targetFormat;

  factory AudioFormatOption.fromMap(Map<dynamic, dynamic> map) {
    return AudioFormatOption(
      formatId: (map['formatId'] ?? 'bestaudio/best').toString(),
      label: (map['label'] ?? 'MP3').toString(),
      ext: (map['ext'] ?? 'mp3').toString().toLowerCase(),
      bitrateKbps: (map['bitrateKbps'] as num?)?.toInt() ?? 128,
      acodec: (map['acodec'] ?? '').toString(),
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      targetFormat: (map['targetFormat'] ?? 'mp3').toString().toLowerCase(),
    );
  }
}

class MediaGalleryItem {
  const MediaGalleryItem({
    required this.id,
    required this.title,
    required this.url,
    required this.directUrl,
    required this.thumbnail,
    required this.width,
    required this.height,
    required this.ext,
    required this.mediaType,
    required this.fileSizeBytes,
    required this.isYtDlpItem,
  });

  final String id;
  final String title;
  final String url;
  final String directUrl;
  final String thumbnail;
  final int width;
  final int height;
  final String ext;
  final String mediaType;
  final int fileSizeBytes;
  final bool isYtDlpItem;

  bool get isVideo => mediaType == 'video';

  factory MediaGalleryItem.fromMap(Map<dynamic, dynamic> map) {
    return MediaGalleryItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Medya').toString(),
      url: (map['url'] ?? '').toString(),
      directUrl: (map['directUrl'] ?? map['url'] ?? '').toString(),
      thumbnail: (map['thumbnail'] ?? '').toString(),
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      ext: (map['ext'] ?? 'jpg').toString().toLowerCase(),
      mediaType: (map['mediaType'] ?? 'image').toString(),
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      isYtDlpItem: map['isYtDlpItem'] == true,
    );
  }
}

class ExtractedMedia {
  const ExtractedMedia({
    required this.id,
    required this.title,
    required this.uploader,
    required this.durationSeconds,
    required this.thumbnail,
    required this.sourceUrl,
    required this.platform,
    required this.mediaType,
    required this.isCarousel,
    required this.videoFormats,
    required this.audioFormats,
    required this.images,
    this.directUrl,
  });

  final String id;
  final String title;
  final String uploader;
  final int durationSeconds;
  final String thumbnail;
  final String sourceUrl;
  final String platform;
  final MediaKind mediaType;
  final bool isCarousel;
  final List<VideoFormatOption> videoFormats;
  final List<AudioFormatOption> audioFormats;
  final List<MediaGalleryItem> images;
  final String? directUrl;

  factory ExtractedMedia.fromMap(Map<dynamic, dynamic> map) {
    final typeStr = (map['mediaType'] ?? 'video').toString();
    final kind = switch (typeStr) {
      'audio' => MediaKind.audio,
      'image' => MediaKind.image,
      'carousel' => MediaKind.carousel,
      _ => MediaKind.video,
    };
    final videos = ((map['videoFormats'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(VideoFormatOption.fromMap)
        .toList();
    final audios = ((map['audioFormats'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(AudioFormatOption.fromMap)
        .toList();
    final imgs = ((map['images'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map(MediaGalleryItem.fromMap)
        .toList();

    return ExtractedMedia(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Medya').toString(),
      uploader: (map['uploader'] ?? '').toString(),
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      thumbnail: (map['thumbnail'] ?? '').toString(),
      sourceUrl: (map['sourceUrl'] ?? '').toString(),
      platform: (map['platform'] ?? 'Web').toString(),
      mediaType: kind,
      isCarousel: map['isCarousel'] == true,
      videoFormats: videos,
      audioFormats: audios,
      images: imgs,
      directUrl: map['directUrl']?.toString(),
    );
  }
}

class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.title,
    required this.platform,
    required this.sourceUrl,
    required this.mediaKind,
    required this.qualityLabel,
    required this.ext,
    required this.status,
    required this.progress,
    required this.etaSeconds,
    required this.speedText,
    required this.fileSizeBytes,
    required this.createdAt,
    this.thumbnail = '',
    this.directUrl = '',
    this.formatId = 'best',
    this.requiresMerge = false,
    this.audioBitrate = 0,
    this.isDirect = false,
    this.localPath,
    this.contentUri,
    this.mimeType,
    this.error,
  });

  final String id;
  final String title;
  final String platform;
  final String sourceUrl;
  final MediaKind mediaKind;
  final String qualityLabel;
  final String ext;
  final DownloadStatus status;
  final double progress;
  final int etaSeconds;
  final String speedText;
  final int fileSizeBytes;
  final DateTime createdAt;
  final String thumbnail;
  final String directUrl;
  final String formatId;
  final bool requiresMerge;
  final int audioBitrate;
  final bool isDirect;
  final String? localPath;
  final String? contentUri;
  final String? mimeType;
  final String? error;

  bool get isActive =>
      status == DownloadStatus.queued || status == DownloadStatus.downloading;

  DownloadRecord copyWith({
    DownloadStatus? status,
    double? progress,
    int? etaSeconds,
    String? speedText,
    int? fileSizeBytes,
    String? localPath,
    String? contentUri,
    String? mimeType,
    String? error,
  }) {
    return DownloadRecord(
      id: id,
      title: title,
      platform: platform,
      sourceUrl: sourceUrl,
      mediaKind: mediaKind,
      qualityLabel: qualityLabel,
      ext: ext,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      etaSeconds: etaSeconds ?? this.etaSeconds,
      speedText: speedText ?? this.speedText,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      createdAt: createdAt,
      thumbnail: thumbnail,
      directUrl: directUrl,
      formatId: formatId,
      requiresMerge: requiresMerge,
      audioBitrate: audioBitrate,
      isDirect: isDirect,
      localPath: localPath ?? this.localPath,
      contentUri: contentUri ?? this.contentUri,
      mimeType: mimeType ?? this.mimeType,
      error: error,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'platform': platform,
      'sourceUrl': sourceUrl,
      'mediaKind': mediaKind.name,
      'qualityLabel': qualityLabel,
      'ext': ext,
      'status': status.name,
      'progress': progress,
      'etaSeconds': etaSeconds,
      'speedText': speedText,
      'fileSizeBytes': fileSizeBytes,
      'createdAt': createdAt.toIso8601String(),
      'thumbnail': thumbnail,
      'directUrl': directUrl,
      'formatId': formatId,
      'requiresMerge': requiresMerge,
      'audioBitrate': audioBitrate,
      'isDirect': isDirect,
      'localPath': localPath,
      'contentUri': contentUri,
      'mimeType': mimeType,
      'error': error,
    };
  }

  factory DownloadRecord.fromJson(Map<String, dynamic> json) {
    final kind = MediaKind.values.firstWhere(
      (e) => e.name == json['mediaKind'],
      orElse: () => MediaKind.video,
    );
    final st = DownloadStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => DownloadStatus.completed,
    );
    return DownloadRecord(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Medya').toString(),
      platform: (json['platform'] ?? 'Web').toString(),
      sourceUrl: (json['sourceUrl'] ?? '').toString(),
      mediaKind: kind,
      qualityLabel: (json['qualityLabel'] ?? '').toString(),
      ext: (json['ext'] ?? 'mp4').toString(),
      status: st == DownloadStatus.downloading || st == DownloadStatus.queued
          ? DownloadStatus.failed
          : st,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      etaSeconds: (json['etaSeconds'] as num?)?.toInt() ?? -1,
      speedText: (json['speedText'] ?? '').toString(),
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
      directUrl: (json['directUrl'] ?? '').toString(),
      formatId: (json['formatId'] ?? 'best').toString(),
      requiresMerge: json['requiresMerge'] == true,
      audioBitrate: (json['audioBitrate'] as num?)?.toInt() ?? 0,
      isDirect: json['isDirect'] == true,
      localPath: json['localPath']?.toString(),
      contentUri: json['contentUri']?.toString(),
      mimeType: json['mimeType']?.toString(),
      error: json['error']?.toString(),
    );
  }

  static String encodeList(List<DownloadRecord> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<DownloadRecord> decodeList(String raw) {
    final parsed = jsonDecode(raw);
    if (parsed is! List) return [];
    return parsed
        .whereType<Map<String, dynamic>>()
        .map(DownloadRecord.fromJson)
        .toList();
  }
}

class DownloadTaskRequest {
  const DownloadTaskRequest({
    required this.taskId,
    required this.url,
    required this.title,
    required this.mediaKind,
    required this.formatId,
    required this.targetExt,
    required this.requiresMerge,
    required this.audioBitrate,
    required this.isDirect,
    required this.saveToGallery,
    required this.preferMp4,
    required this.qualityLabel,
    this.directUrl = '',
  });

  final String taskId;
  final String url;
  final String directUrl;
  final String title;
  final MediaKind mediaKind;
  final String formatId;
  final String targetExt;
  final bool requiresMerge;
  final int audioBitrate;
  final bool isDirect;
  final bool saveToGallery;
  final bool preferMp4;
  final String qualityLabel;

  Map<String, dynamic> toMap() => {
    'taskId': taskId,
    'url': url,
    'directUrl': directUrl,
    'title': title,
    'mediaKind': mediaKind.name,
    'formatId': formatId,
    'targetExt': targetExt,
    'requiresMerge': requiresMerge,
    'audioBitrate': audioBitrate,
    'isDirect': isDirect,
    'saveToGallery': saveToGallery,
    'preferMp4': preferMp4,
    'qualityLabel': qualityLabel,
  };
}
