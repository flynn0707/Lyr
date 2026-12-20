import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../models/music_collection.dart';

/// Card for an album or playlist, used in the horizontal shelves on Home.
class CollectionCard extends StatelessWidget {
  const CollectionCard({super.key, required this.collection, required this.onTap, this.width = 148});

  final MusicCollection collection;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = collection.kind == CollectionKind.album
        ? Icons.album_rounded
        : Icons.queue_music_rounded;
    final subtitle = collection.subtitle.isNotEmpty
        ? collection.subtitle
        : (collection.year != null && collection.year!.isNotEmpty
            ? '${collection.kindLabel} · ${collection.year}'
            : collection.kindLabel);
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
                  Artwork(url: collection.artworkUrl, size: width - 8, radius: 18, icon: icon),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        collection.kindLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                collection.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
