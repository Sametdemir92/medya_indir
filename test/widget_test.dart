import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medya_indir/main.dart';
import 'package:medya_indir/models/media_models.dart';
import 'package:medya_indir/services/format_utils.dart';
import 'package:medya_indir/services/media_engine_service.dart';
import 'package:medya_indir/services/storage_repository.dart';
import 'package:medya_indir/state/app_controller.dart';
import 'package:medya_indir/widgets/quality_picker_sheet.dart';

class FakeMediaEngineService implements MediaEngineService {
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final List<DownloadTaskRequest> startedTasks = [];
  final List<String> canceledTasks = [];
  ExtractedMedia? nextMedia;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  void emitEvent(Map<String, dynamic> event) => _events.add(event);

  @override
  Future<void> cancelDownload(String taskId) async {
    canceledTasks.add(taskId);
  }

  @override
  Future<ExtractedMedia> extractInfo(String url) async {
    if (nextMedia != null) return nextMedia!;
    throw StateError('No mock media configured');
  }

  @override
  Future<String> getEngineVersion() async => '2026.12.01-test';

  @override
  Future<String?> getInitialSharedText() async => null;

  @override
  Future<String> initEngine() async => '2026.12.01-test';

  @override
  Future<void> openFileExternal(String path, String mimeType) async {}

  @override
  Future<void> startDownload(DownloadTaskRequest request) async {
    startedTasks.add(request);
  }

  @override
  Future<({String status, String version})> updateEngine() async => (
    status: 'ALREADY_UP_TO_DATE',
    version: '2026.12.01-test',
  );
}

class MemoryStorageRepository extends StorageRepository {
  AppSettings _settings = const AppSettings(autoClipboardDetect: false);
  List<DownloadRecord> _history = [];

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }

  @override
  Future<List<DownloadRecord>> loadHistory() async => List.of(_history);

  @override
  Future<void> saveHistory(List<DownloadRecord> records) async {
    _history = List.of(records);
  }
}

