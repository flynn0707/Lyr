import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';
import '../widgets/collection_actions.dart';
import '../widgets/track_actions.dart';

class LikedPage extends StatelessWidget {
  const LikedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    return Scaffold(
      appBar: AppBar(title: const Text('Liked songs')),
      body: ListenableBuilder(
        listenable: Listenable.merge([library, playback]),
        builder: (context, _) {
          final tracks = library.likedTracks;
          if (tracks.isEmpty) {
            return const EmptyState(
              icon: Icons.favorite_border_rounded,
              title: 'No liked songs yet',
              message: 'Tap the heart on any song to keep it here.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: CollectionActions(tracks: tracks),
              ),
              for (final track in tracks)
                TrackTile(
                  track: track,
                  isCurrent: playback.currentTrack?.id == track.id,
                  isPlaying: playback.isPlaying,
                  onTap: () => playback.playTrack(track, context: tracks),
                  onMore: () => showTrackActions(context, track, contextTracks: tracks),
                ),
            ],
          );
        },
      ),
    );
  }
}
