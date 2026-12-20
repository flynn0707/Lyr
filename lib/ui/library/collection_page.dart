import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../data/sources/content_source.dart';
import '../../models/music_collection.dart';
import '../../models/track.dart';
import '../../state/app_scope.dart';
import '../widgets/collection_actions.dart';
import '../widgets/track_actions.dart';

/// Shows every song of an album or playlist. Tracks are loaded on demand from
/// the collection's source via `ContentSource.collectionTracks`.
class CollectionPage extends StatefulWidget {
  const CollectionPage({super.key, required this.collection});

  final MusicCollection collection;

  static Route<void> route(MusicCollection collection) =>
      MaterialPageRoute<void>(builder: (_) => CollectionPage(collection: collection));

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  Future<List<Track>>? _tracks;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _tracks = _load();
    }
  }

  Future<List<Track>> _load() {
    final services = AppScope.read(context);
    final source = services.sources.byId(widget.collection.sourceId);
    if (source == null) {
      return Future.error(const SourceException('This source is not available.'));
    }
    return source.collectionTracks(widget.collection);
  }

  String _errorText(Object? error) {
    if (error is SourceException) return error.message;
    return 'Could not load this ${widget.collection.kindLabel.toLowerCase()} right now.';
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final playback = services.playback;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final collection = widget.collection;
    final isAlbum = collection.kind == CollectionKind.album;

    return Scaffold(
      appBar: AppBar(title: Text(collection.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<List<Track>>(
        future: _tracks,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final tracks = snapshot.data ?? const <Track>[];
          final error = snapshot.error;

          final metaParts = <String>[
            if (!loading && error == null) '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}',
            if (collection.year != null && collection.year!.isNotEmpty) collection.year!,
            if (isAlbum && collection.trackCount != null) '${collection.trackCount} tracks',
          ];

          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 28),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Artwork(
                      url: collection.artworkUrl,
                      size: 124,
                      radius: 22,
                      icon: isAlbum ? Icons.album_rounded : Icons.queue_music_rounded,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            collection.kindLabel.toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            collection.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (collection.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              collection.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                          if (metaParts.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              metaParts.join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 44),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (error != null)
                EmptyState(
                  icon: isAlbum ? Icons.album_rounded : Icons.queue_music_rounded,
                  title: 'Could not load this ${collection.kindLabel.toLowerCase()}',
                  message: _errorText(error),
                  action: FilledButton.icon(
                    onPressed: () => setState(() => _tracks = _load()),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                )
              else if (tracks.isEmpty)
                EmptyState(
                  compact: true,
                  icon: isAlbum ? Icons.album_rounded : Icons.queue_music_rounded,
                  title: 'No songs here',
                  message: 'This ${collection.kindLabel.toLowerCase()} has no playable tracks right now.',
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CollectionActions(tracks: tracks),
                ),
                const SizedBox(height: 8),
                ListenableBuilder(
                  listenable: playback,
                  builder: (context, _) => Column(
                    children: [
                      for (final track in tracks)
                        TrackTile(
                          track: track,
                          isCurrent: playback.currentTrack?.id == track.id,
                          isPlaying: playback.isPlaying,
                          onTap: () => playback.playTrack(track, context: tracks),
                          onMore: () => showTrackActions(context, track, contextTracks: tracks),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
