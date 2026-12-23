import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../theme/app_theme.dart';

class DownloadCard extends StatelessWidget {
  const DownloadCard({
    super.key,
    required this.record,
    required this.onTap,
    required this.onCancel,
    required this.onRetry,
    required this.onDelete,
    required this.onShare,
    required this.onOpenExternal,
  });

  final DownloadRecord record;
  final VoidCallback onTap;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dateStr = DateFormat('dd.MM HH:mm').format(record.createdAt);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: record.status == DownloadStatus.completed ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ThumbnailBox(record: record),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _PlatformPill(label: record.platform),
                            const SizedBox(width: 6),
                            if (record.qualityLabel.isNotEmpty)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    record.qualityLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          record.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _subtitleText(dateStr),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (record.isActive)
                    IconButton(
                      tooltip: 'İptal et',
                      onPressed: onCancel,
                      icon: const Icon(Icons.close_rounded),
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'İşlemler',
                      onSelected: (value) {
                        switch (value) {
                          case 'preview':
                            onTap();
                          case 'share':
                            onShare();
                          case 'open':
                            onOpenExternal();
                          case 'retry':
                            onRetry();
                          case 'delete':
                            onDelete();
                        }
                      },
                      itemBuilder: (context) => [
                        if (record.status == DownloadStatus.completed) ...[
                          const PopupMenuItem(
                            value: 'preview',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.play_circle_outline_rounded),
                              title: Text('Önizle'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'share',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.share_rounded),
                              title: Text('Paylaş'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'open',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.open_in_new_rounded),
                              title: Text('Başka uygulamada aç'),
                            ),
                          ),
                        ],
                        if (record.status == DownloadStatus.failed ||
                            record.status == DownloadStatus.canceled)
                          const PopupMenuItem(
                            value: 'retry',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.refresh_rounded),
                              title: Text('Tekrar dene'),
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.delete_outline_rounded,
                              color: Color(0xFFFF5E6C),
                            ),
                            title: Text(
                              'Sil',
                              style: TextStyle(color: Color(0xFFFF5E6C)),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (record.isActive) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: record.progress > 0 ? record.progress / 100.0 : null,
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: AppTheme.accentStart,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      record.progress > 0
                          ? '%${record.progress.toStringAsFixed(0)}'
                          : 'Hazırlanıyor',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accentEnd,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        record.speedText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    if (record.etaSeconds >= 0)
                      Text(
                        FormatUtils.formatEta(record.etaSeconds),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                  ],
                ),
              ],
              if (record.status == DownloadStatus.failed &&
                  (record.error?.isNotEmpty ?? false)) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    record.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
              if (record.status == DownloadStatus.completed) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    _StatusBadge(
                      icon: Icons.check_circle_rounded,
                      label: 'Tamamlandı',
                      color: const Color(0xFF22C55E),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: onTap,
                      icon: Icon(
                        record.mediaKind == MediaKind.image
                            ? Icons.image_rounded
                            : record.mediaKind == MediaKind.audio
                            ? Icons.headphones_rounded
                            : Icons.play_arrow_rounded,
                        size: 18,
                      ),
                      label: Text(
                        record.mediaKind == MediaKind.image ? 'Görüntüle' : 'Oynat',
                      ),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ],
              if (record.status == DownloadStatus.canceled) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    _StatusBadge(
                      icon: Icons.cancel_outlined,
                      label: 'İptal edildi',
                      color: scheme.onSurface.withValues(alpha: 0.55),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Tekrar dene'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _subtitleText(String dateStr) {
    final parts = <String>[
      record.ext.toUpperCase(),
      if (record.fileSizeBytes > 0) FormatUtils.formatBytes(record.fileSizeBytes),
      dateStr,
    ];
    return parts.join(' • ');
  }
}

class _ThumbnailBox extends StatelessWidget {
  const _ThumbnailBox({required this.record});

  final DownloadRecord record;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final localFile =
        record.mediaKind == MediaKind.image &&
            record.localPath != null &&
            File(record.localPath!).existsSync()
        ? File(record.localPath!)
        : null;

    Widget content;
    if (localFile != null) {
      content = Image.file(localFile, fit: BoxFit.cover);
    } else if (record.thumbnail.isNotEmpty) {
      content = CachedNetworkImage(
        imageUrl: record.thumbnail,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => _fallbackIcon(scheme),
      );
    } else {
      content = _fallbackIcon(scheme);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 78,
        height: 78,
        child: Stack(
          fit: StackFit.expand,
          children: [
            content,
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  switch (record.mediaKind) {
                    MediaKind.audio => Icons.music_note_rounded,
                    MediaKind.image => Icons.photo_rounded,
                    _ => Icons.videocam_rounded,
                  },
                  color: Colors.white,
                  size: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallbackIcon(ColorScheme scheme) {
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        switch (record.mediaKind) {
          MediaKind.audio => Icons.headphones_rounded,
          MediaKind.image => Icons.image_rounded,
          _ => Icons.movie_creation_rounded,
        },
        color: scheme.onSurface.withValues(alpha: 0.5),
        size: 30,
      ),
    );
  }
}

class _PlatformPill extends StatelessWidget {
  const _PlatformPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
