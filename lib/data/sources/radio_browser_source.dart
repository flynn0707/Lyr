import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../models/track.dart';
import 'content_source.dart';

/// Live internet radio from the community-run Radio Browser directory
/// (https://www.radio-browser.info). No account or API key needed.
class RadioBrowserSource extends ContentSource {
  RadioBrowserSource({http.Client? client, String baseUrl = AppConfig.radioApiBase})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final String _baseUrl;

  @override
  String get id => 'radio';

  @override
  String get name => 'Radio';

  @override
  String get description => 'Live stations from the Radio Browser community directory';

  @override
  IconData get icon => Icons.radio_rounded;

  @override
  bool get isAvailable => true;

  @override
  Future<List<HomeSection>> homeSections() async {
    final results = await Future.wait([
      _getStations({'limit': '20', 'order': 'votes', 'reverse': 'true', 'hidebroken': 'true'}),
      _getStations({'limit': '20', 'order': 'clickcount', 'reverse': 'true', 'hidebroken': 'true'}),
    ]);
    return [
      if (results[0].isNotEmpty) HomeSection(title: 'Top-voted stations', tracks: results[0]),
      if (results[1].isNotEmpty) HomeSection(title: 'Trending stations', tracks: results[1]),
    ];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final tracks = await _getStations({
      'name': trimmed,
      'nameExact': 'false',
      'limit': '30',
      'order': 'votes',
      'reverse': 'true',
      'hidebroken': 'true',
    });
    return [
      if (tracks.isNotEmpty) SearchGroup(title: 'Radio stations', tracks: tracks),
    ];
  }

  Future<List<Track>> _getStations(Map<String, String> parameters) async {
    final uri = Uri.parse('$_baseUrl/json/stations/search').replace(queryParameters: parameters);
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const SourceException('Could not reach the radio directory. Check your connection.');
    }
    if (response.statusCode != 200) {
      throw SourceException('The radio directory returned ${response.statusCode}.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const SourceException('The radio directory sent an unexpected response.');
    }
    if (decoded is! List) {
      throw const SourceException('The radio directory sent an unexpected response.');
    }
    final seen = <String>{};
    final tracks = <Track>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final track = trackFromStation(Map<String, dynamic>.from(item));
      if (track != null && seen.add(track.id)) tracks.add(track);
    }
    return tracks;
  }

  /// Converts one Radio Browser station object into a playable [Track].
  /// Returns null when the station has no stream URL.
  static Track? trackFromStation(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString().trim();

    final uuid = text('stationuuid');
    final name = text('name');
    var streamUrl = text('url_resolved');
    if (streamUrl.isEmpty) streamUrl = text('url');
    if (uuid.isEmpty || name.isEmpty || streamUrl.isEmpty) return null;

    final favicon = text('favicon');
    final country = text('country');
    final codec = text('codec');
    final bitrate = (json['bitrate'] as num?)?.toInt() ?? 0;
    final tags = text('tags');
    final subtitleParts = <String>[
      if (country.isNotEmpty) country,
      if (bitrate > 0) '$bitrate kbps',
    ];

    return Track(
      id: 'radio:$uuid',
      title: name,
      artist: subtitleParts.isEmpty ? 'Live radio' : 'Live radio · ${subtitleParts.join(' · ')}',
      artworkUrl: favicon.startsWith('http') ? favicon : null,
      uri: streamUrl,
      sourceId: 'radio',
      isLive: true,
      kind: TrackKind.radio,
      description: tags.isEmpty ? null : tags.split(',').take(4).join(', '),
      extra: {
        'stationuuid': uuid,
        'country': country,
        'countrycode': text('countrycode'),
        'tags': tags,
        'homepage': text('homepage'),
        'codec': codec,
        'bitrate': bitrate,
        'language': text('language'),
      },
    );
  }
}
