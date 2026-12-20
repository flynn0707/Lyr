import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import 'play_queue.dart';

/// Owns the audio player and the play queue. Extends audio_service's
/// [BaseAudioHandler] so the same object drives the Android media notification,
/// lock-screen controls and headset buttons.
class MusicAudioHandler extends BaseAudioHandler with SeekHandler {
  MusicAudioHandler({AudioPlayer? player, AudioPipeline? audioPipeline})
      : _player = player ?? AudioPlayer(audioPipeline: audioPipeline) {
    _wirePlayer();
  }

  final AudioPlayer _player;

  /// Optional hook (set by the app) to refresh expiring stream URLs.
  Future<Track> Function(Track track)? trackResolver;

  /// Optional last-resort hook. When a track fails to load and its source
  /// supports it (JioSaavn), this returns a playable replacement track (the
  /// same song found on YouTube) that is swapped in without stopping the queue.
  Future<Track?> Function(Track track)? fallbackResolver;

  final List<Track> _tracks = [];
  PlayOrder? _order;
  RepeatMode _repeat = RepeatMode.off;
  bool _shuffle = false;
  bool _hasLoadedSource = false;
  bool _disposed = false;
  bool _fallbackInProgress = false;
  String? _fallbackTriedTrackId;
  int _loadGeneration = 0;
  Duration _pendingResume = Duration.zero;
  DateTime _lastPositionBroadcast = DateTime.fromMillisecondsSinceEpoch(0);
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  final ValueNotifier<List<Track>> queueNotifier = ValueNotifier(const []);
  final ValueNotifier<int> indexNotifier = ValueNotifier(-1);
  final ValueNotifier<String?> errorNotifier = ValueNotifier(null);
  final ValueNotifier<RepeatMode> repeatNotifier = ValueNotifier(RepeatMode.off);
  final ValueNotifier<bool> shuffleNotifier = ValueNotifier(false);
  final ValueNotifier<double> speedNotifier = ValueNotifier(1.0);

  /// Incremented whenever a track finishes by itself and the queue moves on.
  /// Used for "sleep at the end of this track".
  final ValueNotifier<int> autoAdvanceTicker = ValueNotifier(0);

  List<Track> get tracks => List.unmodifiable(_tracks);
  Duration get position => _player.position;
  Duration get bufferedPosition => _player.bufferedPosition;
  double get speed => _player.speed;
  bool get playing => _player.playing;
  Stream<Duration> get positionStream => _player.positionStream;
  Duration? get mediaDuration => _player.duration;

  /// Saved position waiting for the first [play] after [restoreQueue].
  Duration get pendingResume => _pendingResume;

  Track? get currentTrack {
    final index = indexNotifier.value;
    if (index < 0 || index >= _tracks.length) return null;
    return _tracks[index];
  }

  void _wirePlayer() {
    _subscriptions.add(_player.playerStateStream.listen((state) {
      if (_disposed) return;
      _broadcastState();
      if (state.processingState == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    }));
    _subscriptions.add(_player.positionStream.listen((_) {
      if (_disposed || !_player.playing) return;
      final now = DateTime.now();
      if (now.difference(_lastPositionBroadcast).inMilliseconds >= 500) {
        _broadcastState();
      }
    }));
    _subscriptions.add(_player.playbackEventStream.listen(
      (_) => _broadcastState(),
      onError: (Object error, StackTrace stackTrace) {
        if (_disposed) return;
        final track = currentTrack;
        if (track != null && _hasLoadedSource) {
          _handleLoadFailure(_loadGeneration, track, error);
        } else {
          errorNotifier.value = _friendlyError(error);
          _broadcastState();
        }
      },
    ));
  }

  String _friendlyError(Object error) {
    if (error is PlayerException) {
      final message = error.message?.trim();
      if (message != null && message.isNotEmpty) return 'Could not play this track: $message';
      return 'Could not play this track (code ${error.code}).';
    }
    if (error is TimeoutException) return 'The stream took too long to respond.';
    return 'Could not play this track. The stream may be offline or in an unsupported format.';
  }

  void _broadcastState() {
    if (_disposed) return;
    _lastPositionBroadcast = DateTime.now();
    final state = _player.playerState;
    final processing = switch (state.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.buffering,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (state.playing && state.processingState != ProcessingState.completed)
          MediaControl.pause
        else
          MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      systemActions: const {MediaAction.seek},
      processingState: processing,
      playing: state.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: indexNotifier.value >= 0 ? indexNotifier.value : null,
      repeatMode: switch (_repeat) {
        RepeatMode.off => AudioServiceRepeatMode.none,
        RepeatMode.all => AudioServiceRepeatMode.all,
        RepeatMode.one => AudioServiceRepeatMode.one,
      },
      shuffleMode: _shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    ));
  }

  void _syncQueue() {
    queueNotifier.value = List.unmodifiable(_tracks);
    queue.add(_tracks.map((track) => track.toMediaItem()).toList());
  }

  void _indexChanged() {
    indexNotifier.value = _order?.currentIndex ?? -1;
    _syncQueue();
  }

  // ---- Queue control -------------------------------------------------------

