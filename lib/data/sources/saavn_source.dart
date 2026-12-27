import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../models/music_collection.dart';
import '../../models/track.dart';
import '../services/youtube_audio_service.dart';
import 'content_source.dart';

/// Songs, albums, charts and playlists from JioSaavn, reached through a
/// community REST mirror with CORS enabled (so it works on Android and in the
/// browser). Audio streams straight from JioSaavn's CDN as 320 kbps AAC.
///
/// The mirror is only a catalogue proxy: nothing is hosted by Lyr, and the
/// usual rules of the streaming service apply to what you listen to.
class SaavnSource extends ContentSource {
  SaavnSource({
    http.Client? client,
    String? baseUrl,
    String? fallbackBaseUrl,
    List<String>? extraBaseUrls,
    YouTubeAudioService? youtube,
  })  : _client = client ?? http.Client(),
        _bases = _buildBases(
          _trimSlash(baseUrl ?? AppConfig.saavnApiBase),
          _trimSlash(fallbackBaseUrl ?? AppConfig.saavnFallbackApiBase),
          extraBaseUrls ??
              ((baseUrl == null && fallbackBaseUrl == null)
                  ? AppConfig.saavnExtraApiBases
                  : const <String>[]),
        ),
        _youtube = youtube ?? YouTubeAudioService(),
        _ownsYouTube = youtube == null;

  final http.Client _client;
  final List<String> _bases;
  final YouTubeAudioService _youtube;
  final bool _ownsYouTube;

  /// The mirror that most recently answered successfully; tried first for
  /// subsequent requests so a healthy mirror keeps serving without walking
  /// past dead ones every time.
  String? _preferredBase;

  static String _trimSlash(String value) =>
      value.endsWith('/') ? value.substring(0, value.length - 1) : value;

  static List<String> _buildBases(
    String primary,
    String fallback,
    List<String> extras,
  ) {
    final bases = <String>{};
    for (final value in [primary, fallback, ...extras]) {
      final trimmed = _trimSlash(value.trim());
      if (trimmed.isNotEmpty) bases.add(trimmed);
    }
    return List.unmodifiable(bases);
  }

  @override
  String get id => 'saavn';

  @override
  String get name => 'Online music';

  @override
  String get description => 'Songs, albums, charts and playlists';

  @override
  IconData get icon => Icons.library_music_rounded;

  @override
  bool get isAvailable => true;

  // ---- Home & search --------------------------------------------------------

  /// Song shelves built from catalogue searches (the primary mirror returns
  /// ready-to-play 320 kbps links for these). Shown after the home modules.
  static const List<({String title, String query})> _homeShelfQueries = [
    (title: 'Top hits', query: 'top hits'),
    (title: 'Bollywood hits', query: 'bollywood hits'),
    (title: 'Punjabi hits', query: 'punjabi hits'),
    (title: 'Lo-fi & chill', query: 'lofi chill'),
    (title: 'English hits', query: 'english top hits'),
  ];

