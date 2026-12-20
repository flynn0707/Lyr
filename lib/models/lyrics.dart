/// A single timed lyric line.
class LyricLine {
  const LyricLine({required this.time, required this.text});

  final Duration time;
  final String text;
}

/// Lyrics for a track: either synced lines, plain text, or both.
class Lyrics {
  const Lyrics({
    this.synced = const [],
    this.plain,
    this.instrumental = false,
    this.source = '',
  });

  final List<LyricLine> synced;
  final String? plain;
  final bool instrumental;
  final String source;

  bool get hasSynced => synced.isNotEmpty;
  bool get hasPlain => plain != null && plain!.trim().isNotEmpty;
  bool get isEmpty => !hasSynced && !hasPlain && !instrumental;
}
