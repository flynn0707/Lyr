import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../state/app_scope.dart';

/// "Play all" and "Shuffle" buttons for a list of tracks.
class CollectionActions extends StatelessWidget {
  const CollectionActions({super.key, required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final playback = AppScope.read(context).playback;
    final enabled = tracks.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: enabled ? () => playback.playAll(tracks) : null,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Play all'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: enabled ? () => playback.playAll(tracks, shuffle: true) : null,
            icon: const Icon(Icons.shuffle_rounded),
            label: const Text('Shuffle'),
          ),
        ),
      ],
    );
  }
}
