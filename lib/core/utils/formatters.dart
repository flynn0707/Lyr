/// Formats a duration as `m:ss` or `h:mm:ss`. Null or negative values show
/// `0:00`.
String formatClock(Duration? value, {bool forceHours = false}) {
  if (value == null || value.isNegative) {
    return forceHours ? '0:00:00' : '0:00';
  }
  final totalSeconds = value.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final two = seconds.toString().padLeft(2, '0');
  if (hours > 0 || forceHours) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$two';
  }
  return '$minutes:$two';
}

/// Formats the time left in a track as `-m:ss`.
String formatRemaining(Duration position, Duration total) {
  final left = total - position;
  if (left.isNegative) return '-0:00';
  return '-${formatClock(left)}';
}

/// A friendly greeting based on the hour of day (0-23).
String greetingForHour(int hour) {
  if (hour >= 5 && hour < 12) return 'Good morning';
  if (hour >= 12 && hour < 17) return 'Good afternoon';
  if (hour >= 17 && hour < 21) return 'Good evening';
  return 'Good night';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}

final RegExp _bracketed = RegExp(r'\s*[\(\[\{【][^\)\]\}】]*[\)\]\}】]');
final RegExp _featuring = RegExp(r'\s+(?:feat\.?|ft\.?|featuring|with)\s+.*$', caseSensitive: false);

/// Strips common noise from a song title before looking up lyrics, e.g.
/// "(Official Video)", "[Remastered]", "feat. Someone" and " - Radio Edit".
String cleanTrackTitle(String title) {
  var value = title.replaceAll(_bracketed, ' ');
  value = value.replaceAll(_featuring, ' ');
  final dash = value.indexOf(RegExp(r'\s+[-–—]\s+'));
  if (dash > 0) {
    final tail = value.substring(dash).toLowerCase();
    const noiseWords = [
      'official',
      'video',
      'audio',
      'lyric',
      'remaster',
      'live',
      'visualizer',
      'mv',
      'm/v',
      'hd',
      '4k',
      'radio edit',
      'edit',
      'version',
      'acoustic',
      'slowed',
      'reverb',
      'sped up',
    ];
    if (noiseWords.any(tail.contains)) {
      value = value.substring(0, dash);
    }
  }
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Strips channel noise from artist names before a lyrics lookup.
String cleanArtistForLyrics(String artist) {
  var value = artist.replaceAll(_bracketed, ' ').replaceAll(_featuring, ' ');
  value = value.replaceAll(RegExp(r'\s*[-–—]\s*Topic\s*$', caseSensitive: false), '');
  value = value.replaceAll(RegExp(r'\s+VEVO\s*$', caseSensitive: false), '');
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Turns a file name like `Daft Punk - Instant Crush.mp3` into a title and
/// artist guess.
({String title, String artist}) guessTrackFromFileName(String fileName) {
  var name = fileName.replaceAll(RegExp(r'\.[A-Za-z0-9]{2,5}$'), '');
  name = name.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final separator = RegExp(r'\s+[-–—]\s+');
  final match = separator.firstMatch(name);
  if (match != null && match.start > 0 && match.end < name.length) {
    final artist = name.substring(0, match.start).trim();
    final title = name.substring(match.end).trim();
    if (artist.isNotEmpty && title.isNotEmpty) {
      return (title: title, artist: artist);
    }
  }
  return (title: name.isEmpty ? 'Untitled' : name, artist: '');
}
