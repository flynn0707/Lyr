import 'package:flutter/material.dart';

import '../../models/track.dart';
import 'artwork.dart';

/// One row in a track list: artwork, title, subtitle and an optional trailing
/// widget (usually a "more" button).
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.onTap,
    this.onMore,
    this.isCurrent = false,
    this.isPlaying = false,
    this.subtitle,
    this.trailing,
    this.showArtwork = true,
    this.progress,
    this.isFinished = false,
    this.isDownloaded = false,
  });

  final Track track;
  final VoidCallback? onTap;
  final VoidCallback? onMore;
  final bool isCurrent;
  final bool isPlaying;
  final String? subtitle;
  final Widget? trailing;
  final bool showArtwork;

  /// 0..1 progress shown under the subtitle (used for podcast episodes).
  final double? progress;
  final bool isFinished;

  /// Shows a small "saved offline" badge when true.
  final bool isDownloaded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasProgress = progress != null && progress! > 0 && !isFinished;

    Widget? trailingWidget = trailing;
    if (trailingWidget == null && onMore != null) {
      trailingWidget = IconButton(
        icon: const Icon(Icons.more_vert_rounded),
        tooltip: 'More options',
        onPressed: onMore,
      );
    } else if (trailingWidget == null && isCurrent && isPlaying) {
      trailingWidget = Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Icon(Icons.graphic_eq_rounded, color: scheme.primary),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              if (showArtwork) ...[
                Artwork(
                  url: track.artworkUrl,
                  size: 52,
                  radius: 12,
                  icon: _iconFor(track),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                        color: isCurrent ? scheme.primary : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle ??
                          (track.isEpisode && track.description != null && track.description!.isNotEmpty
                              ? track.description!
                              : track.subtitle),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (hasProgress) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0.0, 1.0),
                          minHeight: 3,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isDownloaded)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.download_done_rounded, size: 16, color: scheme.primary),
                ),
              if (isFinished)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.check_circle_rounded, size: 18, color: scheme.primary),
                ),
              if (trailingWidget != null) trailingWidget,
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(Track track) {
    if (track.isRadio) return Icons.radio_rounded;
    if (track.isEpisode) return Icons.podcasts_rounded;
    return Icons.music_note_rounded;
  }
}
