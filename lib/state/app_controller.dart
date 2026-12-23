import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../services/media_engine_service.dart';
import '../services/storage_repository.dart';

class AppController extends ChangeNotifier {
  AppController({
    required MediaEngineService engineService,
    required StorageRepository storageRepository,
  }) : _engine = engineService,
       _storage = storageRepository;

  final MediaEngineService _engine;
  final StorageRepository _storage;

  StreamSubscription<Map<String, dynamic>>? _eventSub;

  AppSettings settings = const AppSettings();
  List<DownloadRecord> downloads = [];

  bool engineReady = false;
  bool engineInitializing = true;
  bool updatingEngine = false;
  String engineVersion = 'Yükleniyor...';
  String? engineError;

  bool isAnalyzing = false;
  String? clipboardSuggestion;
  String? _dismissedClipboardUrl;

  String? pendingSharedUrl;

  int get activeCount => downloads.where((d) => d.isActive).length;

  int get totalDownloadedBytes => downloads
      .where((d) => d.status == DownloadStatus.completed)
      .fold(0, (sum, d) => sum + d.fileSizeBytes);

  Future<void> bootstrap() async {
    settings = await _storage.loadSettings();
    downloads = await _storage.loadHistory();
    notifyListeners();

    _eventSub = _engine.events.listen(_handleNativeEvent);

    // Check incoming Share Sheet URL
    try {
      final shared = await _engine.getInitialSharedText();
      final extracted = FormatUtils.extractFirstUrl(shared);
      if (extracted != null) {
        pendingSharedUrl = extracted;
        notifyListeners();
      }
    } catch (_) {
      // Non-Android / test environment
    }

    await initEngine();

    if (pendingSharedUrl == null && settings.autoClipboardDetect) {
      await checkClipboard();
    }
  }

  Future<void> initEngine() async {
    engineInitializing = true;
    engineError = null;
    notifyListeners();
    try {
      final ver = await _engine.initEngine();
      engineVersion = ver;
      engineReady = true;
    } catch (e) {
      engineError = e.toString().replaceFirst('Exception: ', '');
      engineReady = false;
    } finally {
      engineInitializing = false;
      notifyListeners();
    }
  }

  Future<String> updateEngine() async {
    updatingEngine = true;
    notifyListeners();
    try {
      final res = await _engine.updateEngine();
      if (res.version.isNotEmpty) engineVersion = res.version;
      return switch (res.status.toUpperCase()) {
        'DONE' => 'yt-dlp güncellendi: ${res.version}',
        'ALREADY_UP_TO_DATE' => 'yt-dlp zaten en güncel sürümde ($engineVersion).',
        _ => 'Güncelleme durumu: ${res.status}',
      };
    } catch (e) {
      return 'Güncelleme hatası: ${e.toString().replaceFirst('PlatformException', '')}';
    } finally {
      updatingEngine = false;
      notifyListeners();
    }
  }

