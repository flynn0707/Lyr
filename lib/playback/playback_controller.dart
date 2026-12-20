import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/analytics/analytics_service.dart';
import '../models/track.dart';
import '../state/library_controller.dart';
import 'music_audio_handler.dart';
import 'play_queue.dart';

/// The app-facing playback API. Wraps [MusicAudioHandler] with convenience
/// methods and handles session restore, history, episode progress, sleep
/// timer and error reporting for the UI.
class PlaybackController extends ChangeNotifier {
  PlaybackController({
    required this.handler,
    required LibraryController library,
    required SharedPreferences prefs,
    required bool persistSession,
    AnalyticsService? analytics,
  })  : _library = library,
        _prefs = prefs,
        _persistSession = persistSession,
        _analytics = analytics {
    _subscriptions.add(handler.positionStream.listen((_) => _onPositionTick()));
    _subscriptions.add(handler.playbackState.listen(_onPlaybackState));
    handler.queueNotifier.addListener(_notify);
    handler.indexNotifier.addListener(_onIndexChanged);
    handler.errorNotifier.addListener(_notify);
    handler.autoAdvanceTicker.addListener(_onAutoAdvance);
    _restoreSession();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _periodicSave());
  }

  static const String _sessionKey = 'playback_session';

  final MusicAudioHandler handler;
  final LibraryController _library;
  final SharedPreferences _prefs;
  final AnalyticsService? _analytics;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _ticker;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAtEnd = false;
  bool _persistSession;
  final DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastRecordedTrackId;
  String? _lastProgressTrackId;
  int _lastSavedProgressSecond = -1;

  // ---- Read-only state for the UI -----------------------------------------

  Track? get currentTrack => handler.currentTrack;
  PlaybackState get _state => handler.playbackState.value;
  bool get hasTrack => currentTrack != null;

  bool get isPlaying =>
      _state.playing && _state.processingState != AudioProcessingState.completed;

  bool get isBuffering =>
      _state.processingState == AudioProcessingState.loading ||
      _state.processingState == AudioProcessingState.buffering;

  bool get isLive => currentTrack?.isLive ?? false;

  Duration get position {
    final live = handler.position;
    if (live > Duration.zero) return live;
    return handler.pendingResume;
  }

  Duration get duration {
    if (isLive) return Duration.zero;
    return handler.mediaDuration ?? currentTrack?.duration ?? Duration.zero;
  }

  Duration get bufferedPosition => handler.bufferedPosition;
  List<Track> get queue => handler.queueNotifier.value;
  int get currentIndex => handler.indexNotifier.value;
  RepeatMode get repeatMode => handler.repeatNotifier.value;
  bool get shuffleEnabled => handler.shuffleNotifier.value;
  double get speed => handler.speedNotifier.value;
  String? get lastError => handler.errorNotifier.value;
  bool get persistSession => _persistSession;

  DateTime? get sleepEndsAt => _sleepAt;
  bool get sleepAtEndOfTrack => _sleepAtEnd;
  bool get hasSleepTimer => _sleepAt != null || _sleepAtEnd;

  Duration? get sleepRemaining {
    final at = _sleepAt;
    if (at == null) return null;
    final left = at.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Returns the latest playback error once (for a snackbar) and clears it.
  String? consumeError() {
    final error = handler.errorNotifier.value;
    if (error != null) handler.errorNotifier.value = null;
    return error;
  }

  // ---- Internal listeners --------------------------------------------------

  void _notify() => notifyListeners();

  void _onPositionTick() {
    if (!isPlaying) return;
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds >= 250) notifyListeners();
  }

  void _onPlaybackState(PlaybackState state) {
    final track = currentTrack;
    if (state.playing &&
        state.processingState != AudioProcessingState.completed &&
        track != null &&
        track.id != _lastRecordedTrackId) {
      _lastRecordedTrackId = track.id;
      unawaited(_library.recordPlay(track));
      // Anonymous: source and kind only, never the title or artist.
      _analytics?.logEvent('play_track', {
        'source': track.sourceId,
        'kind': track.kind.name,
        'live': track.isLive ? 1 : 0,
      });
    }
    if (!state.playing && track != null && track.isEpisode) {
      _saveCurrentProgress(force: true);
    }
    if (track != null && !state.playing) {
      unawaited(_saveSession());
    }
    notifyListeners();
  }

  void _onIndexChanged() {
    _flushPreviousProgress();
    final track = currentTrack;
    _lastProgressTrackId = track != null && track.isEpisode ? track.id : null;
    _lastSavedProgressSecond = -1;
    _lastRecordedTrackId = null;
    notifyListeners();
  }

  void _onAutoAdvance() {
    if (_sleepAtEnd) {
      _sleepAtEnd = false;
      unawaited(handler.pause());
      notifyListeners();
    }
  }

  // ---- Episode progress ----------------------------------------------------

  Duration? _resumePositionFor(Track track) {
    if (!track.isEpisode) return null;
    final progress = _library.episodeProgress(track.id);
    if (progress == null || progress.isFinished || progress.position < const Duration(seconds: 5)) {
      return null;
    }
    return progress.position;
  }

  void _flushPreviousProgress() {
    final id = _lastProgressTrackId;
    if (id == null) return;
    final pos = handler.position;
    if (pos < const Duration(seconds: 3)) return;
    final mediaDuration = handler.mediaDuration;
    if (mediaDuration != null &&
        mediaDuration > Duration.zero &&
        pos >= mediaDuration - const Duration(seconds: 5)) {
      unawaited(_library.clearEpisodeProgress(id));
    } else {
      unawaited(_library.saveEpisodeProgress(id, pos, mediaDuration));
    }
  }

  void _saveCurrentProgress({bool force = false}) {
    final track = currentTrack;
    if (track == null || !track.isEpisode) return;
    final pos = handler.position;
    final duration = this.duration;
    if (!force && _lastSavedProgressSecond >= 0 && (pos.inSeconds - _lastSavedProgressSecond).abs() < 4) {
      return;
    }
    _lastSavedProgressSecond = pos.inSeconds;
    if (pos < const Duration(seconds: 3)) return;
    if (duration > Duration.zero && pos >= duration - const Duration(seconds: 5)) {
      unawaited(_library.clearEpisodeProgress(track.id));
    } else {
      unawaited(_library.saveEpisodeProgress(track.id, pos, duration > Duration.zero ? duration : null));
    }
  }

  // ---- Session restore -----------------------------------------------------

  void _restoreSession() {
    if (!_persistSession) return;
    final raw = _prefs.getString(_sessionKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final tracks = (decoded['tracks'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Track.fromJson(Map<String, dynamic>.from(item)))
          .where((track) => track.id.isNotEmpty && track.uri.isNotEmpty)
          .toList();
      if (tracks.isEmpty) return;
      final index = (decoded['index'] as num?)?.toInt() ?? 0;
      final position = Duration(milliseconds: (decoded['positionMs'] as num?)?.toInt() ?? 0);
      final repeatName = decoded['repeat'] as String?;
      final repeat = RepeatMode.values.firstWhere(
        (mode) => mode.name == repeatName,
        orElse: () => RepeatMode.off,
      );
      handler.restoreQueue(tracks: tracks, index: index, position: position, repeat: repeat);
    } catch (_) {
      unawaited(_prefs.remove(_sessionKey));
    }
  }

  Future<void> _saveSession() async {
    if (!_persistSession) return;
    final tracks = handler.tracks;
    final index = currentIndex;
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;
    // Browser-local blob URLs die with the page; don't persist a queue
    // containing them.
    if (tracks.any((track) => track.uri.startsWith('blob:'))) return;
    final payload = {
      'tracks': tracks.map((track) => track.toJson()).toList(),
      'index': index,
      'positionMs': handler.position.inMilliseconds,
      'repeat': repeatMode.name,
    };
    await _prefs.setString(_sessionKey, jsonEncode(payload));
  }

  void _periodicSave() {
    if (currentTrack == null) return;
    if (isPlaying) unawaited(_saveSession());
    _saveCurrentProgress();
  }

  Future<void> setPersistSession(bool value) async {
    if (_persistSession == value) return;
    _persistSession = value;
    if (!value) {
      await _prefs.remove(_sessionKey);
    } else {
      await _saveSession();
    }
    notifyListeners();
  }

  // ---- Playback commands ---------------------------------------------------

  Future<void> playTrack(Track track, {List<Track>? context, bool shuffle = false}) async {
    if (context == null || context.isEmpty) {
      await playTracks([track], shuffle: shuffle);
      return;
    }
    final list = List<Track>.of(context);
    final start = list.indexWhere((item) => item.id == track.id);
    if (start < 0) {
      await playTracks([track], shuffle: shuffle);
      return;
    }
    await handler.playTracks(
      list,
      startIndex: start,
      shuffle: shuffle,
      startPosition: _resumePositionFor(track),
    );
  }

  Future<void> playTracks(List<Track> tracks, {int startIndex = 0, bool shuffle = false}) async {
    if (tracks.isEmpty) return;
    final start = startIndex.clamp(0, tracks.length - 1);
    await handler.playTracks(
      tracks,
      startIndex: start,
      shuffle: shuffle,
      startPosition: _resumePositionFor(tracks[start]),
    );
  }

  Future<void> playAll(List<Track> tracks, {bool shuffle = false}) =>
      playTracks(tracks, shuffle: shuffle);

  Future<void> togglePlayPause() async {
    if (currentTrack == null) return;
    if (isPlaying) {
      await handler.pause();
      _saveCurrentProgress(force: true);
    } else {
      await handler.play();
    }
  }

  Future<void> pause() async {
    await handler.pause();
    _saveCurrentProgress(force: true);
  }

  Future<void> resume() => handler.play();
  Future<void> next() => handler.skipToNext();
  Future<void> previous() => handler.skipToPrevious();
  Future<void> seek(Duration position) => handler.seek(position);
  Future<void> toggleShuffle() => handler.toggleShuffle();
  Future<void> cycleRepeat() => handler.cycleRepeat();
  Future<void> setSpeed(double speed) => handler.setSpeed(speed);
  Future<void> jumpTo(int index) => handler.skipToQueueItem(index);
  Future<void> playNext(Track track) => handler.playNext(track);
  Future<void> addToQueue(Track track) => handler.addToQueue(track);
  Future<void> stop() => handler.stop();

  // ---- Sleep timer ---------------------------------------------------------

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAtEnd = false;
    if (duration == null) {
      _sleepAt = null;
      notifyListeners();
      return;
    }
    _sleepAt = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () {
      _sleepTimer = null;
      _sleepAt = null;
      _sleepAtEnd = false;
      unawaited(handler.pause());
      notifyListeners();
    });
    notifyListeners();
  }

  void setSleepAtEndOfTrack({required bool enabled}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = null;
    _sleepAtEnd = enabled;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sleepTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    handler.queueNotifier.removeListener(_notify);
    handler.indexNotifier.removeListener(_onIndexChanged);
    handler.errorNotifier.removeListener(_notify);
    handler.autoAdvanceTicker.removeListener(_onAutoAdvance);
    unawaited(handler.shutdown());
    super.dispose();
  }
}
