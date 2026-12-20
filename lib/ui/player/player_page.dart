import 'dart:math' as math;

import 'package:flutter/material.dart' hide RepeatMode;

import '../../config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/artwork.dart';
import '../../core/widgets/empty_state.dart';
import '../../models/track.dart';
import '../../playback/play_queue.dart';
import '../../playback/playback_controller.dart';
import '../../state/app_scope.dart';
import '../../state/app_services.dart';
import '../widgets/track_actions.dart';
import 'lyrics_sheet.dart';
import 'queue_sheet.dart';
import 'equalizer_sheet.dart';
import 'sleep_timer_sheet.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  static Route<void> route() {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, animation, __) => const PlayerPage(),
      transitionsBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
  }

  static void open(BuildContext context) => Navigator.of(context).push(route());

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final playback = services.playback;
    final library = services.library;

    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final track = playback.currentTrack;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        if (track == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.music_note_rounded,
              title: 'Nothing playing',
              message: 'Pick a song, station or episode to start listening.',
            ),
          );
        }

        final isLive = playback.isLive;
        final duration = playback.duration;
        final maxMs = duration.inMilliseconds.toDouble();
        final hasSeek = !isLive && maxMs > 0;
        final position = playback.position;
        final posMs = (_dragValue ?? position.inMilliseconds.toDouble())
            .clamp(0.0, hasSeek ? maxMs : 1.0)
            .toDouble();
        final shownPosition = Duration(milliseconds: posMs.round());

        final artistLine = track.artist.isEmpty ? track.subtitle : track.artist;

        return Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.primaryContainer.withValues(alpha: 0.55),
                  scheme.surface,
                  scheme.surface,
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final artSize = math
                      .min(math.min(constraints.maxWidth - 80, constraints.maxHeight * 0.40), 340.0)
                      .clamp(120.0, 340.0);
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
                              tooltip: 'Close player',
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    'NOW PLAYING',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      letterSpacing: 1.4,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _sourceLabel(services, track),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.equalizer_rounded),
                              tooltip: 'Equalizer',
                              onPressed: () => showEqualizerSheet(context),
                            ),
                            IconButton(
                              icon: const Icon(Icons.more_vert_rounded),
                              tooltip: 'Track options',
                              onPressed: () => showTrackActions(
                                context,
                                track,
                                contextTracks: playback.queue.isEmpty ? null : playback.queue,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                          child: Column(
                            children: [
                              const SizedBox(height: 6),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(28),
                                  boxShadow: [
                                    BoxShadow(
                                      color: scheme.primary.withValues(alpha: 0.22),
                                      blurRadius: 44,
                                      offset: const Offset(0, 18),
                                    ),
                                  ],
                                ),
                                child: Artwork(
                                  url: track.artworkUrl,
                                  size: artSize,
                                  radius: 28,
                                  icon: track.isRadio
                                      ? Icons.radio_rounded
                                      : (track.isEpisode
                                          ? Icons.podcasts_rounded
                                          : Icons.music_note_rounded),
                                ),
                              ),
                              const SizedBox(height: 26),
                              Text(
                                track.title,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (isLive) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: scheme.error,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'LIVE',
                                        style: theme.textTheme.labelSmall?.copyWith(
                                          color: scheme.onError,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Flexible(
                                    child: Text(
                                      artistLine,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (hasSeek) ...[
                                Slider(
                                  value: posMs,
                                  max: maxMs,
                                  onChanged: (value) => setState(() => _dragValue = value),
                                  onChangeEnd: (value) {
                                    setState(() => _dragValue = null);
                                    playback.seek(Duration(milliseconds: value.round()));
                                  },
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        formatClock(shownPosition),
                                        style: theme.textTheme.labelMedium?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      Text(
                                        formatRemaining(shownPosition, duration),
                                        style: theme.textTheme.labelMedium?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else if (isLive)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Text(
                                    track.description?.isNotEmpty == true
                                        ? 'Live stream · ${track.description}'
                                        : 'Live stream · no seeking',
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  IconButton(
                                    icon: Icon(playback.shuffleEnabled
                                        ? Icons.shuffle_on_rounded
                                        : Icons.shuffle_rounded),
                                    color: playback.shuffleEnabled ? scheme.primary : null,
                                    iconSize: 26,
                                    tooltip: playback.shuffleEnabled ? 'Shuffle on' : 'Shuffle off',
                                    onPressed: playback.toggleShuffle,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.skip_previous_rounded),
                                    iconSize: 42,
                                    tooltip: 'Previous',
                                    onPressed: playback.previous,
                                  ),
                                  _PlayButton(playback: playback),
                                  IconButton(
                                    icon: const Icon(Icons.skip_next_rounded),
                                    iconSize: 42,
                                    tooltip: 'Next',
                                    onPressed: playback.next,
                                  ),
                                  IconButton(
                                    icon: Icon(playback.repeatMode == RepeatMode.one
                                        ? Icons.repeat_one_rounded
                                        : Icons.repeat_rounded),
                                    color: playback.repeatMode != RepeatMode.off ? scheme.primary : null,
                                    iconSize: 26,
                                    tooltip: switch (playback.repeatMode) {
                                      RepeatMode.off => 'Repeat off',
                                      RepeatMode.all => 'Repeat all',
                                      RepeatMode.one => 'Repeat one',
                                    },
                                    onPressed: playback.cycleRepeat,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ListenableBuilder(
                                    listenable: library,
                                    builder: (context, _) {
                                      final selected = track.isRadio
                                          ? library.isRadioFavorite(track.id)
                                          : library.isLiked(track.id);
                                      return IconButton(
                                        icon: Icon(selected
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded),
                                        color: selected ? scheme.primary : null,
                                        tooltip: selected ? 'Remove from favourites' : 'Add to favourites',
                                        onPressed: () => track.isRadio
                                            ? library.toggleRadioFavorite(track)
                                            : library.toggleLike(track),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.lyrics_outlined),
                                    tooltip: 'Lyrics',
                                    onPressed: () => showLyricsSheet(context, track),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.queue_music_rounded),
                                    tooltip: 'Queue',
                                    onPressed: () => showQueueSheet(context),
                                  ),
                                  IconButton(
                                    icon: Icon(playback.hasSleepTimer
                                        ? Icons.bedtime_rounded
                                        : Icons.bedtime_outlined),
                                    color: playback.hasSleepTimer ? scheme.primary : null,
                                    tooltip: 'Sleep timer',
                                    onPressed: () => showSleepTimerSheet(context),
                                  ),
                                  PopupMenuButton<double>(
                                    enabled: !isLive,
                                    tooltip: 'Playback speed',
                                    onSelected: playback.setSpeed,
                                    itemBuilder: (_) => [
                                      for (final option in AppConfig.speedOptions)
                                        PopupMenuItem<double>(
                                          value: option,
                                          child: Text('${formatSpeed(option)}×'),
                                        ),
                                    ],
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                      child: Text(
                                        '${formatSpeed(playback.speed)}×',
                                        style: theme.textTheme.labelLarge?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: isLive ? scheme.onSurfaceVariant : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (track.isEpisode &&
                                  track.description != null &&
                                  track.description!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    track.description!,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  String _sourceLabel(AppServices services, Track track) {
    if (track.isRadio) return 'Live radio';
    final source = services.sources.byId(track.sourceId);
    return source?.name ?? AppConfig.appName;
  }
}

String formatSpeed(double speed) =>
    speed == speed.roundToDouble() ? speed.toStringAsFixed(0) : speed.toString();

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playback});

  final PlaybackController playback;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final busy = playback.isBuffering;
    return Material(
      color: scheme.primary,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: playback.togglePlayPause,
        child: SizedBox(
          width: 74,
          height: 74,
          child: Center(
            child: busy
                ? SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 3, color: scheme.onPrimary),
                  )
                : Icon(
                    playback.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 42,
                    color: scheme.onPrimary,
                  ),
          ),
        ),
      ),
    );
  }
}
