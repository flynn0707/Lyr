import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../config/app_config.dart';
import '../../models/podcast_show.dart';
import '../../models/track.dart';
import 'content_source.dart';

/// Podcast discovery through Apple's public iTunes Search API (no key needed)
/// and episode playback straight from each show's public RSS feed.
class PodcastSource extends ContentSource {
  PodcastSource({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, List<Track>> _episodeCache = {};

  static const List<({String title, String term})> _homeThemes = [
    (title: 'Top stories', term: 'news'),
    (title: 'Comedy picks', term: 'comedy'),
    (title: 'Tech & science', term: 'technology'),
  ];

  @override
  String get id => 'podcasts';

  @override
  String get name => 'Podcasts';

  @override
  String get description => 'Shows and episodes from the Apple Podcasts directory and open RSS feeds';

  @override
  IconData get icon => Icons.podcasts_rounded;

  @override
  bool get isAvailable => true;

  @override
  Future<List<HomeSection>> homeSections() async {
    final results = await Future.wait([
      for (final theme in _homeThemes) _searchShows(theme.term, limit: 12),
    ]);
    return [
      for (var i = 0; i < _homeThemes.length; i++)
        if (results[i].isNotEmpty) HomeSection(title: _homeThemes[i].title, shows: results[i]),
    ];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final shows = await _searchShows(trimmed, limit: 24);
    return [
      if (shows.isNotEmpty) SearchGroup(title: 'Podcasts', shows: shows),
    ];
  }

  Future<List<PodcastShow>> _searchShows(String term, {int limit = 12}) async {
    final uri = Uri.parse('${AppConfig.itunesApiBase}/search').replace(queryParameters: {
      'media': 'podcast',
      'entity': 'podcast',
      'term': term,
      'limit': '$limit',
    });
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const SourceException('Could not reach the podcast directory. Check your connection.');
    }
    if (response.statusCode != 200) {
      throw SourceException('The podcast directory returned ${response.statusCode}.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const SourceException('The podcast directory sent an unexpected response.');
    }
    final results = decoded is Map ? decoded['results'] : null;
    if (results is! List) return const [];
    final seen = <String>{};
    final shows = <PodcastShow>[];
    for (final item in results) {
      if (item is! Map) continue;
      final show = showFromItunes(Map<String, dynamic>.from(item));
      if (show != null && seen.add(show.id)) shows.add(show);
    }
    return shows;
  }

  /// Converts one iTunes Search result into a [PodcastShow].
  static PodcastShow? showFromItunes(Map<String, dynamic> json) {
    final feedUrl = (json['feedUrl'] as String? ?? '').trim();
    final title = (json['collectionName'] as String? ?? '').trim();
    if (feedUrl.isEmpty || title.isEmpty) return null;
    final rawId = json['collectionId'];
    final id = rawId != null ? 'itunes:$rawId' : 'feed:${sha1.convert(utf8.encode(feedUrl)).toString().substring(0, 16)}';
    final art = (json['artworkUrl600'] as String?) ?? (json['artworkUrl100'] as String?);
    return PodcastShow(
      id: id,
      title: title,
      publisher: (json['artistName'] as String? ?? '').trim(),
      artworkUrl: (art != null && art.trim().isNotEmpty) ? art.trim() : null,
      feedUrl: feedUrl,
      genre: (json['primaryGenreName'] as String? ?? '').trim(),
      episodeCount: (json['trackCount'] as num?)?.toInt(),
    );
  }

  /// Loads and parses episodes for [show]. Results are cached per show.
  Future<List<Track>> episodesFor(PodcastShow show, {bool force = false}) async {
    final cached = _episodeCache[show.id];
    if (!force && cached != null) return cached;
    if (show.feedUrl.isEmpty) {
      throw const SourceException('This show has no RSS feed address.');
    }
    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse(show.feedUrl),
        headers: const {'Accept': 'application/rss+xml, application/xml, text/xml, */*'},
      ).timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const SourceException(
        'Could not load this show\'s feed. In a browser, some feeds are blocked by the publisher (CORS).',
      );
    }
    if (response.statusCode != 200) {
      throw SourceException('The show\'s feed returned ${response.statusCode}.');
    }
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    final episodes = parseFeed(text, show);
    if (episodes.isEmpty) {
      throw const SourceException('No playable episodes were found in this show\'s feed.');
    }
    _episodeCache[show.id] = episodes;
    return episodes;
  }

