import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/media_models.dart';
import '../state/app_controller.dart';
import '../widgets/quality_picker_sheet.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'media_preview_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _tabIndex = 0;
  final TextEditingController _urlController = TextEditingController();
  bool _handlingShare = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPendingShare();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.checkClipboard();
    }
  }

  void _onControllerChanged() {
    _checkPendingShare();
  }

  void _checkPendingShare() {
    if (!mounted || _handlingShare) return;
    final sharedUrl = widget.controller.consumePendingSharedUrl();
    if (sharedUrl != null && sharedUrl.isNotEmpty) {
      _handlingShare = true;
      setState(() => _tabIndex = 0);
      _urlController.text = sharedUrl;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await _analyzeAndPick(sharedUrl);
        } finally {
          _handlingShare = false;
        }
      });
    }
  }

  Future<void> _analyzeAndPick(String rawUrl) async {
    FocusScope.of(context).unfocus();
    try {
      final media = await widget.controller.analyzeUrl(rawUrl);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: false,
        builder: (sheetCtx) => QualityPickerSheet(
          media: media,
          onDownloadVideo: (fmt) async {
            await widget.controller.enqueueVideoDownload(media, fmt);
            _showStartedSnack('Video indirme başlatıldı (${fmt.label})');
          },
          onDownloadAudio: (fmt) async {
            await widget.controller.enqueueAudioDownload(media, fmt);
            _showStartedSnack('Ses indirme başlatıldı (${fmt.ext.toUpperCase()})');
          },
          onDownloadGallery: (items) async {
            await widget.controller.enqueueGalleryDownloads(media, items);
            _showStartedSnack('${items.length} öğe indirme sırasına eklendi');
          },
        ),
      );
    } on FormatException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _showStartedSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        action: SnackBarAction(
          label: 'Gör',
          onPressed: () => setState(() => _tabIndex = 1),
        ),
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  void _openPreview(DownloadRecord record) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaPreviewScreen(
          record: record,
          onOpenExternal: () => widget.controller.openExternal(record),
          onDelete: () =>
              widget.controller.deleteRecord(record, deleteFile: true),
        ),
      ),
    );
  }

  Future<void> _shareRecord(DownloadRecord record) async {
    final path = record.localPath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: record.title),
      );
    } else {
      _showError('Paylaşılacak dosya cihazda bulunamadı.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = widget.controller.activeCount;
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          HomeScreen(
            controller: widget.controller,
            urlController: _urlController,
            onAnalyze: _analyzeAndPick,
            onOpenHistory: () => setState(() => _tabIndex = 1),
            onPreview: _openPreview,
            onShare: _shareRecord,
          ),
          HistoryScreen(
            controller: widget.controller,
            onPreview: _openPreview,
            onShare: _shareRecord,
          ),
          SettingsScreen(controller: widget.controller),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.download_outlined),
            selectedIcon: Icon(Icons.download_rounded),
            label: 'İndir',
          ),
          NavigationDestination(
            icon: Badge.count(
              isLabelVisible: activeCount > 0,
              count: activeCount,
              child: const Icon(Icons.folder_outlined),
            ),
            selectedIcon: Badge.count(
              isLabelVisible: activeCount > 0,
              count: activeCount,
              child: const Icon(Icons.folder_rounded),
            ),
            label: 'İndirmeler',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Ayarlar',
          ),
        ],
      ),
    );
  }
}
