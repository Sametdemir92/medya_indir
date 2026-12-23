import 'dart:async';
import 'package:flutter/services.dart';
import '../models/media_models.dart';

abstract class MediaEngineService {
  Stream<Map<String, dynamic>> get events;
  Future<String> initEngine();
  Future<String> getEngineVersion();
  Future<({String status, String version})> updateEngine();
  Future<ExtractedMedia> extractInfo(String url);
  Future<void> startDownload(DownloadTaskRequest request);
  Future<void> cancelDownload(String taskId);
  Future<String?> getInitialSharedText();
  Future<void> openFileExternal(String path, String mimeType);
}

class NativeMediaEngineService implements MediaEngineService {
  static const _methodChannel = MethodChannel('com.medyaindir.app/engine');
  static const _eventChannel = EventChannel('com.medyaindir.app/events');

  Stream<Map<String, dynamic>>? _broadcastEvents;

  @override
  Stream<Map<String, dynamic>> get events {
    _broadcastEvents ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map))
        .asBroadcastStream();
    return _broadcastEvents!;
  }

  @override
  Future<String> initEngine() async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'initEngine',
    );
    return (result?['version'] ?? '0.17.4').toString();
  }

  @override
  Future<String> getEngineVersion() async {
    final version = await _methodChannel.invokeMethod<String>(
      'getEngineVersion',
    );
    return version ?? 'Bilinmiyor';
  }

  @override
  Future<({String status, String version})> updateEngine() async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'updateEngine',
    );
    return (
      status: (result?['status'] ?? 'DONE').toString(),
      version: (result?['version'] ?? '').toString(),
    );
  }

  @override
  Future<ExtractedMedia> extractInfo(String url) async {
    final result = await _methodChannel.invokeMapMethod<dynamic, dynamic>(
      'extractInfo',
      {'url': url},
    );
    if (result == null) {
      throw StateError('Bağlantıdan veri alınamadı.');
    }
    return ExtractedMedia.fromMap(result);
  }

  @override
  Future<void> startDownload(DownloadTaskRequest request) async {
    await _methodChannel.invokeMethod<bool>('startDownload', request.toMap());
  }

  @override
  Future<void> cancelDownload(String taskId) async {
    await _methodChannel.invokeMethod<bool>('cancelDownload', {
      'taskId': taskId,
    });
  }

  @override
  Future<String?> getInitialSharedText() async {
    return _methodChannel.invokeMethod<String>('getInitialSharedText');
  }

  @override
  Future<void> openFileExternal(String path, String mimeType) async {
    await _methodChannel.invokeMethod<bool>('openFileExternal', {
      'path': path,
      'mimeType': mimeType,
    });
  }
}