  @override
  Future<List<HomeSection>> homeSections() async {
    // Modules and search shelves are fetched in parallel: the modules give
    // charts/albums/playlists, the searches give ready-to-play song rows.
    final modulesFuture = _loadModules();
    final shelvesFuture = Future.wait(_homeShelfQueries.map((shelf) async {
      try {
        final tracks = await _searchTracks(shelf.query, limit: 20);
        return (title: shelf.title, tracks: _dedupeForShelf(tracks));
      } catch (_) {
        return (title: shelf.title, tracks: const <Track>[]);
      }
    }));

    final sections = <HomeSection>[];
    final modules = await modulesFuture;
    Map<String, dynamic> trending = const {};
    if (modules != null) {
      trending = modules['trending'] is Map
          ? Map<String, dynamic>.from(modules['trending'] as Map)
          : const {};
      // Trending entries carry no stream URL, so each one is completed from
      // the fallback mirror's song details.
      final trendingTracks = await _hydrateTrending(trending['songs']);
      if (trendingTracks.isNotEmpty) {
        sections.add(HomeSection(title: 'Trending songs', tracks: trendingTracks));
      }
    }

    final shelves = await shelvesFuture;
    final topHits = shelves.firstWhere((shelf) => shelf.title == 'Top hits', orElse: () => (title: 'Top hits', tracks: const <Track>[])).tracks;
    if (topHits.isNotEmpty) {
      sections.add(HomeSection(title: 'Top hits', tracks: topHits));
    }

    if (modules != null) {
      final charts = _collectionsFromList(modules['charts'], CollectionKind.playlist).take(10).toList();
      final albums = _collectionsFromList(modules['albums'], CollectionKind.album).take(12).toList();
      final playlists =
          _collectionsFromList(modules['playlists'], CollectionKind.playlist).take(10).toList();

      if (charts.isNotEmpty) {
        sections.add(HomeSection(title: 'Top charts', collections: charts));
      }
      if (albums.isNotEmpty) {
        sections.add(HomeSection(title: 'New albums', collections: albums));
      } else {
        final trendingAlbums = _collectionsFromList(trending['albums'], CollectionKind.album).take(12).toList();
        if (trendingAlbums.isNotEmpty) {
          sections.add(HomeSection(title: 'Trending albums', collections: trendingAlbums));
        }
      }
      if (playlists.isNotEmpty) {
        sections.add(HomeSection(title: 'Playlists for you', collections: playlists));
      }
    } else {
      // The modules endpoint is unavailable on the extra mirrors. Build the
      // playlist and album shelves from catalogue searches instead so Home
      // still offers collections the user can open and play.
      final collections = await _fallbackCollections();
      if (collections.albums.isNotEmpty) {
        sections.add(HomeSection(title: 'New albums', collections: collections.albums));
      }
      if (collections.playlists.isNotEmpty) {
        sections.add(HomeSection(title: 'Playlists for you', collections: collections.playlists));
      }
    }

    for (final shelf in shelves) {
      if (shelf.title == 'Top hits' || shelf.tracks.isEmpty) continue;
      sections.add(HomeSection(title: shelf.title, tracks: shelf.tracks));
    }

    if (sections.isEmpty) {
      final youtubeSections = await _youtubeHomeSections();
      if (youtubeSections.isNotEmpty) return youtubeSections;
      throw const SourceException(
        'Music is unavailable right now. Check your connection and try again.',
      );
    }
    return sections;
  }

  /// Builds Home shelves from the online fallback search when the primary
  /// catalogue is down. Shelf titles stay the same so the UI never exposes
  /// upstream service names.
  Future<List<HomeSection>> _youtubeHomeSections() async {
    final results = await Future.wait(_homeShelfQueries.map((shelf) async {
      try {
        final videos = await _youtube.search(shelf.query, limit: 12);
        return (
          title: shelf.title,
          tracks: _dedupeForShelf([for (final video in videos) video.toTrack()]),
        );
      } catch (_) {
        return (title: shelf.title, tracks: const <Track>[]);
      }
    }));
    return [
      for (final result in results)
        if (result.tracks.isNotEmpty)
          HomeSection(title: result.title, tracks: result.tracks),
    ];
  }

