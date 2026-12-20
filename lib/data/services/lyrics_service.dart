import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/lrc_parser.dart';
import '../../models/lyrics.dart';
import '../../models/track.dart';

class LyricsException implements Exception {
  const LyricsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Fetches lyrics from LRCLIB (https://lrclib.net), a free community lyrics
/// database with synced (LRC) and plain lyrics. No account or key needed.
class LyricsService {
  LyricsService({http.Client? client, String baseUrl = AppConfig.lyricsApiBase})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final String _baseUrl;
  final Map<String, Lyrics?> _cache = {};
  final Map<String, Future<Lyrics?>> _inFlight = {};

  /// Looks up lyrics for [track]. Returns null when no lyrics are available;
  /// throws [LyricsException] when the service could not be reached.
  Future<Lyrics?> forTrack(Track track, {bool refresh = false}) {
    if (track.isRadio || track.isEpisode) return Future.value(null);
    final title = cleanTrackTitle(track.title);
    if (title.isEmpty) return Future.value(null);
    final artist = cleanArtistForLyrics(track.artist);
    final key = '$title|$artist|${track.duration?.inSeconds ?? ''}';
    if (refresh) _cache.remove(key);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    return _inFlight.putIfAbsent(
      key,
      () => _fetch(key, title, artist).whenComplete(() => _inFlight.remove(key)),
    );
  }

  Future<Lyrics?> _fetch(String key, String title, String artist) async {
    final uri = Uri.parse('$_baseUrl/api/search').replace(queryParameters: {
      'track_name': title,
      if (artist.isNotEmpty) 'artist_name': artist,
    });
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const LyricsException('Could not reach the lyrics service. Check your connection.');
    }
    if (response.statusCode != 200) {
      throw LyricsException('The lyrics service returned ${response.statusCode}.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const LyricsException('The lyrics service sent an unexpected response.');
    }
    if (decoded is! List) {
      throw const LyricsException('The lyrics service sent an unexpected response.');
    }

    String? synced;
    String? plain;
    var instrumental = false;
    for (final item in decoded) {
      if (item is! Map) continue;
      if (item['instrumental'] == true) instrumental = true;
      final rawSynced = item['syncedLyrics'];
      if (synced == null && rawSynced is String && rawSynced.trim().isNotEmpty) {
        synced = rawSynced;
      }
      final rawPlain = item['plainLyrics'];
      if (plain == null && rawPlain is String && rawPlain.trim().isNotEmpty) {
        plain = rawPlain;
      }
      if (synced != null && plain != null) break;
    }

    Lyrics? result;
    if (synced != null) {
      final parsed = parseLyrics(synced, source: 'the online database');
      if (!parsed.isEmpty) result = parsed;
    }
    if (result == null && plain != null) {
      final parsed = parseLyrics(plain, source: 'the online database');
      if (!parsed.isEmpty) result = parsed;
    }
    if (result == null && instrumental) {
      result = const Lyrics(instrumental: true, source: 'the online database');
    }
    _cache[key] = result;
    return result;
  }

  void clearCache() => _cache.clear();

  void dispose() {
    _client.close();
  }
}
