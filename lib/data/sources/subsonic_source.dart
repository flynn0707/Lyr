import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../models/subsonic_config.dart';
import '../../models/track.dart';
import 'content_source.dart';

/// Plays music from your own Subsonic-compatible server: Navidrome, Gonic,
/// Airsonic, Nextcloud Music and friends. Only the sign-in token derived from
/// the password is sent with each request.
class SubsonicSource extends ContentSource {
  SubsonicSource(this._configProvider, {http.Client? client}) : _client = client ?? http.Client();

  final SubsonicConfig? Function() _configProvider;
  final http.Client _client;
  static final Random _random = Random();
  static const String _saltAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

  @override
  String get id => 'subsonic';

  @override
  String get name => 'Your music server';

  @override
  String get description => 'Your own Subsonic-compatible library (Navidrome, Gonic, Airsonic, Nextcloud Music)';

  @override
  IconData get icon => Icons.dns_rounded;

  @override
  bool get isAvailable => _configProvider()?.isComplete ?? false;

  SubsonicConfig _requireConfig() {
    final config = _configProvider();
    if (config == null || !config.isComplete) {
      throw const SourceException('Set up your music server in Settings first.');
    }
    return config;
  }

  static String _normaliseServerUrl(String raw) {
    var url = raw.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) url = 'https://$url';
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static String _newSalt() {
    final buffer = StringBuffer();
    for (var i = 0; i < 8; i++) {
      buffer.write(_saltAlphabet[_random.nextInt(_saltAlphabet.length)]);
    }
    return buffer.toString();
  }

  Uri _endpoint(SubsonicConfig config, String endpoint, [Map<String, String> parameters = const {}]) {
    final salt = _newSalt();
    final token = md5.convert(utf8.encode('${config.password}$salt')).toString();
    final query = <String, String>{
      'u': config.username.trim(),
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': AppConfig.appSlug,
      'f': 'json',
      ...parameters,
    };
    return Uri.parse('${_normaliseServerUrl(config.serverUrl)}/rest/$endpoint.view')
        .replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _call(
    SubsonicConfig config,
    String endpoint, [
    Map<String, String> parameters = const {},
  ]) async {
    final uri = _endpoint(config, endpoint, parameters);
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const SourceException('Could not reach your music server. Check its address and connection.');
    }
    if (response.statusCode != 200) {
      throw SourceException('Your music server returned ${response.statusCode}.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const SourceException('That server did not answer like a Subsonic server. Check the address.');
    }
    final body = decoded is Map ? decoded['subsonic-response'] : null;
    if (body is! Map) {
      throw const SourceException('That server did not answer like a Subsonic server. Check the address.');
    }
    if (body['status'] != 'ok') {
      final error = body['error'];
      final message = error is Map ? (error['message'] ?? 'error ${error['code']}') : 'unknown error';
      throw SourceException('Music server error: $message');
    }
    return Map<String, dynamic>.from(body);
  }

  /// Throws a [SourceException] with a friendly message when the details are
  /// wrong; completes normally when the server accepts them.
  Future<void> testConnection(SubsonicConfig config) async {
    await _call(config, 'ping');
  }

  @override
  Future<List<HomeSection>> homeSections() async {
    final config = _requireConfig();
    final randomBody = await _call(config, 'getRandomSongs', {'size': '20'});
    final randomTracks = _tracksFrom(config, randomBody['randomSongs']);

    var starredTracks = <Track>[];
    try {
      final starredBody = await _call(config, 'getStarred2');
      starredTracks = _tracksFrom(config, starredBody['starred2']);
    } catch (_) {
      // Starred songs are optional; ignore servers that don't support them.
    }

    return [
      if (randomTracks.isNotEmpty) HomeSection(title: 'Random from your server', tracks: randomTracks),
      if (starredTracks.isNotEmpty)
        HomeSection(title: 'Starred on your server', tracks: starredTracks.take(20).toList()),
    ];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final config = _requireConfig();
    final body = await _call(config, 'search3', {
      'query': trimmed,
      'songCount': '40',
      'albumCount': '0',
      'artistCount': '0',
    });
    final tracks = _tracksFrom(config, body['searchResult3']);
    return [
      if (tracks.isNotEmpty) SearchGroup(title: 'Your music server', tracks: tracks),
    ];
  }

  List<Track> _tracksFrom(SubsonicConfig config, dynamic container) {
    if (container is! Map) return const [];
    final rawSongs = container['song'];
    final songs = rawSongs is List ? rawSongs : (rawSongs is Map ? [rawSongs] : const []);
    final tracks = <Track>[];
    for (final song in songs) {
      if (song is! Map) continue;
      final track = trackFromSong(config, Map<String, dynamic>.from(song));
      if (track != null) tracks.add(track);
    }
    return tracks;
  }

  /// Converts one Subsonic `song` object into a playable [Track].
  Track? trackFromSong(SubsonicConfig config, Map<String, dynamic> song) {
    String text(String key) => (song[key] ?? '').toString().trim();
    final songId = text('id');
    final title = text('title');
    if (songId.isEmpty || title.isEmpty) return null;

    final seconds = (song['duration'] as num?)?.toInt() ?? 0;
    final coverArt = text('coverArt');
    String? artworkUrl;
    if (coverArt.isNotEmpty) {
      artworkUrl = _endpoint(config, 'getCoverArt', {'id': coverArt, 'size': '400'}).toString();
    }
    return Track(
      id: 'subsonic:$songId',
      title: title,
      artist: text('artist').isNotEmpty ? text('artist') : text('displayArtist'),
      album: text('album').isNotEmpty ? text('album') : null,
      artworkUrl: artworkUrl,
      uri: _endpoint(config, 'getStream', {'id': songId}).toString(),
      sourceId: 'subsonic',
      duration: seconds > 0 ? Duration(seconds: seconds) : null,
      extra: {
        'albumId': text('albumId'),
        'artistId': text('artistId'),
        'suffix': text('suffix'),
        'bitRate': song['bitRate'],
      },
    );
  }

  @override
  void dispose() {
    _client.close();
  }
}