  Future<void> checkClipboard() async {
    if (!settings.autoClipboardDetect) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final url = FormatUtils.extractFirstUrl(data?.text);
      if (url != null && url != _dismissedClipboardUrl && url != clipboardSuggestion) {
        clipboardSuggestion = url;
        notifyListeners();
      }
    } catch (_) {
      // Ignore clipboard access denial
    }
  }

  void dismissClipboardSuggestion() {
    _dismissedClipboardUrl = clipboardSuggestion;
    clipboardSuggestion = null;
    notifyListeners();
  }

  String? consumePendingSharedUrl() {
    final u = pendingSharedUrl;
    pendingSharedUrl = null;
    return u;
  }

  Future<ExtractedMedia> analyzeUrl(String rawInput) async {
    final url = FormatUtils.extractFirstUrl(rawInput) ?? rawInput.trim();
    if (!FormatUtils.isValidHttpUrl(url)) {
      throw const FormatException('Lütfen geçerli bir sosyal medya bağlantısı yapıştırın.');
    }
    if (clipboardSuggestion == url) {
      _dismissedClipboardUrl = url;
      clipboardSuggestion = null;
    }
    isAnalyzing = true;
    notifyListeners();
    try {
      return await _engine.extractInfo(url);
    } finally {
      isAnalyzing = false;
      notifyListeners();
    }
  }

  Future<void> _ensureNotificationPermission() async {
    try {
      if (Platform.isAndroid) {
        final status = await Permission.notification.status;
        if (status.isDenied) {
          await Permission.notification.request();
        }
      }
    } catch (_) {
      // Ignore on unsupported platforms
    }
  }

  Future<void> enqueueVideoDownload(
    ExtractedMedia media,
    VideoFormatOption format,
  ) async {
    await _ensureNotificationPermission();
    final taskId = _newTaskId();
    final isDirect = format.directUrl != null && format.directUrl!.isNotEmpty;
    final record = DownloadRecord(
      id: taskId,
      title: media.title,
      platform: media.platform,
      sourceUrl: media.sourceUrl,
      mediaKind: MediaKind.video,
      qualityLabel: format.label,
      ext: settings.preferMp4 && format.requiresMerge ? 'mp4' : format.ext,
      status: DownloadStatus.queued,
      progress: 0,
      etaSeconds: -1,
      speedText: 'Sıraya alındı',
      fileSizeBytes: format.fileSizeBytes,
      createdAt: DateTime.now(),
      thumbnail: media.thumbnail,
      directUrl: format.directUrl ?? '',
      formatId: format.formatId,
      requiresMerge: format.requiresMerge,
      isDirect: isDirect,
    );
    await _startRecord(record);
  }

  Future<void> enqueueAudioDownload(
    ExtractedMedia media,
    AudioFormatOption format,
  ) async {
    await _ensureNotificationPermission();
    final taskId = _newTaskId();
    final record = DownloadRecord(
      id: taskId,
      title: media.title,
      platform: media.platform,
      sourceUrl: media.sourceUrl,
      mediaKind: MediaKind.audio,
      qualityLabel: format.label,
      ext: format.targetFormat,
      status: DownloadStatus.queued,
      progress: 0,
      etaSeconds: -1,
      speedText: 'Sıraya alındı',
      fileSizeBytes: format.fileSizeBytes,
      createdAt: DateTime.now(),
      thumbnail: media.thumbnail,
      formatId: format.formatId,
      audioBitrate: format.bitrateKbps,
      isDirect: false,
    );
    await _startRecord(record);
  }

  Future<void> enqueueGalleryDownloads(
    ExtractedMedia media,
    List<MediaGalleryItem> items,
  ) async {
    if (items.isEmpty) return;
    await _ensureNotificationPermission();
    for (final item in items) {
      final taskId = _newTaskId();
      final isVideo = item.isVideo;
      final useYtDlp = isVideo && item.isYtDlpItem;
      final record = DownloadRecord(
        id: taskId,
        title: item.title.isNotEmpty ? item.title : media.title,
        platform: media.platform,
        sourceUrl: item.url.isNotEmpty ? item.url : media.sourceUrl,
        mediaKind: isVideo ? MediaKind.video : MediaKind.image,
        qualityLabel: item.width > 0 && item.height > 0
            ? '${item.width}x${item.height}'
            : (isVideo ? 'En İyi Video' : 'Orijinal Görsel'),
        ext: item.ext.isNotEmpty ? item.ext : (isVideo ? 'mp4' : 'jpg'),
        status: DownloadStatus.queued,
        progress: 0,
        etaSeconds: -1,
        speedText: 'Sıraya alındı',
        fileSizeBytes: item.fileSizeBytes,
        createdAt: DateTime.now(),
        thumbnail: item.thumbnail.isNotEmpty ? item.thumbnail : media.thumbnail,
        directUrl: item.directUrl,
        formatId: useYtDlp ? 'best' : 'direct',
        requiresMerge: false,
        isDirect: !useYtDlp,
      );
      await _startRecord(record);
    }
  }

  Future<void> retryDownload(DownloadRecord record) async {
    await _ensureNotificationPermission();
    final updated = record.copyWith(
      status: DownloadStatus.queued,
      progress: 0,
      etaSeconds: -1,
      speedText: 'Yeniden başlatılıyor...',
      error: null,
    );
    final idx = downloads.indexWhere((d) => d.id == record.id);
    if (idx >= 0) {
      downloads[idx] = updated;
    } else {
      downloads.insert(0, updated);
    }
    notifyListeners();
    await _storage.saveHistory(downloads);
    await _invokeStart(updated);
  }

  Future<void> cancelDownload(String taskId) async {
    try {
      await _engine.cancelDownload(taskId);
    } catch (_) {
      // ignore
    }
    _updateRecord(
      taskId,
      (r) => r.copyWith(
        status: DownloadStatus.canceled,
        speedText: 'İptal edildi',
      ),
    );
  }

  Future<void> deleteRecord(
    DownloadRecord record, {
    bool deleteFile = false,
  }) async {
    if (record.isActive) {
      await cancelDownload(record.id);
    }
    if (deleteFile && record.localPath != null && record.localPath!.isNotEmpty) {
      try {
        final f = File(record.localPath!);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {
        // File might be scoped-storage managed
      }
    }
    downloads.removeWhere((d) => d.id == record.id);
    notifyListeners();
    await _storage.saveHistory(downloads);
  }

  Future<void> clearHistory() async {
    downloads.removeWhere((d) => !d.isActive);
    notifyListeners();
    await _storage.saveHistory(downloads);
  }

  Future<void> updateSettings(AppSettings next) async {
    settings = next;
    notifyListeners();
    await _storage.saveSettings(next);
  }

  Future<void> openExternal(DownloadRecord record) async {
    final path = record.localPath;
    if (path == null || path.isEmpty) return;
    final mime = record.mimeType ??
        switch (record.mediaKind) {
          MediaKind.video => 'video/*',
          MediaKind.audio => 'audio/*',
          MediaKind.image => 'image/*',
          MediaKind.carousel => '*/*',
        };
    await _engine.openFileExternal(path, mime);
  }

  Future<void> _startRecord(DownloadRecord record) async {
    downloads.insert(0, record);
    notifyListeners();
    await _storage.saveHistory(downloads);
    await _invokeStart(record);
  }

  Future<void> _invokeStart(DownloadRecord record) async {
    try {
      await _engine.startDownload(
        DownloadTaskRequest(
          taskId: record.id,
          url: record.sourceUrl,
          directUrl: record.directUrl,
          title: record.title,
          mediaKind: record.mediaKind,
          formatId: record.formatId,
          targetExt: record.ext,
          requiresMerge: record.requiresMerge,
          audioBitrate: record.audioBitrate,
          isDirect: record.isDirect,
          saveToGallery: settings.saveToGallery,
          preferMp4: settings.preferMp4,
          qualityLabel: record.qualityLabel,
        ),
      );
    } catch (e) {
      _updateRecord(
        record.id,
        (r) => r.copyWith(
          status: DownloadStatus.failed,
          speedText: 'Başlatılamadı',
          error: e.toString(),
        ),
      );
    }
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    if (type == 'shared_text') {
      final url = FormatUtils.extractFirstUrl(event['text']?.toString());
      if (url != null) {
        pendingSharedUrl = url;
        notifyListeners();
      }
      return;
    }

    if (type == 'download_progress') {
      final taskId = event['taskId']?.toString();
      if (taskId == null || taskId.isEmpty) return;
      final statusStr = event['status']?.toString() ?? 'downloading';
      final status = switch (statusStr) {
        'completed' => DownloadStatus.completed,
        'failed' => DownloadStatus.failed,
        'canceled' => DownloadStatus.canceled,
        'queued' => DownloadStatus.queued,
        _ => DownloadStatus.downloading,
      };
      final progress = (event['progress'] as num?)?.toDouble() ?? 0.0;
      final eta = (event['etaSeconds'] as num?)?.toInt() ?? -1;
      final speedText = (event['speedText'] ?? '').toString();
      final localPath = event['localPath']?.toString();
      final contentUri = event['contentUri']?.toString();
      final mimeType = event['mimeType']?.toString();
      final fileSizeBytes = (event['fileSizeBytes'] as num?)?.toInt();
      final error = event['error']?.toString();

      _updateRecord(
        taskId,
        (r) => r.copyWith(
          status: status,
          progress: status == DownloadStatus.completed ? 100.0 : progress,
          etaSeconds: eta,
          speedText: speedText.isNotEmpty ? speedText : r.speedText,
          localPath: localPath ?? r.localPath,
          contentUri: contentUri ?? r.contentUri,
          mimeType: mimeType ?? r.mimeType,
          fileSizeBytes: (fileSizeBytes != null && fileSizeBytes > 0)
              ? fileSizeBytes
              : r.fileSizeBytes,
          error: error,
        ),
        persist: status != DownloadStatus.downloading,
      );
    }
  }

  void _updateRecord(
    String taskId,
    DownloadRecord Function(DownloadRecord) updater, {
    bool persist = true,
  }) {
    final idx = downloads.indexWhere((d) => d.id == taskId);
    if (idx < 0) return;
    downloads[idx] = updater(downloads[idx]);
    notifyListeners();
    if (persist) {
      unawaited(_storage.saveHistory(downloads));
    }
  }

  String _newTaskId() =>
      'dl_${DateTime.now().microsecondsSinceEpoch}_${downloads.length}';

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}
