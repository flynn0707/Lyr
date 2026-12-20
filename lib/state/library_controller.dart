import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sembast/sembast.dart';

import '../config/app_config.dart';
import '../models/downloaded_episode.dart';
import '../models/playlist.dart';
import '../models/podcast_show.dart';
import '../models/track.dart';

class HistoryEntry {
  const HistoryEntry({required this.track, required this.playedAt});

  final Track track;
  final DateTime playedAt;
}

class EpisodeProgress {
  const EpisodeProgress({required this.position, this.duration});

  final Duration position;
  final Duration? duration;

  bool get isFinished =>
      duration != null &&
      duration! > Duration.zero &&
      position >= duration! - const Duration(seconds: 5);
}

/// The user's library: liked songs, playlists, history, local files, radio
/// favourites, podcast subscriptions and episode progress. State is kept in
/// memory for fast reads and written through to the local database.
class LibraryController extends ChangeNotifier {
  LibraryController(this._db);

  final Database _db;

  final _likedStore = stringMapStoreFactory.store('liked');
  final _playlistStore = stringMapStoreFactory.store('playlists');
  final _historyStore = stringMapStoreFactory.store('history');
  final _localStore = stringMapStoreFactory.store('local_tracks');
  final _radioStore = stringMapStoreFactory.store('radio_favorites');
  final _podcastStore = stringMapStoreFactory.store('podcast_subscriptions');
  final _progressStore = stringMapStoreFactory.store('episode_progress');
  final _downloadStore = stringMapStoreFactory.store('downloads');

  final List<Track> _liked = [];
  final Map<String, String> _likedKeys = {};
  final List<Playlist> _playlists = [];
  final List<HistoryEntry> _history = [];
  final List<String> _historyKeys = [];
  final List<Track> _localTracks = [];
  final List<Track> _radioFavorites = [];
  final List<PodcastShow> _podcasts = [];
  final Map<String, EpisodeProgress> _progress = {};
  final Map<String, DownloadedEpisode> _downloads = {};
  bool _loaded = false;
  int _droppedEphemeralLocal = 0;

  bool get isLoaded => _loaded;
  List<Track> get likedTracks => List.unmodifiable(_liked);
  List<Playlist> get playlists => List.unmodifiable(_playlists);
  List<HistoryEntry> get history => List.unmodifiable(_history);
  List<Track> get localTracks => List.unmodifiable(_localTracks);
  List<Track> get radioFavorites => List.unmodifiable(_radioFavorites);
  List<PodcastShow> get podcastSubscriptions => List.unmodifiable(_podcasts);

  /// Downloaded episodes, newest download first.
  List<DownloadedEpisode> get downloads {
    final entries = _downloads.values.toList()
      ..sort((a, b) => b.downloadedAt.compareTo(a.downloadedAt));
    return List.unmodifiable(entries);
  }

  DownloadedEpisode? downloadedById(String trackId) => _downloads[trackId];

  /// Browser-local files are tied to the page session; on reload their
  /// entries are dropped and counted here.
  int get droppedEphemeralLocalCount => _droppedEphemeralLocal;

  static String _newKey() => DateTime.now().microsecondsSinceEpoch.toString().padLeft(20, '0');

