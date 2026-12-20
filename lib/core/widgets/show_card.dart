import 'package:flutter/material.dart';

import '../../models/podcast_show.dart';
import 'artwork.dart';

/// Vertical card for a podcast show, used in horizontal shelves and grids.
class ShowCard extends StatelessWidget {
  const ShowCard({super.key, required this.show, required this.onTap, this.width = 148});

  final PodcastShow show;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              Artwork(
                url: show.artworkUrl,
                size: width - 8,
                radius: 18,
                icon: Icons.podcasts_rounded,
              ),
              const SizedBox(height: 8),
              Text(
                show.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                show.publisher.isEmpty ? (show.genre.isEmpty ? 'Podcast' : show.genre) : show.publisher,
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
