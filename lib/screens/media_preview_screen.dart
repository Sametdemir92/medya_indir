import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../theme/app_theme.dart';

class MediaPreviewScreen extends StatefulWidget {
  const MediaPreviewScreen({
    super.key,
    required this.record,
    required this.onOpenExternal,
    required this.onDelete,
  });

  final DownloadRecord record;
  final VoidCallback onOpenExternal;
  final VoidCallback onDelete;

  @override
  State<MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends State<MediaPreviewScreen> {
  VideoPlayerController? _controller;
  bool _initError = false;
  bool _muted = false;

  bool get _isPlayableMedia =>
      widget.record.mediaKind == MediaKind.video ||
      widget.record.mediaKind == MediaKind.audio;

  File? get _file {
    final p = widget.record.localPath;
    if (p == null || p.isEmpty) return null;
    final f = File(p);
    return f.existsSync() ? f : null;
  }

  @override
  void initState() {
    super.initState();
    if (_isPlayableMedia) {
      _initPlayer();
    }
  }

  Future<void> _initPlayer() async {
    final file = _file;
    if (file == null) {
      setState(() => _initError = true);
      return;
    }
    try {
      final ctrl = VideoPlayerController.file(file);
      await ctrl.initialize();
      ctrl.addListener(() {
        if (mounted) setState(() {});
      });
      await ctrl.play();
      if (mounted) {
        setState(() => _controller = ctrl);
      } else {
        await ctrl.dispose();
      }
    } catch (_) {
      if (mounted) setState(() => _initError = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _shareFile() async {
    final file = _file;
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dosya cihazda bulunamadı.')),
      );
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: widget.record.title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          record.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Paylaş',
            onPressed: _shareFile,
            icon: const Icon(Icons.share_rounded),
          ),
          IconButton(
            tooltip: 'Dış uygulamada aç',
            onPressed: widget.onOpenExternal,
            icon: const Icon(Icons.open_in_new_rounded),
          ),
          IconButton(
            tooltip: 'Sil',
            onPressed: () {
              widget.onDelete();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: switch (record.mediaKind) {
                MediaKind.image => _buildImageViewer(),
                MediaKind.audio => _buildAudioPlayer(),
                _ => _buildVideoPlayer(),
              },
            ),
          ),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildImageViewer() {
    final file = _file;
    if (file == null) {
      return _missingFilePlaceholder();
    }
    return InteractiveViewer(
      minScale: 0.7,
      maxScale: 5.0,
      child: Image.file(
        file,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _missingFilePlaceholder(),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    if (_initError) {
      return _missingFilePlaceholder(
        message: 'Video burada oynatılamadı. Dış uygulamada açmayı deneyin.',
      );
    }
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return const CircularProgressIndicator(color: AppTheme.accentStart);
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        AspectRatio(
          aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9,
          child: VideoPlayer(ctrl),
        ),
        Positioned.fill(
          child: GestureDetector(
            onTap: () {
              if (ctrl.value.isPlaying) {
                ctrl.pause();
              } else {
                ctrl.play();
              }
              setState(() {});
            },
            child: Container(
              color: Colors.transparent,
              alignment: Alignment.center,
              child: AnimatedOpacity(
                opacity: ctrl.value.isPlaying ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAudioPlayer() {
    final ctrl = _controller;
    if (_initError) {
      return _missingFilePlaceholder(
        message: 'Ses dosyası burada açılamadı.',
      );
    }
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: AppTheme.brandGradient,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accentStart.withValues(alpha: 0.35),
                  blurRadius: 36,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: const Icon(
              Icons.music_note_rounded,
              color: Colors.white,
              size: 84,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            widget.record.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.record.platform} • ${widget.record.qualityLabel}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.65)),
          ),
          const SizedBox(height: 20),
          if (ctrl == null || !ctrl.value.isInitialized)
            const CircularProgressIndicator(color: AppTheme.accentStart),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    final ctrl = _controller;
    final hasControls = _isPlayableMedia && ctrl != null && ctrl.value.isInitialized;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      color: const Color(0xFF101218),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasControls) ...[
              VideoProgressIndicator(
                ctrl,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: AppTheme.accentStart,
                  bufferedColor: Color(0xFF3E4556),
                  backgroundColor: Color(0xFF232836),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (ctrl.value.isPlaying) {
                        ctrl.pause();
                      } else {
                        ctrl.play();
                      }
                      setState(() {});
                    },
                    icon: Icon(
                      ctrl.value.isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      color: AppTheme.accentEnd,
                      size: 38,
                    ),
                  ),
                  Text(
                    '${_fmtDur(ctrl.value.position)} / ${_fmtDur(ctrl.value.duration)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () {
                      _muted = !_muted;
                      ctrl.setVolume(_muted ? 0.0 : 1.0);
                      setState(() {});
                    },
                    icon: Icon(
                      _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ],
            Row(
              children: [
                Text(
                  '${widget.record.ext.toUpperCase()} • ${FormatUtils.formatBytes(widget.record.fileSizeBytes)}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const Spacer(),
                Text(
                  widget.record.platform,
                  style: const TextStyle(
                    color: AppTheme.accentEnd,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _missingFilePlaceholder({String? message}) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white54, size: 48),
          const SizedBox(height: 12),
          Text(
            message ?? 'Dosya cihazda bulunamadı.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: widget.onOpenExternal,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Dış uygulamada aç'),
          ),
        ],
      ),
    );
  }

  String _fmtDur(Duration d) => FormatUtils.formatDuration(d.inSeconds).isEmpty
      ? '00:00'
      : FormatUtils.formatDuration(d.inSeconds);
}
