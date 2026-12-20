import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';
import '../widgets/track_actions.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  Future<void> _confirmClear(BuildContext context) async {
    final services = AppScope.read(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear listening history?'),
        content: const Text('This removes every song from your "Recently played" list on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed == true) await services.library.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recently played'),
        actions: [
          ListenableBuilder(
            listenable: library,
            builder: (context, _) {
              if (library.history.isEmpty) return const SizedBox.shrink();
              return TextButton(
                onPressed: () => _confirmClear(context),
                child: const Text('Clear'),
              );
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([library, playback]),
        builder: (context, _) {
          final history = library.history;
          if (history.isEmpty) {
            return const EmptyState(
              icon: Icons.history_rounded,
              title: 'Nothing played yet',
              message: 'Songs, stations and episodes you play show up here.',
            );
          }
          final tracks = history.map((entry) => entry.track).toList();
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            itemCount: history.length,
            itemBuilder: (context, index) {
              final track = history[index].track;
              return TrackTile(
                track: track,
                isCurrent: playback.currentTrack?.id == track.id,
                isPlaying: playback.isPlaying,
                onTap: () => playback.playTrack(track, context: tracks),
                onMore: () => showTrackActions(context, track, contextTracks: tracks),
              );
            },
          );
        },
      ),
    );
  }
}