  /// Completes trending song entries (which arrive without `downloadUrl`) by
  /// fetching their details from the fallback mirror. Entries that already
  /// contain a stream URL are used as-is; failures are skipped.
  Future<List<Track>> _hydrateTrending(dynamic raw) async {
    if (raw is! List) return const [];
    final entries = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is Map) entries.add(Map<String, dynamic>.from(item));
      if (entries.length == 12) break;
    }
    final resolved = await Future.wait(entries.map((entry) async {
      final direct = trackFromJson(entry);
      if (direct != null) return direct;
      final rawId = (entry['id'] ?? '').toString().trim();
      if (rawId.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(rawId)) return null;
      return _fetchSongById(rawId);
    }));
    final tracks = <Track>[];
    final seen = <String>{};
    for (final track in resolved) {
      if (track != null && seen.add(track.id)) tracks.add(track);
    }
    return tracks;
  }

  Future<Track?> _fetchSongById(String rawId) async {
    try {
      final data = await _getJson('/songs/$rawId');
      final first = data is List && data.isNotEmpty
          ? data.first
          : (data is Map ? data : null);
      if (first is! Map) return null;
      return trackFromJson(Map<String, dynamic>.from(first));
    } catch (_) {
      return null;
    }
  }

  /// Drops duplicate titles (same song, different release) from a shelf.
  static List<Track> _dedupeForShelf(List<Track> tracks) {
    final seen = <String>{};
    final result = <Track>[];
    for (final track in tracks) {
      final key = '${track.title.toLowerCase()}|${track.artist.toLowerCase()}';
      if (seen.add(key)) result.add(track);
    }
    return result;
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final songsFuture = _searchTracks(trimmed, limit: 30);
    final albumsFuture = () async {
      try {
        return await _searchCollections('/search/albums', trimmed, CollectionKind.album, 10);
      } catch (_) {
        return <MusicCollection>[];
      }
    }();

    List<Track> songs = const [];
    var saavnFailed = false;
    try {
      songs = await songsFuture;
    } catch (_) {
      saavnFailed = true;
    }
    final albums = await albumsFuture;

    // JioSaavn failed or returned no songs: fall back to YouTube results.
    if (saavnFailed || songs.isEmpty) {
      try {
        final videos = await _youtube.search(trimmed, limit: 20);
        final youtubeTracks = [for (final video in videos) video.toTrack()];
        if (youtubeTracks.isNotEmpty) {
          return [
            SearchGroup(title: 'Songs', tracks: youtubeTracks),
            if (albums.isNotEmpty) SearchGroup(title: 'Albums', collections: albums),
          ];
        }
      } catch (_) {
        // The YouTube fallback is unavailable too; handled below.
      }
      if (saavnFailed && albums.isEmpty) {
        throw const SourceException(
          'Music search is unavailable right now. Check your connection and try again.',
        );
      }
    }

    return [
      if (songs.isNotEmpty) SearchGroup(title: 'Songs', tracks: songs),
      if (albums.isNotEmpty) SearchGroup(title: 'Albums', collections: albums),
    ];
  }

  Future<Map<String, dynamic>?> _loadModules() async {
    try {
      final data = await _getJson('/modules', {'language': AppConfig.saavnLanguages});
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  /// Builds playlist and album shelves from catalogue searches when the home
  /// modules endpoint is not available. Failures are skipped per query so a
  /// single bad search never blanks the shelves.
  Future<({List<MusicCollection> albums, List<MusicCollection> playlists})>
      _fallbackCollections() async {
    Future<List<MusicCollection>> load(
      String path,
      String query,
      CollectionKind kind,
    ) async {
      try {
        return await _searchCollections(path, query, kind, 6);
      } catch (_) {
        return const <MusicCollection>[];
      }
    }

    final playlistsFuture = Future.wait([
      for (final query in const ['top hits', 'bollywood hits', 'punjabi hits', 'lofi chill'])
        load('/search/playlists', query, CollectionKind.playlist),
    ]);
    final albumsFuture = Future.wait([
      for (final query in const ['top hits', 'bollywood hits', 'punjabi hits'])
        load('/search/albums', query, CollectionKind.album),
    ]);
    final playlistGroups = await playlistsFuture;
    final albumGroups = await albumsFuture;

    List<MusicCollection> flatten(List<List<MusicCollection>> groups, int limit) {
      final seen = <String>{};
      final collections = <MusicCollection>[];
      for (final group in groups) {
        for (final collection in group) {
          if (seen.add(collection.key)) collections.add(collection);
          if (collections.length == limit) return collections;
        }
      }
      return collections;
    }

    return (
      albums: flatten(albumGroups, 12),
      playlists: flatten(playlistGroups, 10),
    );
  }

  Future<List<Track>> _searchTracks(String query, {int limit = 30}) async {
    final data = await _getJson('/search/songs', {'query': query, 'limit': '$limit'});
    return _tracksFromList(data is Map ? data['results'] : null);
  }

  Future<List<MusicCollection>> _searchCollections(
    String path,
    String query,
    CollectionKind kind,
    int limit,
  ) async {
    final data = await _getJson(path, {'query': query, 'limit': '$limit'});
    return _collectionsFromList(data is Map ? data['results'] : null, kind);
  }

  // ---- Albums & playlists ---------------------------------------------------

  @override
  Future<List<Track>> collectionTracks(MusicCollection collection) async {
    if (collection.sourceId != id) return const [];
    final path = collection.kind == CollectionKind.album ? '/albums' : '/playlists';
    // Playlist endpoints default to only 10 songs on some mirrors, so ask for
    // a full-length list explicitly; album endpoints ignore the extra limit.
    final data = await _getJson(path, {
      'id': collection.id,
      if (collection.kind == CollectionKind.playlist) 'limit': '50',
    });
    final songs = data is Map ? data['songs'] : (data is List ? data : null);
    return _tracksFromList(songs);
  }

  // ---- Stream URL refresh ---------------------------------------------------

  /// JioSaavn CDN links are long-lived, but if one ever stops working the
  /// fallback mirror can hand out a fresh URL for the same song id.
  @override
  Future<Track> resolve(Track track) async {
    final rawId = rawIdOf(track.id);
    if (rawId == null) return track;
    final refreshed = await _fetchSongById(rawId);
    if (refreshed == null) return track;
    return refreshed.copyWith(
      artworkUrl: refreshed.artworkUrl ?? track.artworkUrl,
      album: refreshed.album ?? track.album,
    );
  }

  // ---- HTTP -----------------------------------------------------------------

  Future<dynamic> _getJson(String path, [Map<String, String>? query]) async {
    final preferred = _preferredBase;
    final ordered = <String>[
      if (preferred != null) preferred,
      for (final base in _bases)
        if (base != preferred) base,
    ];
    SourceException? lastError;
    for (final base in ordered) {
      try {
        final result = await _getFrom(base, path, query);
        _preferredBase = base;
        return result;
      } on SourceException catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? const SourceException('Music is unavailable right now.');
  }

  Future<dynamic> _getFrom(String base, String path, Map<String, String>? query) async {
    final uri = Uri.parse('$base$path').replace(queryParameters: query);
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const SourceException('Music is unreachable. Check your connection.');
    }
    if (response.statusCode != 200) {
      throw SourceException('The music service returned ${response.statusCode}.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const SourceException('The music service sent an unexpected response.');
    }
    if (decoded is Map &&
        (decoded['status'] == 'FAILED' || decoded['success'] == false)) {
      // Some mirrors answer with a 200 and an error envelope; treat that as a
      // failure so the next mirror is tried instead of returning nothing.
      throw const SourceException('Music is unavailable right now.');
    }
    if (decoded is Map && decoded.containsKey('data')) return decoded['data'];
    return decoded;
  }

  // ---- Parsing --------------------------------------------------------------

  List<Track> _tracksFromList(dynamic raw) {
    if (raw is! List) return const [];
    final tracks = <Track>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final track = trackFromJson(Map<String, dynamic>.from(item));
      if (track != null && seen.add(track.id)) tracks.add(track);
    }
    return tracks;
  }

  List<MusicCollection> _collectionsFromList(dynamic raw, CollectionKind kind) {
    if (raw is! List) return const [];
    final collections = <MusicCollection>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final collection = kind == CollectionKind.album ? albumFromJson(map) : playlistFromJson(map);
      if (collection != null && seen.add(collection.key)) collections.add(collection);
    }
    return collections;
  }

  /// Extracts the provider song id from a track id like `saavn:KGfDrbWe`.
  static String? rawIdOf(String trackId) {
    if (!trackId.startsWith('saavn:')) return null;
    final raw = trackId.substring('saavn:'.length);
    return RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(raw) ? raw : null;
  }

  /// Converts one JioSaavn song object (search result, trending entry or
  /// album/playlist song) into a playable [Track]. Returns null when the song
  /// has no usable id, title or stream URL.
  static Track? trackFromJson(Map<String, dynamic> json) {
    final rawId = (json['id'] ?? '').toString().trim();
    if (rawId.isEmpty || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(rawId)) return null;
    final title = _decodeHtml((json['name'] ?? json['title'] ?? '').toString()).trim();
    if (title.isEmpty) return null;
    final uri = _bestDownloadUrl(json['downloadUrl']);
    if (uri == null) return null;

    final seconds = int.tryParse((json['duration'] ?? '').toString().trim());
    final year = (json['year'] ?? '').toString().trim();
    final language = (json['language'] ?? '').toString().trim();
    return Track(
      id: 'saavn:$rawId',
      title: title,
      artist: _artistLine(json),
      album: _albumName(json['album']),
      artworkUrl: _bestImageUrl(json['image']),
      uri: uri,
      sourceId: 'saavn',
      duration: (seconds != null && seconds > 0) ? Duration(seconds: seconds) : null,
      extra: {
        if (language.isNotEmpty) 'language': language,
        if (year.isNotEmpty) 'year': year,
        if ((json['url'] ?? '').toString().isNotEmpty) 'permaUrl': json['url'],
      },
    );
  }

  /// Converts an album module/search entry into a [MusicCollection].
  static MusicCollection? albumFromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final title = _decodeHtml((json['name'] ?? json['title'] ?? '').toString()).trim();
    if (id.isEmpty || title.isEmpty) return null;
    // Album entries group artists differently across mirrors: a plain string
    // or list (primary mirror) or `{primary, featured, all}` (saavn.dev
    // shape). `_artistLine` understands all of them.
    final artistLine = _artistLine(json);
    final subtitle = artistLine == 'Unknown artist' ? '' : artistLine;
    final year = (json['year'] ?? '').toString().trim();
    return MusicCollection(
      id: id,
      sourceId: 'saavn',
      kind: CollectionKind.album,
      title: title,
      subtitle: subtitle,
      artworkUrl: _bestImageUrl(json['image']),
      year: year.isEmpty ? null : year,
      trackCount: int.tryParse((json['songCount'] ?? '').toString()),
    );
  }

  /// Upstream playlist/chart subtitles sometimes carry the service's own
  /// name (for example "JioSaavn"). The UI must not expose upstream source
  /// names, so such subtitles are dropped.
  static final RegExp _upstreamSourceName = RegExp(
    r'jiosaavn|saavn|youtube',
    caseSensitive: false,
  );

  /// Converts a chart or playlist entry into a [MusicCollection].
  static MusicCollection? playlistFromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final title = _decodeHtml((json['title'] ?? json['name'] ?? '').toString()).trim();
    if (id.isEmpty || title.isEmpty) return null;
    final rawSubtitle =
        _decodeHtml((json['subtitle'] ?? json['description'] ?? '').toString()).trim();
    final subtitle = _upstreamSourceName.hasMatch(rawSubtitle) ? '' : rawSubtitle;
    final year = (json['year'] ?? '').toString().trim();
    return MusicCollection(
      id: id,
      sourceId: 'saavn',
      kind: CollectionKind.playlist,
      title: title,
      subtitle: subtitle,
      artworkUrl: _bestImageUrl(json['image']),
      year: year.isEmpty ? null : year,
      trackCount: int.tryParse((json['songCount'] ?? '').toString()),
    );
  }

  static String _artistLine(Map<String, dynamic> json) {
    final primary = _namesFrom(json['primaryArtists']);
    if (primary.isNotEmpty) return primary;

    final rawArtists = json['artists'];
    if (rawArtists is Map) {
      // saavn.dev-style detail responses group artists as
      // { primary: [...], featured: [...], all: [...] }.
      for (final key in const ['primary', 'featured', 'all']) {
        final names = _namesFrom(rawArtists[key]);
        if (names.isNotEmpty) return names;
      }
    }
    if (rawArtists is List) {
      final entries = rawArtists
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final singers = entries
          .where((artist) => const {'singer', 'primary_artists'}.contains((artist['role'] ?? '').toString()))
          .toList();
      final chosen = singers.isNotEmpty ? singers : entries;
      final names = <String>[];
      for (final artist in chosen) {
        final name = _decodeHtml((artist['name'] ?? '').toString()).trim();
        if (name.isNotEmpty && !names.contains(name)) names.add(name);
        if (names.length == 3) break;
      }
      if (names.isNotEmpty) return names.join(', ');
    } else if (rawArtists is String && rawArtists.trim().isNotEmpty) {
      return _cleanText(rawArtists);
    }
    return 'Unknown artist';
  }

  /// Reads a comma-separated string, a list of names or a list of artist maps.
  static String _namesFrom(dynamic value) {
    if (value is String) return _cleanText(value);
    if (value is List) {
      final names = <String>[];
      for (final item in value) {
        String? name;
        if (item is String) {
          name = item;
        } else if (item is Map) {
          name = (item['name'] ?? '').toString();
        }
        final cleaned = _decodeHtml(name ?? '').trim();
        if (cleaned.isNotEmpty && !names.contains(cleaned)) names.add(cleaned);
        if (names.length == 3) break;
      }
      return names.join(', ');
    }
    return '';
  }

  static String? _albumName(dynamic album) {
    String raw;
    if (album is Map) {
      raw = (album['name'] ?? '').toString();
    } else if (album is String) {
      raw = album;
    } else {
      return null;
    }
    final name = _decodeHtml(raw).trim();
    return name.isEmpty ? null : name;
  }

  static String? _bestImageUrl(dynamic image) {
    if (image is String) return _validHttpUrl(image);
    if (image is! List) return null;
    String? best;
    var bestScore = -1;
    for (final item in image) {
      if (item is! Map) continue;
      final link = _validHttpUrl((item['link'] ?? item['url'] ?? '').toString());
      if (link == null) continue;
      final quality = (item['quality'] ?? '').toString().toLowerCase();
      final match = RegExp(r'^(\d+)x(\d+)$').firstMatch(quality);
      final score = match != null
          ? int.parse(match.group(1)!)
          : (int.tryParse(RegExp(r'(\d+)x(\d+)').firstMatch(link)?.group(1) ?? '') ?? 0);
      if (score >= bestScore) {
        bestScore = score;
        best = link;
      }
    }
    return best;
  }

  static String? _bestDownloadUrl(dynamic downloads) {
    if (downloads is! List) return null;
    String? best;
    var bestScore = -1;
    for (final item in downloads) {
      if (item is! Map) continue;
      final link = _validHttpUrl((item['link'] ?? item['url'] ?? '').toString());
      if (link == null) continue;
      final quality = (item['quality'] ?? '').toString().toLowerCase();
      final score = int.tryParse(quality.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (score > bestScore) {
        bestScore = score;
        best = link;
      }
    }
    return best;
  }

  static String? _validHttpUrl(String raw) {
    final value = raw.trim();
    if (!value.startsWith('http://') && !value.startsWith('https://')) return null;
    return value;
  }

  static String _cleanText(String raw) =>
      _decodeHtml(raw).replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _decodeHtml(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
  }

  @override
  void dispose() {
    _client.close();
    if (_ownsYouTube) _youtube.dispose();
  }
}
