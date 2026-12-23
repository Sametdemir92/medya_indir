import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../state/app_controller.dart';
import '../widgets/download_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.controller,
    required this.onPreview,
    required this.onShare,
  });

  final AppController controller;
  final ValueChanged<DownloadRecord> onPreview;
  final ValueChanged<DownloadRecord> onShare;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _query = '';
  MediaKind? _filter; // null = Tümü

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final all = widget.controller.downloads;
    final filtered = all.where((item) {
      if (_filter != null && item.mediaKind != _filter) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        return item.title.toLowerCase().contains(q) ||
            item.platform.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'İndirmeler',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (all.any((d) => !d.isActive))
            IconButton(
              tooltip: 'Geçmişi temizle',
              onPressed: () => _confirmClear(context),
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'İndirmelerde ara...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip(label: 'Tümü', value: null),
                _chip(label: 'Videolar', value: MediaKind.video),
                _chip(label: 'Ses', value: MediaKind.audio),
                _chip(label: 'Görseller', value: MediaKind.image),
              ],
            ),
          ),
          if (all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
              child: Row(
                children: [
                  Text(
                    '${filtered.length} kayıt',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Toplam: ${FormatUtils.formatBytes(widget.controller.totalDownloadedBytes)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inbox_rounded,
                            size: 64,
                            color: scheme.onSurface.withValues(alpha: 0.25),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            all.isEmpty
                                ? 'Henüz indirme yok'
                                : 'Filtreye uygun kayıt bulunamadı',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            all.isEmpty
                                ? 'Ana ekrandan bir link yapıştırıp kalite seçerek başlayın.'
                                : 'Farklı bir kategori veya arama kelimesi deneyin.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final rec = filtered[idx];
                      return DownloadCard(
                        record: rec,
                        onTap: () => widget.onPreview(rec),
                        onCancel: () => widget.controller.cancelDownload(rec.id),
                        onRetry: () => widget.controller.retryDownload(rec),
                        onDelete: () => widget.controller.deleteRecord(
                          rec,
                          deleteFile: true,
                        ),
                        onShare: () => widget.onShare(rec),
                        onOpenExternal: () =>
                            widget.controller.openExternal(rec),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip({required String label, required MediaKind? value}) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Geçmişi temizle'),
        content: const Text(
          'Tamamlanan ve hatalı indirme kayıtları listeden silinecek (cihazdaki dosyalar korunur).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Temizle'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.clearHistory();
    }
  }
}