  Future<void> load() async {
    if (_loaded) return;

    // ---- Liked songs (newest first).
    final likedRecords = await _likedStore.find(_db);
    likedRecords.sort((a, b) => b.key.toString().compareTo(a.key.toString()));
    for (final record in likedRecords) {
      final map = Map<String, dynamic>.from(record.value);
      final track = _trackFromMap(map);
      if (track == null || _likedKeys.containsKey(track.id)) continue;
      _liked.add(track);
      _likedKeys[track.id] = record.key.toString();
    }

    // ---- Playlists.
    for (final record in await _playlistStore.find(_db)) {
      try {
        final playlist = Playlist.fromJson(Map<String, dynamic>.from(record.value));
        if (playlist.id.isNotEmpty) _playlists.add(playlist);
      } catch (_) {
        // Ignore corrupt records.
      }
    }
    _playlists.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    // ---- History (newest first).
    final historyRecords = await _historyStore.find(_db);
    historyRecords.sort((a, b) => b.key.toString().compareTo(a.key.toString()));
    for (final record in historyRecords) {
      final map = Map<String, dynamic>.from(record.value);
      final rawTrack = map['track'];
      if (rawTrack is! Map) continue;
      final track = _trackFromMap(Map<String, dynamic>.from(rawTrack));
      if (track == null) continue;
      _history.add(HistoryEntry(
        track: track,
        playedAt: DateTime.tryParse(map['playedAt'] as String? ?? '') ?? DateTime.now(),
      ));
      _historyKeys.add(record.key.toString());
    }

    // ---- Local files.
    for (final record in await _localStore.find(_db)) {
      final track = _trackFromMap(Map<String, dynamic>.from(record.value));
      if (track == null) continue;
      if (track.uri.startsWith('blob:')) {
        await _localStore.record(record.key).delete(_db);
        _droppedEphemeralLocal++;
        continue;
      }
      _localTracks.add(track);
    }

    // ---- Radio favourites.
    for (final record in await _radioStore.find(_db)) {
      final track = _trackFromMap(Map<String, dynamic>.from(record.value));
      if (track != null) _radioFavorites.add(track);
    }

    // ---- Podcast subscriptions.
    for (final record in await _podcastStore.find(_db)) {
      try {
        final show = PodcastShow.fromJson(Map<String, dynamic>.from(record.value));
        if (show.id.isNotEmpty) _podcasts.add(show);
      } catch (_) {
        // Ignore corrupt records.
      }
    }

    // ---- Episode progress.
    for (final record in await _progressStore.find(_db)) {
      final map = Map<String, dynamic>.from(record.value);
      final positionMs = (map['positionMs'] as num?)?.toInt() ?? 0;
      final durationMs = (map['durationMs'] as num?)?.toInt();
      _progress[record.key.toString()] = EpisodeProgress(
        position: Duration(milliseconds: positionMs),
        duration: durationMs != null && durationMs > 0 ? Duration(milliseconds: durationMs) : null,
      );
    }

    // ---- Download records.
    for (final record in await _downloadStore.find(_db)) {
      try {
        final entry = DownloadedEpisode.fromJson(Map<String, dynamic>.from(record.value));
        if (entry.track.id.isNotEmpty && entry.fileUri.isNotEmpty) {
          _downloads[entry.track.id] = entry;
        }
      } catch (_) {
        // Ignore corrupt records.
      }
    }

    _loaded = true;
    notifyListeners();
  }

  Track? _trackFromMap(Map<String, dynamic> map) {
    final track = Track.fromJson(map);
    return track.id.isEmpty ? null : track;
  }

  // ---- Likes ---------------------------------------------------------------

  bool isLiked(String trackId) => _likedKeys.containsKey(trackId);

  /// Toggles the like state and returns the new state (true = liked).
  Future<bool> toggleLike(Track track) async {
    final existingKey = _likedKeys.remove(track.id);
    if (existingKey != null) {
      _liked.removeWhere((item) => item.id == track.id);
      await _likedStore.record(existingKey).delete(_db);
      notifyListeners();
      return false;
    }
    final key = _newKey();
    _likedKeys[track.id] = key;
    _liked.insert(0, track);
    await _likedStore.record(key).put(_db, track.toJson());
    notifyListeners();
    return true;
  }

  // ---- Playlists -----------------------------------------------------------

  Playlist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  Future<Playlist> createPlaylist(String name) async {
    final now = DateTime.now();
    final trimmed = name.trim();
    final playlist = Playlist(
      id: 'pl:${now.microsecondsSinceEpoch}',
      name: trimmed.isEmpty ? 'New playlist' : trimmed,
      createdAt: now,
      updatedAt: now,
    );
    _playlists.insert(0, playlist);
    await _playlistStore.record(playlist.id).put(_db, playlist.toJson());
    notifyListeners();
    return playlist;
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    final trimmed = name.trim();
    if (index < 0 || trimmed.isEmpty) return;
    final updated = _playlists[index].copyWith(name: trimmed, updatedAt: DateTime.now());
    _playlists[index] = updated;
    await _playlistStore.record(updated.id).put(_db, updated.toJson());
    notifyListeners();
  }

  Future<void> deletePlaylist(String playlistId) async {
    _playlists.removeWhere((item) => item.id == playlistId);
    await _playlistStore.record(playlistId).delete(_db);
    notifyListeners();
  }

