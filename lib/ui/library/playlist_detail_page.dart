import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';
import '../widgets/collection_actions.dart';
import '../widgets/playlist_name_dialog.dart';
import '../widgets/track_actions.dart';

class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});

  final String playlistId;

  Future<void> _rename(BuildContext context) async {
    final services = AppScope.read(context);
    final playlist = services.library.playlistById(playlistId);
    if (playlist == null) return;
    final name = await showPlaylistNameDialog(
      context,
      title: 'Rename playlist',
      confirmLabel: 'Save',
      initial: playlist.name,
    );
    if (name != null && name.isNotEmpty) {
      await services.library.renamePlaylist(playlistId, name);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final services = AppScope.read(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: const Text('The playlist is removed. The songs themselves are not deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed == true) {
      navigator.pop();
      await services.library.deletePlaylist(playlistId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([library, playback]),
      builder: (context, _) {
        final playlist = library.playlistById(playlistId);
        if (playlist == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.queue_music_rounded,
              title: 'Playlist not found',
              message: 'It may have been deleted.',
            ),
          );
        }
        final tracks = playlist.tracks;
        final cover = tracks.isNotEmpty ? tracks.first.artworkUrl : null;
        return Scaffold(
          appBar: AppBar(
            title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              PopupMenuButton<String>(
                tooltip: 'Playlist options',
                onSelected: (value) {
                  if (value == 'rename') _rename(context);
                  if (value == 'delete') _delete(context);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Artwork(url: cover, size: 112, radius: 22, icon: Icons.queue_music_rounded),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PLAYLIST',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            playlist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (tracks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CollectionActions(tracks: tracks),
                ),
              const SizedBox(height: 8),
              if (tracks.isEmpty)
                const EmptyState(
                  compact: true,
                  icon: Icons.playlist_add_rounded,
                  title: 'This playlist is empty',
                  message: 'Open any song\'s menu and choose "Add to playlist".',
                )
              else
                for (final track in tracks)
                  TrackTile(
                    track: track,
                    isCurrent: playback.currentTrack?.id == track.id,
                    isPlaying: playback.isPlaying,
                    onTap: () => playback.playTrack(track, context: tracks),
                    onMore: () => showTrackActions(
                      context,
                      track,
                      contextTracks: tracks,
                      onRemoveFromPlaylist: () =>
                          library.removeTrackFromPlaylist(playlistId, track.id),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
