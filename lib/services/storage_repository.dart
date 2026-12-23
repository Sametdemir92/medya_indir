import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/media_models.dart';

class AppSettings {
  const AppSettings({
    this.autoClipboardDetect = true,
    this.preferMp4 = true,
    this.saveToGallery = true,
    this.themeMode = ThemeMode.dark,
  });

  final bool autoClipboardDetect;
  final bool preferMp4;
  final bool saveToGallery;
  final ThemeMode themeMode;

  AppSettings copyWith({
    bool? autoClipboardDetect,
    bool? preferMp4,
    bool? saveToGallery,
    ThemeMode? themeMode,
  }) {
    return AppSettings(
      autoClipboardDetect: autoClipboardDetect ?? this.autoClipboardDetect,
      preferMp4: preferMp4 ?? this.preferMp4,
      saveToGallery: saveToGallery ?? this.saveToGallery,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}

class StorageRepository {
  static const _kAutoClip = 'auto_clipboard_detect';
  static const _kPreferMp4 = 'prefer_mp4';
  static const _kSaveGallery = 'save_to_gallery';
  static const _kThemeMode = 'theme_mode';
  static const _historyFileName = 'download_history.json';

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString(_kThemeMode) ?? 'dark';
    final themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    return AppSettings(
      autoClipboardDetect: prefs.getBool(_kAutoClip) ?? true,
      preferMp4: prefs.getBool(_kPreferMp4) ?? true,
      saveToGallery: prefs.getBool(_kSaveGallery) ?? true,
      themeMode: themeMode,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoClip, settings.autoClipboardDetect);
    await prefs.setBool(_kPreferMp4, settings.preferMp4);
    await prefs.setBool(_kSaveGallery, settings.saveToGallery);
    await prefs.setString(_kThemeMode, settings.themeMode.name);
  }

  Future<File> _historyFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_historyFileName');
  }

  Future<List<DownloadRecord>> loadHistory() async {
    try {
      final file = await _historyFile();
      if (!await file.exists()) return [];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return [];
      return DownloadRecord.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<DownloadRecord> records) async {
    try {
      final file = await _historyFile();
      await file.writeAsString(DownloadRecord.encodeList(records));
    } catch (_) {
      // Ignore storage errors silently in UI flow
    }
  }
}