  /// Adds [track] to the playlist. Returns false when it is already there.
  Future<bool> addTrackToPlaylist(String playlistId, Track track) async {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0) return false;
    final playlist = _playlists[index];
    if (playlist.tracks.any((item) => item.id == track.id)) return false;
    final updated = playlist.copyWith(
      tracks: [...playlist.tracks, track],
      updatedAt: DateTime.now(),
    );
    _playlists[index] = updated;
    _playlists.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await _playlistStore.record(updated.id).put(_db, updated.toJson());
    notifyListeners();
    return true;
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0) return;
    final playlist = _playlists[index];
    final updated = playlist.copyWith(
      tracks: playlist.tracks.where((item) => item.id != trackId).toList(),
      updatedAt: DateTime.now(),
    );
    _playlists[index] = updated;
    await _playlistStore.record(updated.id).put(_db, updated.toJson());
    notifyListeners();
  }

  // ---- Local files ---------------------------------------------------------

  Future<void> addLocalTracks(List<Track> tracks) async {
    var changed = false;
    for (final track in tracks.reversed) {
      if (_localTracks.any((item) => item.id == track.id)) continue;
      _localTracks.insert(0, track);
      await _localStore.record(track.id).put(_db, track.toJson());
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> removeLocalTrack(String trackId) async {
    final before = _localTracks.length;
    _localTracks.removeWhere((item) => item.id == trackId);
    if (_localTracks.length == before) return;
    await _localStore.record(trackId).delete(_db);
    notifyListeners();
  }

  // ---- Radio favourites ----------------------------------------------------

  bool isRadioFavorite(String trackId) => _radioFavorites.any((item) => item.id == trackId);

  /// Toggles the favourite state and returns the new state (true = favourite).
  Future<bool> toggleRadioFavorite(Track track) async {
    final wasFavorite = isRadioFavorite(track.id);
    if (wasFavorite) {
      _radioFavorites.removeWhere((item) => item.id == track.id);
      await _radioStore.record(track.id).delete(_db);
    } else {
      _radioFavorites.insert(0, track);
      await _radioStore.record(track.id).put(_db, track.toJson());
    }
    notifyListeners();
    return !wasFavorite;
  }

  // ---- Podcasts ------------------------------------------------------------

  bool isPodcastSubscribed(String showId) => _podcasts.any((item) => item.id == showId);

  /// Toggles a subscription and returns the new state (true = subscribed).
  Future<bool> togglePodcastSubscription(PodcastShow show) async {
    final wasSubscribed = isPodcastSubscribed(show.id);
    if (wasSubscribed) {
      _podcasts.removeWhere((item) => item.id == show.id);
      await _podcastStore.record(show.id).delete(_db);
    } else {
      _podcasts.insert(0, show);
      await _podcastStore.record(show.id).put(_db, show.toJson());
    }
    notifyListeners();
    return !wasSubscribed;
  }

  // ---- History -------------------------------------------------------------

  Future<void> recordPlay(Track track) async {
    final now = DateTime.now();
    final key = _newKey();
    // A track appears once in "Recently played": playing it again moves it to
    // the top with a fresh timestamp.
    for (var i = _history.length - 1; i >= 0; i--) {
      if (_history[i].track.id == track.id) {
        _history.removeAt(i);
        final oldKey = _historyKeys.removeAt(i);
        await _historyStore.record(oldKey).delete(_db);
      }
    }
    _history.insert(0, HistoryEntry(track: track, playedAt: now));
    _historyKeys.insert(0, key);
    await _historyStore.record(key).put(_db, {
      'track': track.toJson(),
      'playedAt': now.toIso8601String(),
    });
    while (_history.length > AppConfig.maxHistoryEntries) {
      _history.removeLast();
      final oldKey = _historyKeys.removeLast();
      await _historyStore.record(oldKey).delete(_db);
    }
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history.clear();
    _historyKeys.clear();
    await _historyStore.delete(_db);
    notifyListeners();
  }

  // ---- Episode progress ----------------------------------------------------

  EpisodeProgress? episodeProgress(String trackId) => _progress[trackId];

  Future<void> saveEpisodeProgress(String trackId, Duration position, Duration? duration) async {
    if (position < const Duration(seconds: 3)) return;
    _progress[trackId] = EpisodeProgress(position: position, duration: duration);
    await _progressStore.record(trackId).put(_db, {
      'positionMs': position.inMilliseconds,
      'durationMs': duration?.inMilliseconds,
      'updatedAt': DateTime.now().toIso8601String(),
    });
    notifyListeners();
  }

  Future<void> clearEpisodeProgress(String trackId) async {
    final had = _progress.remove(trackId) != null;
    await _progressStore.record(trackId).delete(_db);
    if (had) notifyListeners();
  }

  // ---- Offline downloads ---------------------------------------------------

  Future<void> addDownload(DownloadedEpisode entry) async {
    _downloads[entry.track.id] = entry;
    await _downloadStore.record(entry.track.id).put(_db, entry.toJson());
    notifyListeners();
  }

  /// Removes the download record and returns it (or null if it was absent).
  /// Deleting the audio file is the caller's job.
  Future<DownloadedEpisode?> removeDownload(String trackId) async {
    final removed = _downloads.remove(trackId);
    if (removed == null) return null;
    await _downloadStore.record(trackId).delete(_db);
    notifyListeners();
    return removed;
  }

  @override
  void dispose() {
    unawaited(_db.close());
    super.dispose();
  }
}