void main() {
  group('FormatUtils', () {
    test('extracts clean URL from share text', () {
      const shareText =
          'Bu videoya bak! https://www.instagram.com/reel/ABC123/?igsh=xyz.';
      expect(
        FormatUtils.extractFirstUrl(shareText),
        'https://www.instagram.com/reel/ABC123/?igsh=xyz',
      );
    });

    test('detects platforms accurately', () {
      expect(FormatUtils.detectPlatformName('https://youtu.be/abc'), 'YouTube');
      expect(
        FormatUtils.detectPlatformName('https://www.tiktok.com/@u/video/1'),
        'TikTok',
      );
      expect(FormatUtils.detectPlatformName('https://x.com/user/status/1'), 'X');
      expect(
        FormatUtils.detectPlatformName('https://www.reddit.com/r/pics/1'),
        'Reddit',
      );
    });

    test('formats bytes, duration, and ETA', () {
      expect(FormatUtils.formatBytes(0), 'Boyut belirsiz');
      expect(FormatUtils.formatBytes(512 * 1024), '512 KB');
      expect(FormatUtils.formatBytes(15 * 1024 * 1024), '15.0 MB');
      expect(FormatUtils.formatDuration(125), '02:05');
      expect(FormatUtils.formatDuration(3665), '1:01:05');
      expect(FormatUtils.formatEta(45), '45sn kaldı');
      expect(FormatUtils.formatEta(125), '2dk 5sn kaldı');
    });
  });

  group('DownloadRecord serialization', () {
    test('round-trips JSON list and resets stale active downloads', () {
      final original = DownloadRecord(
        id: 'dl_1',
        title: 'Örnek Video',
        platform: 'YouTube',
        sourceUrl: 'https://youtu.be/demo',
        mediaKind: MediaKind.video,
        qualityLabel: '1080p Full HD',
        ext: 'mp4',
        status: DownloadStatus.downloading,
        progress: 42.0,
        etaSeconds: 12,
        speedText: '2.1 MB/s',
        fileSizeBytes: 1024000,
        createdAt: DateTime.utc(2026, 12, 23, 12, 0),
      );
      final encoded = DownloadRecord.encodeList([original]);
      final decoded = DownloadRecord.decodeList(encoded);
      expect(decoded.length, 1);
      expect(decoded.first.title, 'Örnek Video');
      expect(decoded.first.status, DownloadStatus.failed);
    });
  });

  group('AppController & UI flows', () {
    testWidgets('analyzes video link, opens quality sheet, and tracks progress', (
      tester,
    ) async {
      final engine = FakeMediaEngineService();
      engine.nextMedia = const ExtractedMedia(
        id: 'vid1',
        title: 'Test Doğa Videosu',
        uploader: 'Doğa Kanalı',
        durationSeconds: 95,
        thumbnail: '',
        sourceUrl: 'https://youtu.be/test123',
        platform: 'YouTube',
        mediaType: MediaKind.video,
        isCarousel: false,
        videoFormats: [
          VideoFormatOption(
            formatId: '137',
            label: '1080p Full HD',
            ext: 'mp4',
            width: 1920,
            height: 1080,
            fps: 60,
            vcodec: 'avc1',
            acodec: 'none',
            hasAudio: false,
            requiresMerge: true,
            fileSizeBytes: 24 * 1024 * 1024,
          ),
          VideoFormatOption(
            formatId: '22',
            label: '720p HD',
            ext: 'mp4',
            width: 1280,
            height: 720,
            fps: 30,
            vcodec: 'avc1',
            acodec: 'mp4a',
            hasAudio: true,
            requiresMerge: false,
            fileSizeBytes: 12 * 1024 * 1024,
          ),
        ],
        audioFormats: [
          AudioFormatOption(
            formatId: 'bestaudio/best',
            label: 'MP3 • 320 kbps (Yüksek)',
            ext: 'mp3',
            bitrateKbps: 320,
            acodec: 'mp3',
            fileSizeBytes: 4 * 1024 * 1024,
            targetFormat: 'mp3',
          ),
        ],
        images: [],
      );

      final controller = AppController(
        engineService: engine,
        storageRepository: MemoryStorageRepository(),
      );
      await controller.bootstrap();

      await tester.pumpWidget(MedyaIndirApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('Medyaİndir'), findsOneWidget);
      expect(find.text('Motor hazır'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).first,
        'https://youtu.be/test123',
      );
      await tester.tap(find.text('Kaliteyi Seç & İndir'));
      await tester.pumpAndSettle();

      expect(find.byType(QualityPickerSheet), findsOneWidget);
      expect(find.text('1080p Full HD'), findsOneWidget);
      expect(find.text('720p HD'), findsOneWidget);

      // Select 720p HD and start download
      await tester.tap(find.text('720p HD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('İndir • 720p HD'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(engine.startedTasks.length, 1);
      expect(engine.startedTasks.first.formatId, '22');

      // Simulate progress event from native side
      engine.emitEvent({
        'type': 'download_progress',
        'taskId': engine.startedTasks.first.taskId,
        'status': 'downloading',
        'progress': 65.0,
        'etaSeconds': 5,
        'speedText': '3.4 MB/s',
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(controller.downloads.first.progress, 65.0);
      expect(controller.downloads.first.speedText, '3.4 MB/s');

      // Switch to History tab via NavigationBar to confirm rendered progress card
      await tester.tap(find.text('İndirmeler'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('%65'), findsOneWidget);
      expect(find.text('3.4 MB/s'), findsOneWidget);
    });

    testWidgets('supports carousel multi-image selection', (tester) async {
      List<MediaGalleryItem> downloaded = [];
      const carousel = ExtractedMedia(
        id: 'car1',
        title: 'Instagram Galeri',
        uploader: 'gezginkadin',
        durationSeconds: 0,
        thumbnail: '',
        sourceUrl: 'https://www.instagram.com/p/XYZ/',
        platform: 'Instagram',
        mediaType: MediaKind.carousel,
        isCarousel: true,
        videoFormats: [],
        audioFormats: [],
        images: [
          MediaGalleryItem(
            id: '1',
            title: 'Foto 1',
            url: 'https://example.com/1.jpg',
            directUrl: 'https://example.com/1.jpg',
            thumbnail: '',
            width: 1080,
            height: 1350,
            ext: 'jpg',
            mediaType: 'image',
            fileSizeBytes: 500000,
            isYtDlpItem: false,
          ),
          MediaGalleryItem(
            id: '2',
            title: 'Foto 2',
            url: 'https://example.com/2.jpg',
            directUrl: 'https://example.com/2.jpg',
            thumbnail: '',
            width: 1080,
            height: 1350,
            ext: 'jpg',
            mediaType: 'image',
            fileSizeBytes: 600000,
            isYtDlpItem: false,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => QualityPickerSheet(
                      media: carousel,
                      onDownloadVideo: (_) {},
                      onDownloadAudio: (_) {},
                      onDownloadGallery: (items) => downloaded = items,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('2 öğe • 2 seçili'), findsOneWidget);
      await tester.tap(find.text('Seçilenleri İndir (2)'));
      await tester.pumpAndSettle();
      expect(downloaded.length, 2);
    });
  });
}
