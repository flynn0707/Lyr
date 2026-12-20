import 'package:flutter/material.dart';

import '../../core/widgets/app_sheet.dart';
import '../../models/track.dart';
import '../../state/app_scope.dart';
import 'playlist_name_dialog.dart';

/// Bottom sheet that adds [track] to an existing playlist or a new one.
Future<void> showAddToPlaylistSheet(BuildContext context, Track track) {
  final services = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  return showAppSheet<void>(context, (sheetContext) {
    final library = services.library;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final playlists = library.playlists;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Add to playlist',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(Icons.add_rounded, color: scheme.onPrimaryContainer),
                  ),
                  title: const Text('New playlist'),
                  onTap: () async {
                    final name = await showPlaylistNameDialog(sheetContext);
                    if (name == null || name.isEmpty) return;
                    final playlist = await library.createPlaylist(name);
                    final added = await library.addTrackToPlaylist(playlist.id, track);
                    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                    messenger.showSnackBar(SnackBar(
                      content: Text(added
                          ? 'Added to "${playlist.name}"'
                          : 'Already in "${playlist.name}"'),
                    ));
                  },
                ),
                if (playlists.isNotEmpty) const Divider(indent: 16, endIndent: 16),
                if (playlists.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    child: Text(
                      'No playlists yet. Create one above.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      children: [
                        for (final playlist in playlists)
                          ListTile(
                            leading: const Icon(Icons.queue_music_rounded),
                            title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              '${playlist.tracks.length} ${playlist.tracks.length == 1 ? 'song' : 'songs'}',
                            ),
                            trailing: playlist.tracks.any((item) => item.id == track.id)
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () async {
                              final added = await library.addTrackToPlaylist(playlist.id, track);
                              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                              messenger.showSnackBar(SnackBar(
                                content: Text(added
                                    ? 'Added to "${playlist.name}"'
                                    : 'Already in "${playlist.name}"'),
                              ));
                            },
                          ),
                      ],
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
