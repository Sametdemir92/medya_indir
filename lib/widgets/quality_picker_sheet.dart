import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../services/format_utils.dart';
import '../theme/app_theme.dart';

class QualityPickerSheet extends StatefulWidget {
  const QualityPickerSheet({
    super.key,
    required this.media,
    required this.onDownloadVideo,
    required this.onDownloadAudio,
    required this.onDownloadGallery,
  });

  final ExtractedMedia media;
  final ValueChanged<VideoFormatOption> onDownloadVideo;
  final ValueChanged<AudioFormatOption> onDownloadAudio;
  final ValueChanged<List<MediaGalleryItem>> onDownloadGallery;

  @override
  State<QualityPickerSheet> createState() => _QualityPickerSheetState();
}

class _QualityPickerSheetState extends State<QualityPickerSheet>
    with SingleTickerProviderStateMixin {
  int _selectedVideoIdx = 0;
  int _selectedAudioIdx = 0;
  late final Set<int> _selectedGalleryIndices;
  late int _activeTab; // 0 = video, 1 = audio, 2 = images/gallery

  bool get _isPureGallery =>
      widget.media.isCarousel ||
      (widget.media.videoFormats.isEmpty &&
          widget.media.audioFormats.isEmpty &&
          widget.media.images.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _selectedGalleryIndices = {
      for (int i = 0; i < widget.media.images.length; i++) i,
    };
    if (widget.media.videoFormats.isNotEmpty) {
      _activeTab = 0;
    } else if (widget.media.audioFormats.isNotEmpty) {
      _activeTab = 1;
    } else {
      _activeTab = 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final media = widget.media;
    final maxHeight = MediaQuery.of(context).size.height * 0.86;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: _MediaHeader(media: media),
            ),
            if (!_isPureGallery)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _SegmentedTabs(
                  activeTab: _activeTab,
                  hasVideo: media.videoFormats.isNotEmpty,
                  hasAudio: media.audioFormats.isNotEmpty,
                  imageCount: media.images.length,
                  onChanged: (idx) => setState(() => _activeTab = idx),
                ),
              ),
            if (_isPureGallery || _activeTab == 2) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                child: Row(
                  children: [
                    Text(
                      '${media.images.length} öğe • ${_selectedGalleryIndices.length} seçili',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          if (_selectedGalleryIndices.length ==
                              media.images.length) {
                            _selectedGalleryIndices.clear();
                          } else {
                            _selectedGalleryIndices
                              ..clear()
                              ..addAll(
                                List.generate(media.images.length, (i) => i),
                              );
                          }
                        });
                      },
                      child: Text(
                        _selectedGalleryIndices.length == media.images.length
                            ? 'Temizle'
                            : 'Tümünü Seç',
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: _buildBody(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: _buildActionButton(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isPureGallery || _activeTab == 2) {
      return _buildGalleryGrid(context);
    }
    if (_activeTab == 1) {
      return _buildAudioList(context);
    }
    return _buildVideoList(context);
  }

  Widget _buildVideoList(BuildContext context) {
    final videos = widget.media.videoFormats;
    return Column(
      children: List.generate(videos.length, (i) {
        final fmt = videos[i];
        final selected = _selectedVideoIdx == i;
        return _SelectableQualityTile(
          selected: selected,
          leadingIcon: Icons.videocam_rounded,
          title: fmt.label,
          subtitle: [
            fmt.resolutionText,
            fmt.codecBadge,
            if (fmt.fps > 30) '${fmt.fps} FPS',
            if (fmt.requiresMerge) 'Video + Ses',
          ].join(' • '),
          trailingText: FormatUtils.formatBytes(fmt.fileSizeBytes),
          badgeText: fmt.height >= 1080 ? 'HD' : null,
          onTap: () => setState(() => _selectedVideoIdx = i),
        );
      }),
    );
  }

  Widget _buildAudioList(BuildContext context) {
    final audios = widget.media.audioFormats;
    return Column(
      children: List.generate(audios.length, (i) {
        final fmt = audios[i];
        final selected = _selectedAudioIdx == i;
        return _SelectableQualityTile(
          selected: selected,
          leadingIcon: Icons.audiotrack_rounded,
          title: fmt.label,
          subtitle: fmt.targetFormat == 'mp3'
              ? 'FFmpeg ile yüksek kaliteli MP3 dönüşümü'
              : 'Kayıpsız doğrudan ses akışı',
          trailingText: FormatUtils.formatBytes(fmt.fileSizeBytes),
          badgeText: fmt.bitrateKbps >= 320 ? 'HQ' : null,
          onTap: () => setState(() => _selectedAudioIdx = i),
        );
      }),
    );
  }

  Widget _buildGalleryGrid(BuildContext context) {
    final items = widget.media.images;
    final scheme = Theme.of(context).colorScheme;
    if (items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Text('Bu bağlantıda indirilebilir görsel bulunamadı.'),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: items.length == 1 ? 1 : 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: items.length == 1 ? 1.4 : 0.92,
      ),
      itemBuilder: (context, idx) {
        final item = items[idx];
        final selected = _selectedGalleryIndices.contains(idx);
        return GestureDetector(
          onTap: () {
            setState(() {
              if (selected) {
                _selectedGalleryIndices.remove(idx);
              } else {
                _selectedGalleryIndices.add(idx);
              }
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? AppTheme.accentStart : scheme.outline,
                width: selected ? 2.4 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.thumbnail.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: item.thumbnail,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.broken_image_rounded, size: 32),
                    ),
                  )
                else
                  ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Icon(
                      item.isVideo
                          ? Icons.videocam_rounded
                          : Icons.image_rounded,
                      size: 36,
                    ),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: selected ? AppTheme.brandGradient : null,
                      color: selected
                          ? null
                          : Colors.black.withValues(alpha: 0.45),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 16,
                          )
                        : null,
                  ),
                ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  right: 8,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.isVideo
                                  ? Icons.videocam_rounded
                                  : Icons.photo_rounded,
                              color: Colors.white,
                              size: 12,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              item.width > 0 && item.height > 0
                                  ? '${item.width}x${item.height}'
                                  : item.ext.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionButton(BuildContext context) {
    final isGallery = _isPureGallery || _activeTab == 2;
    final canDownload = isGallery
        ? _selectedGalleryIndices.isNotEmpty
        : (_activeTab == 0
              ? widget.media.videoFormats.isNotEmpty
              : widget.media.audioFormats.isNotEmpty);

    final buttonLabel = isGallery
        ? 'Seçilenleri İndir (${_selectedGalleryIndices.length})'
        : _activeTab == 1
        ? 'Ses Olarak İndir (${widget.media.audioFormats[_selectedAudioIdx].ext.toUpperCase()})'
        : 'İndir • ${widget.media.videoFormats[_selectedVideoIdx].label}';

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: canDownload ? AppTheme.brandGradient : null,
          color: canDownload
              ? null
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: ElevatedButton.icon(
          onPressed: canDownload ? _handleDownloadPressed : null,
          icon: const Icon(Icons.download_rounded, color: Colors.white),
          label: Text(
            buttonLabel,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      ),
    );
  }

  void _handleDownloadPressed() {
    Navigator.of(context).pop();
    if (_isPureGallery || _activeTab == 2) {
      final chosen = _selectedGalleryIndices.toList()..sort();
      final items = chosen.map((i) => widget.media.images[i]).toList();
      widget.onDownloadGallery(items);
    } else if (_activeTab == 1) {
      widget.onDownloadAudio(widget.media.audioFormats[_selectedAudioIdx]);
    } else {
      widget.onDownloadVideo(widget.media.videoFormats[_selectedVideoIdx]);
    }
  }
}

class _MediaHeader extends StatelessWidget {
  const _MediaHeader({required this.media});

  final ExtractedMedia media;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final duration = FormatUtils.formatDuration(media.durationSeconds);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 96,
            height: 72,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (media.thumbnail.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: media.thumbnail,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: const Icon(Icons.movie_rounded),
                    ),
                  )
                else
                  ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: const Icon(Icons.movie_rounded),
                  ),
                if (duration.isNotEmpty)
                  Positioned(
                    right: 5,
                    bottom: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        duration,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  gradient: AppTheme.brandGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  media.platform,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                media.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              if (media.uploader.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  media.uploader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.activeTab,
    required this.hasVideo,
    required this.hasAudio,
    required this.imageCount,
    required this.onChanged,
  });

  final int activeTab;
  final bool hasVideo;
  final bool hasAudio;
  final int imageCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tabs = <({int id, String label, IconData icon})>[
      if (hasVideo) (id: 0, label: 'Video', icon: Icons.videocam_rounded),
      if (hasAudio) (id: 1, label: 'Ses', icon: Icons.headphones_rounded),
      if (imageCount > 0)
        (
          id: 2,
          label: imageCount > 1 ? 'Galeri ($imageCount)' : 'Kapak',
          icon: Icons.photo_library_rounded,
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: tabs.map((tab) {
          final active = tab.id == activeTab;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(tab.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  gradient: active ? AppTheme.brandGradient : null,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      tab.icon,
                      size: 16,
                      color: active
                          ? Colors.white
                          : scheme.onSurface.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tab.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? Colors.white
                            : scheme.onSurface.withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SelectableQualityTile extends StatelessWidget {
  const _SelectableQualityTile({
    required this.selected,
    required this.leadingIcon,
    required this.title,
    required this.subtitle,
    required this.trailingText,
    required this.onTap,
    this.badgeText,
  });

  final bool selected;
  final IconData leadingIcon;
  final String title;
  final String subtitle;
  final String trailingText;
  final String? badgeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.accentStart.withValues(alpha: 0.12)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppTheme.accentStart : scheme.outline,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected
                    ? AppTheme.accentStart
                    : scheme.onSurface.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        if (badgeText != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.accentEnd.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeText!,
                              style: const TextStyle(
                                color: AppTheme.accentEnd,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                trailingText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
