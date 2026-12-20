import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../models/track.dart';

/// Square card used in horizontal shelves on Home.
class TrackCard extends StatelessWidget {
  const TrackCard({
    super.key,
    required this.track,
    required this.onTap,
    required this.onMore,
    this.width = 148,
  });

  final Track track;
  final VoidCallback onTap;
  final VoidCallback onMore;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = track.isRadio
        ? Icons.radio_rounded
        : (track.isEpisode ? Icons.podcasts_rounded : Icons.music_note_rounded);
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Artwork(url: track.artworkUrl, size: width - 8, radius: 18, icon: icon),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: IconButton(
                      onPressed: onMore,
                      tooltip: 'More options',
                      icon: const Icon(Icons.more_horiz_rounded, size: 20),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: 0.55),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(32, 32),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                track.isRadio ? track.artist : (track.artist.isEmpty ? track.subtitle : track.artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
