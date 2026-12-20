import 'package:flutter/foundation.dart';

import '../data/analytics/analytics_service.dart';
import '../data/downloads/download_exception.dart';
import '../data/downloads/download_file_store.dart';
import '../models/downloaded_episode.dart';
import '../models/track.dart';
import 'library_controller.dart';

/// Downloads tracks (JioSaavn/YouTube songs and podcast episodes) for offline
/// listening and exposes their progress to the UI. Download records live in
/// the library database; the audio files live in app storage via
/// [DownloadFileStore].
class DownloadController extends ChangeNotifier {
  DownloadController({
    required LibraryController library,
    DownloadFileStore? store,
    Future<Uri?> Function(Track track)? streamResolver,
    AnalyticsService? analytics,
  })  : _library = library,
        _store = store ?? DownloadFileStore(),
        _streamResolver = streamResolver,
        _analytics = analytics;

  final LibraryController _library;
  final DownloadFileStore _store;
  final AnalyticsService? _analytics;

  /// Resolves a playable HTTP URL for tracks whose [Track.uri] is a lazy
  /// placeholder (for example `youtube://<videoId>`).
  final Future<Uri?> Function(Track track)? _streamResolver;
  final Map<String, double> _progress = {};
  final Map<String, String> _errors = {};

  /// Offline downloads require app storage (Android); false on the web.
  bool get isSupported => _store.isSupported;

  List<DownloadedEpisode> get downloads => _library.downloads;

  bool isDownloaded(String trackId) => _library.downloadedById(trackId) != null;
  bool isDownloading(String trackId) => _progress.containsKey(trackId);
  double progressFor(String trackId) => _progress[trackId] ?? 0;
  String? errorFor(String trackId) => _errors[trackId];

  /// Downloads [track]. Returns true when the file was saved. Progress and
  /// errors can be read through [progressFor] and [errorFor].
  Future<bool> download(Track track) async {
    if (!isSupported) {
      _errors[track.id] = 'Offline downloads are available in the Android app.';
      notifyListeners();
      return false;
    }
    if (isDownloaded(track.id) || isDownloading(track.id)) return false;
    if (track.isLive || !track.isPlayable || track.uri.startsWith('blob:')) {
      _errors[track.id] = 'This track cannot be downloaded.';
      notifyListeners();
      return false;
    }

    _errors.remove(track.id);
    _progress[track.id] = 0;
    notifyListeners();
    _logDownload('download_started', track);
    try {
      // Songs from the YouTube fallback use a lazy `youtube://` URI; resolve
      // it to a real audio stream URL right before downloading. JioSaavn,
      // podcast and Subsonic URLs are already direct HTTP(S) links.
      var sourceUri = Uri.tryParse(track.uri);
      if (sourceUri == null || !(sourceUri.scheme == 'http' || sourceUri.scheme == 'https')) {
        Uri? resolved;
        try {
          resolved = await _streamResolver?.call(track);
        } catch (_) {
          resolved = null;
        }
        if (resolved == null || !(resolved.scheme == 'http' || resolved.scheme == 'https')) {
          _progress.remove(track.id);
          _errors[track.id] = track.sourceId == 'youtube'
              ? 'Could not get a YouTube audio stream for this song right now.'
              : 'This track cannot be downloaded.';
          notifyListeners();
          _logDownload('download_failed', track, reason: 'no_stream');
          return false;
        }
        sourceUri = resolved;
      }

      final saved = await _store.save(
        trackId: track.id,
        source: sourceUri,
        onProgress: (value) {
          _progress[track.id] = value.clamp(0.0, 1.0);
          notifyListeners();
        },
      );
      await _library.addDownload(DownloadedEpisode(
        track: track,
        fileUri: saved.fileUri,
        sizeBytes: saved.sizeBytes,
        downloadedAt: DateTime.now(),
      ));
      _progress.remove(track.id);
      notifyListeners();
      _logDownload('download_completed', track);
      return true;
    } on DownloadException catch (error) {
      _progress.remove(track.id);
      _errors[track.id] = error.message;
      notifyListeners();
      _logDownload('download_failed', track, reason: 'download_error');
      return false;
    } catch (_) {
      _progress.remove(track.id);
      _errors[track.id] = 'Could not save the download. Check your storage space and try again.';
      notifyListeners();
      _logDownload('download_failed', track, reason: 'save_error');
      return false;
    }
  }

  /// Anonymous: source, kind and (on failure) a coarse reason. Never the
  /// track title or any user-entered data.
  void _logDownload(String event, Track track, {String? reason}) {
    _analytics?.logEvent(event, {
      'source': track.sourceId,
      'kind': track.kind.name,
      if (reason != null) 'reason': reason,
    });
  }

  /// Removes the download record and its audio file.
  Future<void> removeDownload(String trackId) async {
    _errors.remove(trackId);
    final removed = await _library.removeDownload(trackId);
    if (removed != null) {
      try {
        await _store.delete(removed.fileUri);
      } catch (_) {
        // The record is gone; a leftover file is cleaned up by the OS.
      }
    }
    notifyListeners();
  }

  /// The local `file://` URI for a downloaded track, or null when the track
  /// is not downloaded or its file has gone missing.
  Future<String?> localUriFor(String trackId) async {
    final entry = _library.downloadedById(trackId);
    if (entry == null) return null;
    try {
      return await _store.exists(entry.fileUri) ? entry.fileUri : null;
    } catch (_) {
      return null;
    }
  }

  /// Drops download records whose files no longer exist on disk.
  Future<void> cleanupMissingFiles() async {
    if (!isSupported) return;
    for (final entry in List<DownloadedEpisode>.of(_library.downloads)) {
      var present = false;
      try {
        present = await _store.exists(entry.fileUri);
      } catch (_) {
        present = false;
      }
      if (!present) {
        await _library.removeDownload(entry.track.id);
        notifyListeners();
      }
    }
  }

  void clearError(String trackId) {
    if (_errors.remove(trackId) != null) notifyListeners();
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }
}
