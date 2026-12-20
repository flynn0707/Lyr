import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/artwork.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/track_tile.dart';
import '../../data/sources/content_source.dart';
import '../../models/podcast_show.dart';
import '../../models/track.dart';
import '../../state/app_scope.dart';
import '../widgets/track_actions.dart';

class PodcastShowPage extends StatefulWidget {
  const PodcastShowPage({super.key, required this.show});

  final PodcastShow show;

  static Route<void> route(PodcastShow show) =>
      MaterialPageRoute<void>(builder: (_) => PodcastShowPage(show: show));

  @override
  State<PodcastShowPage> createState() => _PodcastShowPageState();
}

class _PodcastShowPageState extends State<PodcastShowPage> {
  Future<List<Track>>? _episodes;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _episodes = _load();
    }
  }

  Future<List<Track>> _load({bool force = false}) {
    final services = AppScope.read(context);
    return services.podcasts.episodesFor(widget.show, force: force);
  }

  String _errorText(Object? error) {
    if (error is SourceException) return error.message;
    return 'Could not load this show\'s episodes right now.';
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final library = services.library;
    final playback = services.playback;
    final downloads = services.downloads;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final show = widget.show;

    return Scaffold(
      appBar: AppBar(
        title: Text(show.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: FutureBuilder<List<Track>>(
        future: _episodes,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final episodes = snapshot.data ?? const <Track>[];
          final error = snapshot.error;

          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 32),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Artwork(url: show.artworkUrl, size: 112, radius: 20, icon: Icons.podcasts_rounded),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            show.title,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (show.publisher.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              show.publisher,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          if (show.genre.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              show.genre,
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
                            ),
                          ],
                          const SizedBox(height: 10),
                          ListenableBuilder(
                            listenable: library,
                            builder: (context, _) {
                              final subscribed = library.isPodcastSubscribed(show.id);
                              if (subscribed) {
                                return OutlinedButton.icon(
                                  onPressed: () => library.togglePodcastSubscription(show),
                                  icon: const Icon(Icons.check_rounded),
                                  label: const Text('Subscribed'),
                                );
                              }
                              return FilledButton.icon(
                                onPressed: () => library.togglePodcastSubscription(show),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Subscribe'),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 44),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (error != null)
                EmptyState(
                  icon: Icons.podcasts_rounded,
                  title: 'Could not load episodes',
                  message: _errorText(error),
                  action: FilledButton.icon(
                    onPressed: () => setState(() => _episodes = _load(force: true)),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                )
              else if (episodes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    'Episodes (${episodes.length})',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                for (final episode in episodes)
                  ListenableBuilder(
                    listenable: Listenable.merge([library, playback, downloads]),
                    builder: (context, _) {
                      final progress = library.episodeProgress(episode.id);
                      double? fraction;
                      if (progress != null &&
                          progress.duration != null &&
                          progress.duration!.inMilliseconds > 0) {
                        fraction = progress.position.inMilliseconds /
                            progress.duration!.inMilliseconds;
                      }
                      final durationText = episode.duration != null && episode.duration! > Duration.zero
                          ? formatClock(episode.duration)
                          : null;
                      final description = episode.description?.trim();
                      final subtitle = [
                        if (durationText != null) durationText,
                        if (description != null && description.isNotEmpty) description,
                      ].join(' · ');
                      return TrackTile(
                        track: episode,
                        showArtwork: false,
                        subtitle: subtitle.isEmpty ? episode.subtitle : subtitle,
                        isCurrent: playback.currentTrack?.id == episode.id,
                        isPlaying: playback.isPlaying,
                        progress: fraction,
                        isFinished: progress?.isFinished ?? false,
                        isDownloaded: downloads.isDownloaded(episode.id),
                        onTap: () => playback.playTrack(episode, context: episodes),
                        onMore: () => showTrackActions(context, episode, contextTracks: episodes),
                      );
                    },
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
