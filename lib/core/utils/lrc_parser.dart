import '../../models/lyrics.dart';

/// Parses LRC (timed lyrics) or plain text into [Lyrics].
///
/// Supports `[mm:ss]`, `[mm:ss.xx]`, `[mm:ss.xxx]`, several timestamps on one
/// line, the `[offset:ms]` tag, inline word timings (`<mm:ss.xx>`) which are
/// stripped for line display, and falls back to plain text when no timestamps
/// are present.
Lyrics parseLyrics(String raw, {String source = ''}) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final rawLines = normalized.split('\n');

  var offsetMs = 0;
  for (final line in rawLines) {
    final match = RegExp(r'^\[offset:\s*([+-]?\d+)\s*\]\s*$', caseSensitive: false)
        .firstMatch(line.trim());
    if (match != null) offsetMs = int.tryParse(match.group(1)!) ?? 0;
  }

  final entries = <LyricLine>[];
  final plainLines = <String>[];

  for (final rawLine in rawLines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (_metadataTag.hasMatch(line)) continue;

    final stamps = <Duration>[];
    var cursor = 0;
    while (cursor < line.length) {
      final match = _timeTag.matchAsPrefix(line, cursor);
      if (match == null) break;
      stamps.add(_stampToDuration(match, offsetMs));
      cursor = match.end;
    }
    if (stamps.isEmpty) {
      plainLines.add(_cleanInlineTags(line));
      continue;
    }

    final text = _cleanInlineTags(line.substring(cursor));
    if (text.isEmpty) continue;
    for (final stamp in stamps) {
      entries.add(LyricLine(time: stamp, text: text));
    }
  }

  final plain = plainLines.where((line) => line.isNotEmpty).join('\n').trim();
  if (entries.isNotEmpty) {
    entries.sort((a, b) => a.time.compareTo(b.time));
    return Lyrics(
      synced: entries,
      plain: plain.isEmpty ? null : plain,
      source: source,
    );
  }
  return Lyrics(plain: plain.isEmpty ? null : plain, source: source);
}

final RegExp _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final RegExp _metadataTag =
    RegExp(r'^\[(ar|ti|al|by|re|ve|length|offset|lang|tool|au|al):[^\]]*\]$', caseSensitive: false);
final RegExp _inlineWordTag = RegExp(r'<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>');
final RegExp _emptyInlineTags = RegExp(r'\[\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?\]');

String _cleanInlineTags(String text) {
  return text
      .replaceAll(_inlineWordTag, '')
      .replaceAll(_emptyInlineTags, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

Duration _stampToDuration(Match match, int offsetMs) {
  final minutes = int.parse(match.group(1)!);
  final seconds = int.parse(match.group(2)!);
  final fraction = match.group(3);
  var millis = 0;
  if (fraction != null) {
    switch (fraction.length) {
      case 1:
        millis = int.parse(fraction) * 100;
      case 2:
        millis = int.parse(fraction) * 10;
      default:
        millis = int.parse(fraction.substring(0, 3));
    }
  }
  final total = minutes * 60000 + seconds * 1000 + millis - offsetMs;
  return Duration(milliseconds: total < 0 ? 0 : total);
}

/// Index of the line that should be highlighted at [position], or -1 before
/// the first line. Uses binary search so it is cheap to call every frame.
int activeLyricIndex(List<LyricLine> lines, Duration position) {
  var low = 0;
  var high = lines.length - 1;
  var result = -1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (lines[mid].time <= position) {
      result = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return result;
}
