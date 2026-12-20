import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../core/utils/lrc_parser.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/services/lyrics_service.dart';
import '../../models/lyrics.dart';
import '../../models/track.dart';
import '../../state/app_scope.dart';
import '../../state/app_services.dart';

/// Opens the synced-lyrics bottom sheet for [track].
Future<void> showLyricsSheet(BuildContext context, Track track) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: LyricsSheet(track: track),
    ),
  );
}

class LyricsSheet extends StatefulWidget {
  const LyricsSheet({super.key, required this.track});

  final Track track;

  @override
  State<LyricsSheet> createState() => _LyricsSheetState();
}

class _LyricsSheetState extends State<LyricsSheet> {
  bool _started = false;
  bool _loading = true;
  Object? _error;
  Lyrics? _lyrics;
  int _activeIndex = -1;
  bool _autoScroll = true;
  Timer? _userScrollTimer;
  final Map<int, GlobalKey> _lineKeys = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _userScrollTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    final services = AppScope.read(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final lyrics = await services.lyrics.forTrack(widget.track, refresh: refresh);
      if (!mounted) return;
      setState(() {
        _lyrics = lyrics;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _onUserScroll() {
    _autoScroll = false;
    _userScrollTimer?.cancel();
    _userScrollTimer = Timer(const Duration(seconds: 4), () {
      _autoScroll = true;
      _scrollToActive();
    });
  }

  void _scrollToActive() {
    if (!mounted || !_autoScroll || _activeIndex < 0) return;
    final lineContext = _lineKeys[_activeIndex]?.currentContext;
    if (lineContext == null) return;
    Scrollable.ensureVisible(
      lineContext,
      alignment: 0.36,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lyrics',
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${widget.track.title} · ${widget.track.artist}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Reload lyrics',
                onPressed: _loading ? null : () => _load(refresh: true),
              ),
            ],
          ),
        ),
        const Divider(indent: 16, endIndent: 16),
        Expanded(child: _buildContent(context, services)),
      ],
    );
  }

  Widget _buildContent(BuildContext context, AppServices services) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.lyrics_outlined,
        title: 'Lyrics unavailable',
        message: _error is LyricsException
            ? (_error as LyricsException).message
            : 'Could not load lyrics right now.',
        action: FilledButton.icon(
          onPressed: () => _load(refresh: true),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      );
    }
    final lyrics = _lyrics;
    if (lyrics == null) {
      return const EmptyState(
        icon: Icons.lyrics_outlined,
        title: 'No lyrics found',
        message: 'The LRCLIB community database doesn\'t have lyrics for this track yet.',
      );
    }
    if (lyrics.instrumental) {
      return const EmptyState(
        icon: Icons.music_note_rounded,
        title: 'Instrumental',
        message: 'This track has no lyrics.',
      );
    }

    if (lyrics.hasSynced) {
      final lines = lyrics.synced;
      return ListenableBuilder(
        listenable: services.playback,
        builder: (context, _) {
          final playback = services.playback;
          final active = activeLyricIndex(lines, playback.position);
          if (active != _activeIndex) {
            _activeIndex = active;
            if (_lineKeys.containsKey(active)) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive());
            }
          }
          return NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              if (notification.direction != ScrollDirection.idle) _onUserScroll();
              return false;
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 48),
              child: Column(
                children: [
                  for (var i = 0; i < lines.length; i++)
                    _LyricLine(
                      key: _lineKeys.putIfAbsent(i, GlobalKey.new),
                      text: lines[i].text,
                      active: i == active,
                      onTap: widget.track.isLive
                          ? null
                          : () => playback.seek(lines[i].time),
                    ),
                  const SizedBox(height: 18),
                  Text(
                    'Lyrics via ${lyrics.source}',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            lyrics.plain ?? '',
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
          ),
          const SizedBox(height: 18),
          Text(
            'Lyrics via ${lyrics.source}',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _LyricLine extends StatelessWidget {
  const _LyricLine({super.key, required this.text, required this.active, this.onTap});

  final String text;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: SizedBox(
          width: double.infinity,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            textAlign: TextAlign.center,
            style: (active
                    ? theme.textTheme.titleLarge!.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      )
                    : theme.textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
                      ))
                .copyWith(height: 1.35),
            child: Text(text, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
