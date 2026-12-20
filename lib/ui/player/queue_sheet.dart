import 'package:flutter/material.dart';

import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';

/// Bottom sheet listing the whole play queue. Tap a row to jump to it.
Future<void> showQueueSheet(BuildContext context) {
  final services = AppScope.read(context);
  return showAppSheet<void>(context, (sheetContext) {
    final playback = services.playback;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: playback,
        builder: (context, _) {
          final theme = Theme.of(context);
          final queue = playback.queue;
          final current = playback.currentIndex;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Queue',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${queue.length} ${queue.length == 1 ? 'track' : 'tracks'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (queue.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                    child: Text(
                      'Nothing in the queue yet. Play a song, station or episode to start one.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                      itemCount: queue.length,
                      itemBuilder: (context, index) {
                        final track = queue[index];
                        final isCurrent = index == current;
                        return TrackTile(
                          track: track,
                          isCurrent: isCurrent,
                          isPlaying: playback.isPlaying,
                          subtitle: isCurrent ? 'Playing now · ${track.subtitle}' : null,
                          trailing: isCurrent
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Icon(
                                    Icons.graphic_eq_rounded,
                                    color: theme.colorScheme.primary,
                                  ),
                                )
                              : null,
                          onTap: () => playback.jumpTo(index),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  });
}
