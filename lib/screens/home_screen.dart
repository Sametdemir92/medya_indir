import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/download_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.urlController,
    required this.onAnalyze,
    required this.onOpenHistory,
    required this.onPreview,
    required this.onShare,
  });

  final AppController controller;
  final TextEditingController urlController;
  final ValueChanged<String> onAnalyze;
  final VoidCallback onOpenHistory;
  final ValueChanged<DownloadRecord> onPreview;
  final ValueChanged<DownloadRecord> onShare;

  static const _platforms = [
    ('YouTube', Icons.smart_display_rounded, Color(0xFFFF3D3D)),
    ('Instagram', Icons.camera_alt_rounded, Color(0xFFE1306C)),
    ('TikTok', Icons.music_note_rounded, Color(0xFF00D4D4)),
    ('X', Icons.alternate_email_rounded, Color(0xFF94A3B8)),
    ('Facebook', Icons.public_rounded, Color(0xFF1877F2)),
    ('Reddit', Icons.forum_rounded, Color(0xFFFF4500)),
    ('Pinterest', Icons.push_pin_rounded, Color(0xFFE60023)),
    ('Vimeo', Icons.play_circle_fill_rounded, Color(0xFF1AB7EA)),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = controller.downloads.where((d) => d.isActive).toList();
    final recentCompleted = controller.downloads
        .where((d) => d.status == DownloadStatus.completed)
        .take(3)
        .toList();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => controller.checkClipboard(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              _Header(controller: controller),
              const SizedBox(height: 18),
              if (controller.clipboardSuggestion != null) ...[
                _ClipboardBanner(
                  url: controller.clipboardSuggestion!,
                  onUse: () {
                    final url = controller.clipboardSuggestion!;
                    urlController.text = url;
                    onAnalyze(url);
                  },
                  onDismiss: controller.dismissClipboardSuggestion,
                ),
                const SizedBox(height: 14),
              ],
              _UrlInputCard(
                controller: controller,
                urlController: urlController,
                onAnalyze: () => onAnalyze(urlController.text),
              ),
              const SizedBox(height: 20),
              Text(
                'Desteklenen Platformlar',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _platforms.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final p = _platforms[idx];
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: scheme.outline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(p.$2, size: 16, color: p.$3),
                          const SizedBox(width: 6),
                          Text(
                            p.$1,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 22),
              _QuickTipsRow(),
              if (active.isNotEmpty) ...[
                const SizedBox(height: 24),
                Row(
                  children: [
                    Text(
                      'Aktif İndirmeler (${active.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onOpenHistory,
                      child: const Text('Tümünü Gör'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...active.map(
                  (rec) => DownloadCard(
                    record: rec,
                    onTap: () => onPreview(rec),
                    onCancel: () => controller.cancelDownload(rec.id),
                    onRetry: () => controller.retryDownload(rec),
                    onDelete: () => controller.deleteRecord(rec),
                    onShare: () => onShare(rec),
                    onOpenExternal: () => controller.openExternal(rec),
                  ),
                ),
              ],
              if (recentCompleted.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Text(
                      'Son İndirilenler',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: onOpenHistory,
                      child: const Text('Geçmiş'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...recentCompleted.map(
                  (rec) => DownloadCard(
                    record: rec,
                    onTap: () => onPreview(rec),
                    onCancel: () => controller.cancelDownload(rec.id),
                    onRetry: () => controller.retryDownload(rec),
                    onDelete: () =>
                        controller.deleteRecord(rec, deleteFile: true),
                    onShare: () => onShare(rec),
                    onOpenExternal: () => controller.openExternal(rec),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final statusColor = controller.engineReady
        ? const Color(0xFF22C55E)
        : controller.engineError != null
        ? scheme.error
        : AppTheme.accentEnd;
    final statusText = controller.engineReady
        ? 'Motor hazır'
        : controller.engineError != null
        ? 'Motor hatası'
        : 'Başlatılıyor';

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: AppTheme.brandGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accentStart.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.download_for_offline_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Medyaİndir',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                ),
              ),
              Text(
                'Video, ses ve görsel indirici',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: statusColor.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                statusText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ClipboardBanner extends StatelessWidget {
  const _ClipboardBanner({
    required this.url,
    required this.onUse,
    required this.onDismiss,
  });

  final String url;
  final VoidCallback onUse;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final platform = FormatUtils.detectPlatformName(url);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.accentStart.withValues(alpha: 0.18),
            AppTheme.accentEnd.withValues(alpha: 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppTheme.accentStart.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: AppTheme.brandGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.content_paste_go_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Panoda $platform bağlantısı bulundu',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onUse,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accentEnd,
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
            child: const Text('Analiz Et'),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _UrlInputCard extends StatelessWidget {
  const _UrlInputCard({
    required this.controller,
    required this.urlController,
    required this.onAnalyze,
  });

  final AppController controller;
  final TextEditingController urlController;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sosyal medya linkini yapıştır',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'İndirmeden önce çözünürlük, MP3/M4A ses veya galeri görsellerini seç.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 14),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: urlController,
              builder: (context, value, _) {
                return TextField(
                  controller: urlController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => onAnalyze(),
                  decoration: InputDecoration(
                    hintText: 'https://youtube.com/... veya instagram.com/...',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (value.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Temizle',
                            onPressed: urlController.clear,
                            icon: const Icon(Icons.clear_rounded, size: 20),
                          ),
                        IconButton(
                          tooltip: 'Panodan yapıştır',
                          onPressed: () async {
                            final data = await Clipboard.getData(
                              Clipboard.kTextPlain,
                            );
                            final extracted =
                                FormatUtils.extractFirstUrl(data?.text) ??
                                data?.text?.trim();
                            if (extracted != null && extracted.isNotEmpty) {
                              urlController.text = extracted;
                            }
                          },
                          icon: const Icon(
                            Icons.content_paste_rounded,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: AppTheme.brandGradient,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.accentStart.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: controller.isAnalyzing ? null : onAnalyze,
                  icon: controller.isAnalyzing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.auto_awesome_rounded,
                          color: Colors.white,
                        ),
                  label: Text(
                    controller.isAnalyzing
                        ? 'Bağlantı analiz ediliyor...'
                        : 'Kaliteyi Seç & İndir',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTipsRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = [
      (Icons.hd_rounded, '4K / HD', 'Kalite seçimi'),
      (Icons.headphones_rounded, 'MP3 / M4A', 'Sadece ses'),
      (Icons.photo_library_rounded, 'Çoklu Görsel', 'Galeri seçimi'),
      (Icons.share_rounded, 'Paylaş → İndir', 'Hızlı gönder'),
    ];
    return Row(
      children: items
          .map(
            (item) => Expanded(
              child: Container(
                margin: EdgeInsets.only(right: item == items.last ? 0 : 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outline),
                ),
                child: Column(
                  children: [
                    Icon(item.$1, color: AppTheme.accentEnd, size: 20),
                    const SizedBox(height: 6),
                    Text(
                      item.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.$3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