  /// Parses an RSS feed into episodes. Exposed for tests.
  static List<Track> parseFeed(String xmlText, PodcastShow show) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xmlText);
    } catch (_) {
      throw const SourceException('The podcast feed is not valid XML.');
    }
    final root = document.rootElement;
    final channel = _firstChild(root, 'channel') ?? root;
    final feedTitle = _childText(channel, 'title');
    final showTitle = feedTitle.isNotEmpty ? feedTitle : show.title;
    final channelArt = _extractImage(channel) ?? show.artworkUrl;

    final episodes = <Track>[];
    final items = _children(channel, 'item');
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final title = _childText(item, 'title');
      final audioUrl = _enclosureUrl(item);
      if (title.isEmpty || audioUrl.isEmpty) continue;

      final guid = _childText(item, 'guid');
      final identity = guid.isNotEmpty ? guid : '$title#$index';
      final hash = sha1.convert(utf8.encode(identity)).toString().substring(0, 16);
      final rawDescription = _childText(item, 'summary').isNotEmpty
          ? _childText(item, 'summary')
          : _childText(item, 'description');
      final description = _stripHtml(rawDescription);
      final duration = parseItunesDuration(_childText(item, 'duration'));

      episodes.add(Track(
        id: 'podcast:${show.id}:$hash',
        title: title,
        artist: showTitle,
        album: showTitle,
        artworkUrl: _extractImage(item) ?? channelArt,
        uri: audioUrl,
        sourceId: 'podcasts',
        duration: duration,
        kind: TrackKind.episode,
        description: description.isEmpty ? null : description,
        extra: {
          'showId': show.id,
          'guid': guid,
          'link': _childText(item, 'link'),
          'publishedAt': _childText(item, 'pubDate'),
        },
      ));
    }
    return episodes;
  }

  /// Parses `itunes:duration` which is either seconds or `mm:ss` / `hh:mm:ss`.
  static Duration? parseItunesDuration(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    if (!value.contains(':')) {
      final seconds = double.tryParse(value);
      if (seconds == null || seconds <= 0) return null;
      return Duration(milliseconds: (seconds * 1000).round());
    }
    final parts = value.split(':').map((part) => double.tryParse(part.trim())).toList();
    if (parts.any((part) => part == null || part < 0)) return null;
    var seconds = 0.0;
    for (final part in parts) {
      seconds = seconds * 60 + part!;
    }
    if (seconds <= 0) return null;
    return Duration(milliseconds: (seconds * 1000).round());
  }

  static String _enclosureUrl(XmlElement item) {
    for (final child in _children(item, 'enclosure')) {
      final url = (child.getAttribute('url') ?? '').trim();
      if (url.isNotEmpty) return url;
    }
    // Some feeds publish audio as <media:content url="..." type="audio/...">.
    for (final child in _children(item, 'content')) {
      final url = (child.getAttribute('url') ?? '').trim();
      final medium = (child.getAttribute('medium') ?? '').toLowerCase();
      final type = (child.getAttribute('type') ?? '').toLowerCase();
      if (url.isNotEmpty && (medium == 'audio' || type.startsWith('audio/'))) return url;
    }
    return '';
  }

  static String? _extractImage(XmlElement parent) {
    for (final child in _children(parent, 'image')) {
      final href = (child.getAttribute('href') ?? '').trim();
      if (href.startsWith('http')) return href;
      final url = _childText(child, 'url');
      if (url.startsWith('http')) return url;
    }
    return null;
  }

  static String _stripHtml(String input) {
    if (input.isEmpty) return '';
    return input
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  @override
  void dispose() {
    _episodeCache.clear();
    _client.close();
  }
}

XmlElement? _firstChild(XmlElement parent, String localName) {
  for (final child in parent.childElements) {
    if (child.name.local == localName) return child;
  }
  return null;
}

List<XmlElement> _children(XmlElement parent, String localName) =>
    parent.childElements.where((child) => child.name.local == localName).toList();

String _childText(XmlElement parent, String localName) =>
    _firstChild(parent, localName)?.innerText.trim() ?? '';
