import 'package:flutter/material.dart';
import '../services/format_utils.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = controller.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Ayarlar',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SectionLabel('İndirme Motoru (yt-dlp + FFmpeg)'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0x22FF5A36),
                    child: Icon(
                      Icons.memory_rounded,
                      color: AppTheme.accentStart,
                    ),
                  ),
                  title: const Text(
                    'Cihaz İçi Motor',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    controller.engineReady
                        ? 'Sürüm: ${controller.engineVersion}'
                        : (controller.engineError ?? 'Başlatılıyor...'),
                  ),
                  trailing: controller.updatingEngine
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : FilledButton.tonal(
                          onPressed: () async {
                            final msg = await controller.updateEngine();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            }
                          },
                          child: const Text('Güncelle'),
                        ),
                ),
                if (!controller.engineReady && controller.engineError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: controller.initEngine,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Motoru yeniden başlat'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('İndirme Tercihleri'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: settings.autoClipboardDetect,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(autoClipboardDetect: v),
                  ),
                  secondary: const Icon(Icons.content_paste_search_rounded),
                  title: const Text('Panodan otomatik algıla'),
                  subtitle: const Text(
                    'Uygulamaya dönüldüğünde kopyalanan linki öner',
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: settings.preferMp4,
                  onChanged: (v) =>
                      controller.updateSettings(settings.copyWith(preferMp4: v)),
                  secondary: const Icon(Icons.video_file_rounded),
                  title: const Text('MP4 uyumluluğunu tercih et'),
                  subtitle: const Text(
                    'Video ve ses birleştirirken MP4 formatında kaydet',
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: settings.saveToGallery,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(saveToGallery: v),
                  ),
                  secondary: const Icon(Icons.perm_media_rounded),
                  title: const Text('Doğrudan galeriye kaydet'),
                  subtitle: const Text(
                    'Videolar Movies, sesler Music, resimler Pictures klasörüne gider',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('Görünüm'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_rounded),
                    label: Text('Koyu'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_rounded),
                    label: Text('Açık'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_rounded),
                    label: Text('Sistem'),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (set) => controller.updateSettings(
                  settings.copyWith(themeMode: set.first),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _SectionLabel('Depolama ve Geçmiş'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.storage_rounded),
              title: Text(
                '${controller.downloads.length} kayıt • ${FormatUtils.formatBytes(controller.totalDownloadedBytes)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('İndirme geçmişi cihazda yerel olarak tutulur'),
              trailing: TextButton(
                onPressed: controller.downloads.any((d) => !d.isActive)
                    ? controller.clearHistory
                    : null,
                child: const Text('Temizle'),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Medyaİndir yalnızca kişisel kullanım ve indirme iznine sahip olduğunuz herkese açık içerikler içindir. Uygulama sunucusuz olarak doğrudan cihazınızda çalışır.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.72),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: AppTheme.accentEnd,
        ),
      ),
    );
  }
}