  /// Replaces the queue with [tracks] and starts playing at [startIndex].
  Future<void> playTracks(
    List<Track> tracks, {
    int startIndex = 0,
    bool shuffle = false,
    Duration? startPosition,
  }) async {
    if (tracks.isEmpty) return;
    _tracks
      ..clear()
      ..addAll(tracks);
    final start = startIndex.clamp(0, tracks.length - 1);
    _order = PlayOrder(length: tracks.length, current: start, shuffle: shuffle);
    _shuffle = shuffle;
    shuffleNotifier.value = shuffle;
    _pendingResume = startPosition ?? Duration.zero;
    _hasLoadedSource = false;
    _fallbackTriedTrackId = null;
    _fallbackInProgress = false;
    _indexChanged();
    await _loadCurrent(autoPlay: true, startAt: _pendingResume);
  }

  Future<void> _loadCurrent({required bool autoPlay, Duration? startAt}) async {
    final order = _order;
    if (order == null || order.isEmpty || _tracks.isEmpty) return;
    final generation = ++_loadGeneration;
    final index = order.currentIndex;
    var track = _tracks[index];

    final resolver = trackResolver;
    if (resolver != null) {
      try {
        track = await resolver(track);
      } catch (error) {
        if (generation == _loadGeneration && !_disposed) {
          _handleLoadFailure(generation, _tracks[index], error);
        }
        return;
      }
      if (generation != _loadGeneration || _disposed) return;
      _tracks[index] = track;
    }

    errorNotifier.value = null;
    indexNotifier.value = index;
    final item = track.toMediaItem();
    mediaItem.add(item);
    _syncQueue();

    try {
      _hasLoadedSource = true;
      await _player.setAudioSource(
        AudioSource.uri(Uri.parse(track.uri), tag: item),
        // Only pass a position when resuming; live streams and fresh tracks
        // start from the beginning without any seek.
        initialPosition: (startAt != null && startAt > Duration.zero) ? startAt : null,
        preload: true,
      );
      if (generation != _loadGeneration || _disposed) return;
      _pendingResume = Duration.zero;
      _broadcastState();
      if (autoPlay) _startPlayback(generation);
    } catch (error) {
      if (generation != _loadGeneration || _disposed) return;
      _handleLoadFailure(generation, track, error);
    }
  }

  /// Called whenever loading or playing a track fails. JioSaavn tracks get
  /// one chance to continue through the YouTube fallback; everything else (or
  /// a failed fallback) reports the error as usual.
  void _handleLoadFailure(int generation, Track failedTrack, Object error) {
    if (_disposed || generation != _loadGeneration || _fallbackInProgress) return;
    final fallback = fallbackResolver;
    if (fallback != null &&
        failedTrack.sourceId == 'saavn' &&
        _fallbackTriedTrackId != failedTrack.id) {
      _fallbackTriedTrackId = failedTrack.id;
      _fallbackInProgress = true;
      _hasLoadedSource = false;
      errorNotifier.value = null;
      _broadcastState();
      unawaited(_tryFallback(fallback, failedTrack, generation));
      return;
    }
    _hasLoadedSource = false;
    errorNotifier.value = _friendlyError(error);
    _broadcastState();
  }

  Future<void> _tryFallback(
    Future<Track?> Function(Track track) fallback,
    Track failedTrack,
    int generation,
  ) async {
    Track? replacement;
    try {
      replacement = await fallback(failedTrack);
    } catch (_) {
      replacement = null;
    }
    if (_disposed || generation != _loadGeneration) {
      _fallbackInProgress = false;
      return;
    }

    final index = _order?.currentIndex ?? -1;
    final canSwap = replacement != null &&
        replacement.uri.isNotEmpty &&
        index >= 0 &&
        index < _tracks.length &&
        _tracks[index].id == failedTrack.id;
    _fallbackInProgress = false;
    if (!canSwap) {
      _hasLoadedSource = false;
      errorNotifier.value =
          'Could not play "${failedTrack.title}", and no alternative audio source was found.';
      _broadcastState();
      return;
    }

    _tracks[index] = replacement;
    errorNotifier.value = null;
    await _loadCurrent(autoPlay: true, startAt: Duration.zero);
  }

  void _startPlayback(int generation) {
    unawaited(_player.play().catchError((Object error) {
      if (!_disposed && generation == _loadGeneration) {
        final track = currentTrack;
        if (track != null) {
          _handleLoadFailure(generation, track, error);
        } else {
          errorNotifier.value = _friendlyError(error);
          _broadcastState();
        }
      }
    }));
  }

  /// Plays the next queued track right after the current one.
  Future<void> playNext(Track track) async {
    final order = _order;
    if (order == null || order.isEmpty || _tracks.isEmpty) {
      await playTracks([track]);
      return;
    }
    final newIndex = _tracks.length;
    _tracks.add(track);
    order.insertNext(newIndex);
    _syncQueue();
  }

  /// Adds a track to the end of the queue.
  Future<void> addToQueue(Track track) async {
    final order = _order;
    if (order == null || order.isEmpty || _tracks.isEmpty) {
      await playTracks([track]);
      return;
    }
    final newIndex = _tracks.length;
    _tracks.add(track);
    order.append(newIndex);
    _syncQueue();
  }

