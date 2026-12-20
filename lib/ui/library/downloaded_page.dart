import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';
import '../widgets/collection_actions.dart';
import '../widgets/track_actions.dart';

/// Songs and episodes saved on this device. They play without a connection
/// because the bootstrap track resolver swaps the remote URL for the
/// downloaded file.
class DownloadedPage extends StatelessWidget {
  const DownloadedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final downloads = services.downloads;
    final library = services.library;
    final playback = services.playback;

    return Scaffold(
      appBar: AppBar(title: const Text('Downloads')),
      body: ListenableBuilder(
        listenable: Listenable.merge([downloads, library, playback]),
        builder: (context, _) {
          final entries = downloads.downloads;
          if (entries.isEmpty) {
            return const EmptyState(
              icon: Icons.download_rounded,
              title: 'No downloads yet',
              message: 'Open any song or podcast episode\'s menu and choose "Download for offline listening". '
                  'Downloaded tracks play without a connection.',
            );
          }
          final theme = Theme.of(context);
          final tracks = entries.map((entry) => entry.track).toList();
          final totalBytes = entries.fold<int>(0, (sum, entry) => sum + entry.sizeBytes);
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Text(
                  '${entries.length} ${entries.length == 1 ? 'track' : 'tracks'} ready offline · '
                  '${formatBytes(totalBytes)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: CollectionActions(tracks: tracks),
              ),
              for (final entry in entries)
                TrackTile(
                  track: entry.track,
                  subtitle: '${formatBytes(entry.sizeBytes)} · ${entry.track.subtitle}',
                  isCurrent: playback.currentTrack?.id == entry.track.id,
                  isPlaying: playback.isPlaying,
                  isDownloaded: true,
                  onTap: () => playback.playTrack(entry.track, context: tracks),
                  onMore: () => showTrackActions(
                    context,
                    entry.track,
                    contextTracks: tracks,
                    onRemoveDownload: () => downloads.removeDownload(entry.track.id),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
