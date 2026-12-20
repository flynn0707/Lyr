import 'package:flutter/material.dart';

import '../../core/widgets/artwork.dart';
import '../../state/app_scope.dart';
import '../player/player_page.dart';

/// Persistent compact player shown above the navigation bar / at the bottom
/// of the rail layout. Hidden when nothing is queued.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final playback = services.playback;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final track = playback.currentTrack;
        if (track == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final duration = playback.duration;
        final position = playback.position;
        final progress = (!playback.isLive && duration > Duration.zero)
            ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
            : null;

        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
          child: Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => PlayerPage.open(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                    child: Row(
                      children: [
                        Artwork(
                          url: track.artworkUrl,
                          size: 44,
                          radius: 10,
                          icon: track.isRadio
                              ? Icons.radio_rounded
                              : (track.isEpisode
                                  ? Icons.podcasts_rounded
                                  : Icons.music_note_rounded),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                playback.isBuffering ? 'Buffering…' : track.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (playback.isBuffering)
                          const Padding(
                            padding: EdgeInsets.all(10),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            ),
                          )
                        else
                          IconButton(
                            icon: Icon(
                              playback.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            ),
                            iconSize: 30,
                            tooltip: playback.isPlaying ? 'Pause' : 'Play',
                            onPressed: playback.togglePlayPause,
                          ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded),
                          iconSize: 28,
                          tooltip: 'Next',
                          onPressed: playback.next,
                        ),
                      ],
                    ),
                  ),
                  if (progress != null)
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 2.5,
                      backgroundColor: Colors.transparent,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