  /// Loads a saved queue paused, without touching the network. Playback
  /// starts from the saved position on the first [play].
  void restoreQueue({
    required List<Track> tracks,
    required int index,
    Duration position = Duration.zero,
    RepeatMode repeat = RepeatMode.off,
  }) {
    if (tracks.isEmpty) return;
    _tracks
      ..clear()
      ..addAll(tracks);
    final start = index.clamp(0, tracks.length - 1);
    _order = PlayOrder(length: tracks.length, current: start);
    _repeat = repeat;
    repeatNotifier.value = repeat;
    _shuffle = false;
    shuffleNotifier.value = false;
    _pendingResume = position;
    _hasLoadedSource = false;
    _fallbackTriedTrackId = null;
    _fallbackInProgress = false;
    indexNotifier.value = start;
    _syncQueue();
    mediaItem.add(_tracks[start].toMediaItem());
    _broadcastState();
  }

  // ---- audio_service hooks -------------------------------------------------

  @override
  Future<void> play() async {
    final order = _order;
    if (order == null || order.isEmpty) return;
    final state = _player.processingState;
    if (!_hasLoadedSource || state == ProcessingState.idle || state == ProcessingState.completed) {
      await _loadCurrent(autoPlay: true, startAt: _pendingResume);
      return;
    }
    _startPlayback(_loadGeneration);
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _broadcastState();
  }

  @override
  Future<void> stop() async {
    _loadGeneration++;
    _hasLoadedSource = false;
    await _player.stop();
    _broadcastState();
  }

  @override
  Future<void> seek(Duration position) async {
    final track = currentTrack;
    if (track == null || track.isLive) return;
    var target = position;
    if (target.isNegative) target = Duration.zero;
    final total = _player.duration;
    if (total != null && target > total) target = total;
    await _player.seek(target);
    _broadcastState();
  }

  @override
  Future<void> skipToNext() async {
    final order = _order;
    if (order == null || order.isEmpty) return;
    final next = order.nextIndex(_repeat);
    if (next == null) return;
    final wasActive = _player.playing || _player.processingState == ProcessingState.completed;
    order.setCurrent(next);
    _indexChanged();
    _fallbackInProgress = false;
    await _loadCurrent(autoPlay: wasActive, startAt: Duration.zero);
  }

  @override
  Future<void> skipToPrevious() async {
    final track = currentTrack;
    final order = _order;
    if (track == null || order == null || order.isEmpty) return;
    if (!track.isLive && _player.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final previous = order.previousIndex(_repeat);
    if (previous == null) {
      if (!track.isLive) await seek(Duration.zero);
      return;
    }
    final wasActive = _player.playing || _player.processingState == ProcessingState.completed;
    order.setCurrent(previous);
    _indexChanged();
    _fallbackInProgress = false;
    await _loadCurrent(autoPlay: wasActive, startAt: Duration.zero);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    final order = _order;
    if (order == null || index < 0 || index >= _tracks.length) return;
    if (index == order.currentIndex && _hasLoadedSource) return;
    order.setCurrent(index);
    _indexChanged();
    _fallbackInProgress = false;
    await _loadCurrent(autoPlay: true, startAt: Duration.zero);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _repeat = switch (repeatMode) {
      AudioServiceRepeatMode.one => RepeatMode.one,
      AudioServiceRepeatMode.all => RepeatMode.all,
      _ => RepeatMode.off,
    };
    repeatNotifier.value = _repeat;
    _broadcastState();
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    await setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  @override
  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.25, 3.0).toDouble();
    await _player.setSpeed(clamped);
    speedNotifier.value = clamped;
    _broadcastState();
  }

  // ---- App-facing helpers (not part of the platform interface) -------------

  Future<void> setRepeat(RepeatMode mode) async {
    _repeat = mode;
    repeatNotifier.value = mode;
    _broadcastState();
  }

  Future<void> cycleRepeat() {
    final next = switch (_repeat) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };
    return setRepeat(next);
  }

  Future<void> setShuffle(bool enabled) async {
    final order = _order;
    if (order != null) {
      order.setShuffle(enabled);
      _indexChanged();
    }
    _shuffle = enabled;
    shuffleNotifier.value = enabled;
    _broadcastState();
  }

  Future<void> toggleShuffle() => setShuffle(!_shuffle);

  void _handleTrackCompleted() {
    final order = _order;
    if (order == null || order.isEmpty) return;
    final next = order.nextIndex(_repeat, automatic: true);
    if (next == null) {
      unawaited(_player.pause());
      _broadcastState();
      return;
    }
    order.setCurrent(next);
    _indexChanged();
    autoAdvanceTicker.value++;
    unawaited(_loadCurrent(autoPlay: true, startAt: Duration.zero));
  }

  Future<void> shutdown() async {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _player.dispose();
    queueNotifier.dispose();
    indexNotifier.dispose();
    errorNotifier.dispose();
    repeatNotifier.dispose();
    shuffleNotifier.dispose();
    speedNotifier.dispose();
    autoAdvanceTicker.dispose();
  }
}
