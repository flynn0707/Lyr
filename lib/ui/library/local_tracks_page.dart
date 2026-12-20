import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../state/app_scope.dart';
import '../widgets/collection_actions.dart';
import '../widgets/track_actions.dart';

class LocalTracksPage extends StatefulWidget {
  const LocalTracksPage({super.key});

  @override
  State<LocalTracksPage> createState() => _LocalTracksPageState();
}

class _LocalTracksPageState extends State<LocalTracksPage> {
  bool _importing = false;

  Future<void> _addFiles() async {
    if (_importing) return;
    final services = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _importing = true);
    try {
      final count = await services.importLocalFiles();
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(count == 0
            ? 'No files were added.'
            : 'Added $count ${count == 1 ? 'file' : 'files'} to this device'),
      ));
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not read the selected files.')));
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('On this device'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: _importing ? null : _addFiles,
              icon: _importing
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_rounded),
              label: const Text('Add files'),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([library, playback]),
        builder: (context, _) {
          final tracks = library.localTracks;
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  kIsWeb
                      ? 'In the browser, files you add here stay available until you reload the page. '
                          'Nothing is uploaded anywhere.'
                      : 'Files you add are copied into Lyr\'s private storage, so they stay available offline.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (tracks.isEmpty)
                EmptyState(
                  icon: Icons.folder_open_rounded,
                  title: 'No audio files yet',
                  message: 'Add MP3, M4A, FLAC, WAV or OGG files from this device.',
                  action: FilledButton.icon(
                    onPressed: _importing ? null : _addFiles,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add files'),
                  ),
                )
              else ...[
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
            ],
          );
        },
      ),
    );
  }
}
