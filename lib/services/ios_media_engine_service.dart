import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/media_models.dart';
import 'format_utils.dart';
import 'media_engine_service.dart';

/// Pure-Dart MediaEngineService for iOS builds without an embedded yt-dlp binary.
/// Handles direct media URLs, Reddit image galleries, and OpenGraph pages out of
/// the box, saving files to the app's Documents folder (visible in iOS Files).
class IosMediaEngineService implements MediaEngineService {
  static const _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'bmp',
    'avif',
  };
  static const _videoExtensions = {'mp4', 'mov', 'm4v', 'webm'};
  static const _userAgent =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final Map<String, bool> _canceled = {};

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  Future<String> initEngine() async => 'iOS-Direct-1.0';

  @override
  Future<String> getEngineVersion() async => 'iOS-Direct-1.0';

  @override
  Future<({String status, String version})> updateEngine() async => (
    status: 'ALREADY_UP_TO_DATE',
    version: 'iOS-Direct-1.0',
  );

  @override
  Future<String?> getInitialSharedText() async => null;

  @override
  Future<void> openFileExternal(String path, String mimeType) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
  }

  @override
  Future<void> cancelDownload(String taskId) async {
    _canceled[taskId] = true;
    _events.add({
      'type': 'download_progress',
      'taskId': taskId,
      'status': 'canceled',
      'progress': 0.0,
      'etaSeconds': -1,
      'speedText': 'İptal edildi',
    });
  }

  @override
  Future<ExtractedMedia> extractInfo(String rawUrl) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('Geçerli bir http/https bağlantısı girin.');
    }

    final ext = _urlExt(url);
    if (_imageExtensions.contains(ext)) {
      return _singleDirectImage(url, ext);
    }
    if (_videoExtensions.contains(ext)) {
      return _singleDirectVideo(url, ext);
    }

    if (url.toLowerCase().contains('reddit.com/') &&
        !url.toLowerCase().contains('v.redd.it')) {
      final reddit = await _tryRedditGallery(url);
      if (reddit != null) return reddit;
    }

    final response = await http
        .get(
          uri,
          headers: {
            'User-Agent': _userAgent,
            'Accept':
                'text/html,application/xhtml+xml,image/*,video/*;q=0.9,*/*;q=0.8',
          },
        )
        .timeout(const Duration(seconds: 15));

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.startsWith('image/')) {
      return _singleDirectImage(url, _extFromMime(contentType, 'jpg'));
    }
    if (contentType.startsWith('video/')) {
      return _singleDirectVideo(url, _extFromMime(contentType, 'mp4'));
    }

    final html = utf8.decode(response.bodyBytes, allowMalformed: true);
    final ogTitle =
        _extractMeta(html, 'og:title') ??
        _extractMeta(html, 'twitter:title') ??
        FormatUtils.detectPlatformName(url);
    final ogVideo =
        _extractMeta(html, 'og:video:secure_url') ??
        _extractMeta(html, 'og:video');
    final imageUrls = <String>{
      ..._extractMetaAll(html, 'og:image:secure_url'),
      ..._extractMetaAll(html, 'og:image'),
      ..._extractMetaAll(html, 'twitter:image'),
    }.where((u) => u.startsWith('http')).take(20).toList();

    if (ogVideo == null && imageUrls.isEmpty) {
      throw StateError(
        'iOS sürümünde bu platform için uzak yt-dlp sunucusu gerekiyor. Doğrudan görsel/video linkleri ve Reddit galerileri sunucusuz desteklenir.',
      );
    }

    final images = [
      for (int i = 0; i < imageUrls.length; i++)
        MediaGalleryItem(
          id: 'ios_img_$i',
          title: imageUrls.length > 1 ? '$ogTitle (${i + 1})' : ogTitle,
          url: imageUrls[i],
          directUrl: imageUrls[i],
          thumbnail: imageUrls[i],
          width: 0,
          height: 0,
          ext: _urlExt(imageUrls[i]).isNotEmpty
              ? _urlExt(imageUrls[i])
              : 'jpg',
          mediaType: 'image',
          fileSizeBytes: 0,
          isYtDlpItem: false,
        ),
    ];

    final videos = <VideoFormatOption>[
      if (ogVideo != null && ogVideo.startsWith('http'))
        VideoFormatOption(
          formatId: 'direct',
          label: 'Orijinal Video',
          ext: 'mp4',
          width: 0,
          height: 0,
          fps: 0,
          vcodec: 'auto',
          acodec: 'auto',
          hasAudio: true,
          requiresMerge: false,
          fileSizeBytes: 0,
          directUrl: ogVideo,
        ),
    ];

    return ExtractedMedia(
      id: url.hashCode.toString(),
      title: ogTitle,
      uploader: '',
      durationSeconds: 0,
      thumbnail: imageUrls.isNotEmpty ? imageUrls.first : '',
      sourceUrl: url,
      platform: FormatUtils.detectPlatformName(url),
      mediaType: videos.isNotEmpty
          ? MediaKind.video
          : (images.length > 1 ? MediaKind.carousel : MediaKind.image),
      isCarousel: videos.isEmpty && images.length > 1,
      videoFormats: videos,
      audioFormats: const [],
      images: images,
      directUrl: ogVideo,
    );
  }

  @override
  Future<void> startDownload(DownloadTaskRequest request) async {
    _canceled.remove(request.taskId);
    final targetUrl = request.directUrl.isNotEmpty
        ? request.directUrl
        : request.url;
    unawaited(_downloadHttp(request, targetUrl));
  }

  Future<void> _downloadHttp(
    DownloadTaskRequest request,
    String targetUrl,
  ) async {
    final taskId = request.taskId;
    final client = http.Client();
    IOSink? sink;
    try {
      _events.add({
        'type': 'download_progress',
        'taskId': taskId,
        'status': 'downloading',
        'progress': 0.0,
        'etaSeconds': -1,
        'speedText': 'Bağlanıyor...',
      });

      final req = http.Request('GET', Uri.parse(targetUrl))
        ..headers['User-Agent'] = _userAgent;
      final streamed = await client.send(req);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        throw HttpException('HTTP ${streamed.statusCode}');
      }

      final docsDir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${docsDir.path}/MedyaIndir');
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }

      final mime = (streamed.headers['content-type'] ?? '').split(';').first;
      final ext = _extFromMime(mime, request.targetExt);
      final safeName = request.title
          .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), '_')
          .trim();
      final base = safeName.isEmpty ? 'medya_$taskId' : safeName;
      final file = File('${outDir.path}/$base.$ext');
      sink = file.openWrite();

      final total = streamed.contentLength ?? 0;
      var received = 0;
      var lastEmit = 0;

      await for (final chunk in streamed.stream) {
        if (_canceled[taskId] == true) {
          await sink.close();
          if (await file.exists()) await file.delete();
          return;
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastEmit > 250) {
          lastEmit = now;
          final pct = total > 0 ? (received * 100.0 / total).clamp(0.0, 99.0) : 0.0;
          _events.add({
            'type': 'download_progress',
            'taskId': taskId,
            'status': 'downloading',
            'progress': pct,
            'etaSeconds': -1,
            'speedText': total > 0
                ? '${FormatUtils.formatBytes(received)} / ${FormatUtils.formatBytes(total)}'
                : FormatUtils.formatBytes(received),
          });
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      _events.add({
        'type': 'download_progress',
        'taskId': taskId,
        'status': 'completed',
        'progress': 100.0,
        'etaSeconds': 0,
        'speedText': 'Tamamlandı (Dosyalar → Medyaİndir)',
        'localPath': file.path,
        'mimeType': mime.isNotEmpty ? mime : null,
        'fileSizeBytes': received,
      });
    } catch (e) {
      await sink?.close();
      if (_canceled[taskId] != true) {
        _events.add({
          'type': 'download_progress',
          'taskId': taskId,
          'status': 'failed',
          'progress': 0.0,
          'etaSeconds': -1,
          'speedText': 'Hata',
          'error': e.toString(),
        });
      }
    } finally {
      client.close();
      _canceled.remove(taskId);
    }
  }

  Future<ExtractedMedia?> _tryRedditGallery(String rawUrl) async {
    try {
      final clean = rawUrl.split('?').first.replaceAll(RegExp(r'/+$'), '');
      final jsonUrl = clean.endsWith('.json') ? clean : '$clean.json';
      final res = await http
          .get(
            Uri.parse(jsonUrl),
            headers: {'User-Agent': 'MedyaIndirIOS/1.0'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final root = jsonDecode(res.body);
      if (root is! List || root.isEmpty) return null;
      final data =
          root.first['data']?['children']?[0]?['data'] as Map<String, dynamic>?;
      if (data == null || data['is_video'] == true) return null;

      final title = (data['title'] ?? 'Reddit Gönderisi').toString();
      final author = (data['author'] ?? '').toString();
      final items = <MediaGalleryItem>[];

      final gallery = data['gallery_data']?['items'] as List?;
      final metaMap = data['media_metadata'] as Map<String, dynamic>?;
      if (gallery != null && metaMap != null) {
        for (int i = 0; i < gallery.length; i++) {
          final id = gallery[i]['media_id']?.toString();
          if (id == null) continue;
          final metaEntry = metaMap[id] as Map<String, dynamic>?;
          final s = metaEntry?['s'] as Map<String, dynamic>?;
          if (s == null) continue;
          final u = (s['u'] ?? s['gif'])?.toString().replaceAll('&amp;', '&');
          if (u == null || u.isEmpty) continue;
          items.add(
            MediaGalleryItem(
              id: id,
              title: '$title (${i + 1})',
              url: u,
              directUrl: u,
              thumbnail: u,
              width: (s['x'] as num?)?.toInt() ?? 0,
              height: (s['y'] as num?)?.toInt() ?? 0,
              ext: _urlExt(u).isNotEmpty ? _urlExt(u) : 'jpg',
              mediaType: 'image',
              fileSizeBytes: 0,
              isYtDlpItem: false,
            ),
          );
        }
      }
      if (items.isEmpty) return null;
      return ExtractedMedia(
        id: (data['id'] ?? '').toString(),
        title: title,
        uploader: author,
        durationSeconds: 0,
        thumbnail: items.first.thumbnail,
        sourceUrl: rawUrl,
        platform: 'Reddit',
        mediaType: items.length > 1 ? MediaKind.carousel : MediaKind.image,
        isCarousel: items.length > 1,
        videoFormats: const [],
        audioFormats: const [],
        images: items,
      );
    } catch (_) {
      return null;
    }
  }

  ExtractedMedia _singleDirectImage(String url, String ext) {
    final title = _titleFromUrl(url, 'Görsel');
    return ExtractedMedia(
      id: url.hashCode.toString(),
      title: title,
      uploader: '',
      durationSeconds: 0,
      thumbnail: url,
      sourceUrl: url,
      platform: FormatUtils.detectPlatformName(url),
      mediaType: MediaKind.image,
      isCarousel: false,
      videoFormats: const [],
      audioFormats: const [],
      images: [
        MediaGalleryItem(
          id: 'direct_img_0',
          title: title,
          url: url,
          directUrl: url,
          thumbnail: url,
          width: 0,
          height: 0,
          ext: ext,
          mediaType: 'image',
          fileSizeBytes: 0,
          isYtDlpItem: false,
        ),
      ],
      directUrl: url,
    );
  }

  ExtractedMedia _singleDirectVideo(String url, String ext) {
    final title = _titleFromUrl(url, 'Video');
    return ExtractedMedia(
      id: url.hashCode.toString(),
      title: title,
      uploader: '',
      durationSeconds: 0,
      thumbnail: '',
      sourceUrl: url,
      platform: FormatUtils.detectPlatformName(url),
      mediaType: MediaKind.video,
      isCarousel: false,
      videoFormats: [
        VideoFormatOption(
          formatId: 'direct',
          label: 'Orijinal Video',
          ext: ext,
          width: 0,
          height: 0,
          fps: 0,
          vcodec: 'auto',
          acodec: 'auto',
          hasAudio: true,
          requiresMerge: false,
          fileSizeBytes: 0,
          directUrl: url,
        ),
      ],
      audioFormats: const [],
      images: const [],
      directUrl: url,
    );
  }

  String _urlExt(String url) {
    final path = url.split('?').first.split('#').first.toLowerCase();
    final idx = path.lastIndexOf('.');
    if (idx < 0 || idx == path.length - 1) return '';
    final ext = path.substring(idx + 1);
    return ext == 'jpeg' ? 'jpg' : ext;
  }

  String _extFromMime(String mime, String fallback) {
    return switch (mime.trim().toLowerCase()) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'image/jpeg' || 'image/jpg' => 'jpg',
      'video/mp4' => 'mp4',
      'video/quicktime' => 'mov',
      'video/webm' => 'webm',
      'audio/mpeg' => 'mp3',
      'audio/mp4' => 'm4a',
      _ => fallback.isNotEmpty ? fallback : 'mp4',
    };
  }

  String _titleFromUrl(String url, String fallback) {
    final seg = url.split('?').first.split('/').last;
    final dot = seg.lastIndexOf('.');
    final stem = dot > 0 ? seg.substring(0, dot) : seg;
    return stem.trim().isEmpty ? fallback : stem;
  }

  String? _extractMeta(String html, String key) =>
      _extractMetaAll(html, key).firstOrNull;

  List<String> _extractMetaAll(String html, String key) {
    final escaped = RegExp.escape(key);
    final results = <String>[];
    final patterns = [
      RegExp(
        '''<meta[^>]+(?:property|name)=["']$escaped["'][^>]+content=["']([^"']+)["']''',
        caseSensitive: false,
      ),
      RegExp(
        '''<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["']$escaped["']''',
        caseSensitive: false,
      ),
    ];
    for (final p in patterns) {
      for (final m in p.allMatches(html)) {
        final v = m.group(1);
        if (v != null && v.isNotEmpty) {
          results.add(
            v
                .replaceAll('&amp;', '&')
                .replaceAll('&quot;', '"')
                .replaceAll('&#39;', "'")
                .trim(),
          );
        }
      }
    }
    return results;
  }
}
