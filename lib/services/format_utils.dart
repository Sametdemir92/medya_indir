class FormatUtils {
  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"\x27()]+',
    caseSensitive: false,
  );

  static String? extractFirstUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = _urlRegex.firstMatch(raw.trim());
    if (match == null) return null;
    var url = match.group(0)!;
    while (url.endsWith('.') || url.endsWith(',') || url.endsWith(';')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static bool isValidHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.contains('.');
  }

  static String detectPlatformName(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return 'YouTube';
    }
    if (lower.contains('instagram.com')) return 'Instagram';
    if (lower.contains('tiktok.com')) return 'TikTok';
    if (lower.contains('twitter.com') || lower.contains('x.com')) return 'X';
    if (lower.contains('facebook.com') || lower.contains('fb.watch')) {
      return 'Facebook';
    }
    if (lower.contains('reddit.com') || lower.contains('redd.it')) {
      return 'Reddit';
    }
    if (lower.contains('pinterest.') || lower.contains('pin.it')) {
      return 'Pinterest';
    }
    if (lower.contains('vimeo.com')) return 'Vimeo';
    if (lower.contains('twitch.tv')) return 'Twitch';
    if (lower.contains('soundcloud.com')) return 'SoundCloud';
    return 'Web';
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return 'Boyut belirsiz';
    const kb = 1024.0;
    const mb = kb * 1024.0;
    const gb = mb * 1024.0;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / kb).toStringAsFixed(0)} KB';
  }

  static String formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  static String formatEta(int seconds) {
    if (seconds < 0) return '';
    if (seconds == 0) return 'Neredeyse bitti';
    if (seconds < 60) return '${seconds}sn kaldı';
    final min = seconds ~/ 60;
    final sec = seconds % 60;
    return '${min}dk ${sec}sn kaldı';
  }
}
