import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../core/utils/formatters.dart';
import '../../models/track.dart';

class YouTubeException implements Exception {
  const YouTubeException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One YouTube video returned by search, converted to a playable [Track] with
/// a `youtube://<videoId>` placeholder URI that is resolved to a real audio
/// stream URL just before playback.
class YouTubeVideo {
  const YouTubeVideo({
    required this.videoId,
    required this.title,
    this.author = '',
    this.duration,
    this.thumbnailUrl,
  });

  final String videoId;
  final String title;
  final String author;
  final Duration? duration;
  final String? thumbnailUrl;

  String get thumbnail => thumbnailUrl ?? 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

  Track toTrack() => Track(
        id: 'youtube:$videoId',
        title: title,
        artist: author.isEmpty ? 'Unknown artist' : author,
        artworkUrl: thumbnail,
        uri: 'youtube://$videoId',
        sourceId: 'youtube',
        duration: duration,
        extra: {'videoId': videoId},
      );
}

/// YouTube audio fallback service.
///
/// Two transports are used so the fallback works on Android and in the browser:
///  * InnerTube directly (search with the WEB client, audio streams with the
///    ANDROID_VR client). Works on native platforms; browsers block it (CORS).
///  * Invidious public API, which sends CORS headers and returns direct audio
///    stream URLs. Used on the web and whenever InnerTube fails.
///
/// Audio streams are audio-only adaptive formats (AAC/MP4 preferred, then Opus).
class YouTubeAudioService {
  YouTubeAudioService({http.Client? client, List<String>? invidiousBases})
      : _client = client ?? http.Client(),
        _invidiousBases = (invidiousBases ??
                [AppConfig.invidiousApiBase, ...AppConfig.invidiousFallbackBases])
            .map(_trimSlash)
            .where((base) => base.isNotEmpty)
            .toSet()
            .toList();

  final http.Client _client;
  final List<String> _invidiousBases;
  String? _preferredInvidiousBase;

  static const String _innerTubeBase = 'https://www.youtube.com/youtubei/v1';
  static const String _browserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
  static const String _androidUserAgent =
      'com.google.android.youtube/19.09.37 (Linux; U; Android 11) gzip';
  static const Duration _streamTtl = Duration(minutes: 20);

  static const Map<String, String> _webClient = {
    'clientName': 'WEB',
    'clientVersion': '2.20241219.01.00',
    'hl': 'en',
    'gl': 'US',
  };
  static const Map<String, dynamic> _vrClient = {
    'clientName': 'ANDROID_VR',
    'clientVersion': '1.60.19',
    'deviceMake': 'Oculus',
    'deviceModel': 'Quest 3',
    'androidSdkVersion': 32,
    'osName': 'Android',
    'osVersion': '12L',
    'hl': 'en',
    'gl': 'US',
  };

  static final RegExp _validVideoId = RegExp(r'^[A-Za-z0-9_-]{11}$');
  final Map<String, ({Uri uri, DateTime at})> _streamCache = {};

  static String _trimSlash(String value) =>
      value.endsWith('/') ? value.substring(0, value.length - 1) : value;

  // ---- Public API -----------------------------------------------------------

  /// Searches YouTube. Uses InnerTube on native platforms and Invidious on the
  /// web (or when InnerTube fails). Throws [YouTubeException] when every
  /// transport fails.
  Future<List<YouTubeVideo>> search(String query, {int limit = 15}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    if (!kIsWeb) {
      final direct = await _innerTubeSearch(trimmed);
      if (direct.isNotEmpty) return direct.take(limit).toList();
    }
    final invidious = await _invidiousSearch(trimmed);
    if (invidious.isNotEmpty) return invidious.take(limit).toList();
    throw const YouTubeException('Online music is unavailable right now.');
  }

  /// Resolves the best audio-only stream URL for [videoId], or null when no
  /// transport can provide one.
  Future<Uri?> streamUriFor(String videoId) async {
    if (!_validVideoId.hasMatch(videoId)) return null;
    final cached = _streamCache[videoId];
    if (cached != null && DateTime.now().difference(cached.at) < _streamTtl) {
      return cached.uri;
    }
    String? url;
    if (!kIsWeb) url = await _innerTubeAudioUrl(videoId);
    url ??= await _invidiousAudioUrlFor(videoId);
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    _streamCache[videoId] = (uri: uri, at: DateTime.now());
    return uri;
  }

  /// Turns a `youtube:<videoId>` track into a playable track with a fresh
  /// stream URL. Returns null for other tracks or when resolution fails.
  Future<Track?> resolveTrack(Track track) async {
    final videoId = videoIdFromTrackId(track.id);
    if (videoId == null) return null;
    final uri = await streamUriFor(videoId);
    if (uri == null) return null;
    return track.copyWith(uri: uri.toString());
  }

  /// Finds the same recording on YouTube for a track from another source
  /// (used when a JioSaavn stream fails to load). The returned track keeps the
  /// original title/artist/artwork so the queue does not jump, and carries a
  /// ready-to-play audio stream URL.
  Future<Track?> fallbackForTrack(Track source) async {
    if (source.isRadio || source.isEpisode) return null;
    final title = cleanTrackTitle(source.title);
    if (title.isEmpty) return null;
    final artist = _primaryArtist(source.artist);
    final query = [title, artist].where((part) => part.isNotEmpty).join(' ');

    List<YouTubeVideo> candidates;
    try {
      candidates = await search(query, limit: 10);
    } catch (_) {
      return null;
    }
    final match = bestMatch(
      title: source.title,
      artist: source.artist,
      duration: source.duration,
      candidates: candidates,
    );
    if (match == null) return null;
    final uri = await streamUriFor(match.videoId);
    if (uri == null) return null;

    return Track(
      id: 'youtube:${match.videoId}',
      title: source.title,
      artist: source.artist,
      album: source.album,
      artworkUrl: source.artworkUrl ?? match.thumbnail,
      uri: uri.toString(),
      sourceId: 'youtube',
      duration: source.duration ?? match.duration,
      kind: source.kind,
      description: source.description,
      extra: {
        ...source.extra,
        'videoId': match.videoId,
        'fallbackFrom': source.id,
        'youtubeTitle': match.title,
        'youtubeAuthor': match.author,
      },
    );
  }

  // ---- Video id helpers -----------------------------------------------------

  /// Extracts the 11-character video id from a `youtube:<id>` track id.
  static String? videoIdFromTrackId(String trackId) {
    if (!trackId.startsWith('youtube:')) return null;
    final raw = trackId.substring('youtube:'.length);
    return _validVideoId.hasMatch(raw) ? raw : null;
  }

  // ---- InnerTube transport (native platforms) -------------------------------

  Future<List<YouTubeVideo>> _innerTubeSearch(String query) async {
    final response = await _postJson(
      '$_innerTubeBase/search?prettyPrint=false',
      {
        'context': {'client': _webClient},
        'query': query,
      },
      userAgent: _browserUserAgent,
    );
    if (response == null) return const [];
    return parseInnerTubeSearch(response);
  }

  Future<String?> _innerTubeAudioUrl(String videoId) async {
    final response = await _postJson(
      '$_innerTubeBase/player?prettyPrint=false',
      {
        'context': {'client': _vrClient},
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      },
      userAgent: _androidUserAgent,
    );
    if (response == null) return null;
    final status = response['playabilityStatus'];
    if (status is Map && status['status'] != 'OK') return null;
    final streaming = response['streamingData'];
    if (streaming is! Map) return null;
    final formats = streaming['adaptiveFormats'];
    if (formats is! List) return null;
    return pickInnerTubeAudioUrl(formats);
  }

  Future<Map<String, dynamic>?> _postJson(
    String url,
    Map<String, dynamic> body, {
    required String userAgent,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'User-Agent': userAgent,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  // ---- Invidious transport (web + fallback) ---------------------------------

  Future<List<YouTubeVideo>> _invidiousSearch(String query) async {
    final result = await _invidiousGet('/api/v1/search', {'q': query, 'type': 'video'});
    if (result == null) return const [];
    return parseInvidiousSearch(result.data);
  }

  Future<String?> _invidiousAudioUrlFor(String videoId) async {
    final result = await _invidiousGet(
      '/api/v1/videos/$videoId',
      {'fields': 'title,author,lengthSeconds,adaptiveFormats'},
    );
    if (result == null || result.data is! Map) return null;
    final formats = (result.data as Map)['adaptiveFormats'];
    if (formats is! List) return null;
    return pickInvidiousAudioUrl(formats, result.base);
  }

  Future<({String base, dynamic data})?> _invidiousGet(
    String path, [
    Map<String, String>? query,
  ]) async {
    final ordered = <String>{
      if (_preferredInvidiousBase != null) _preferredInvidiousBase!,
      ..._invidiousBases,
    }.toList();
    for (final base in ordered) {
      try {
        final uri = Uri.parse('$base$path').replace(queryParameters: query);
        final response = await _client
            .get(uri, headers: const {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) continue;
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        _preferredInvidiousBase = base;
        return (base: base, data: decoded);
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  // ---- Parsing (exposed for tests) ------------------------------------------

  /// Collects every `videoRenderer` from an InnerTube search response.
  static List<YouTubeVideo> parseInnerTubeSearch(Map<String, dynamic> json) {
    final videos = <YouTubeVideo>[];
    final seen = <String>{};
    void walk(dynamic node) {
      if (node is Map) {
        final renderer = node['videoRenderer'];
        if (renderer is Map) {
          final video = _videoFromRenderer(Map<String, dynamic>.from(renderer));
          if (video != null && seen.add(video.videoId)) videos.add(video);
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final value in node) {
          walk(value);
        }
      }
    }

    walk(json['contents'] ?? json);
    return videos;
  }

  static YouTubeVideo? _videoFromRenderer(Map<String, dynamic> renderer) {
    final id = (renderer['videoId'] ?? '').toString().trim();
    if (!_validVideoId.hasMatch(id)) return null;
    final title = _runsText(renderer['title']);
    if (title.isEmpty) return null;
    final owner = _runsText(renderer['ownerText']);
    final author = owner.isNotEmpty ? owner : _runsText(renderer['longBylineText']);
    final duration = parseLengthText(_simpleText(renderer['lengthText']));
    String? thumbnail;
    final thumb = renderer['thumbnail'];
    if (thumb is Map && thumb['thumbnails'] is List) {
      for (final item in thumb['thumbnails'] as List) {
        if (item is Map && item['url'] is String) thumbnail = item['url'] as String;
      }
    }
    return YouTubeVideo(
      videoId: id,
      title: title,
      author: author,
      duration: duration,
      thumbnailUrl: thumbnail,
    );
  }

  /// Converts an Invidious `/api/v1/search` list into videos.
  static List<YouTubeVideo> parseInvidiousSearch(dynamic json) {
    if (json is! List) return const [];
    final videos = <YouTubeVideo>[];
    final seen = <String>{};
    for (final item in json) {
      if (item is! Map) continue;
      if (item['type'] != null && item['type'] != 'video') continue;
      if (item['liveNow'] == true) continue;
      final id = (item['videoId'] ?? '').toString().trim();
      if (!_validVideoId.hasMatch(id) || !seen.add(id)) continue;
      final title = (item['title'] ?? '').toString().trim();
      if (title.isEmpty) continue;
      final rawSeconds = item['lengthSeconds'];
      final seconds = rawSeconds is num
          ? rawSeconds.toInt()
          : int.tryParse(rawSeconds?.toString() ?? '');
      final duration = (seconds != null && seconds > 0) ? Duration(seconds: seconds) : null;
      videos.add(YouTubeVideo(
        videoId: id,
        title: title,
        author: (item['author'] ?? '').toString().trim(),
        duration: duration,
      ));
    }
    return videos;
  }

  /// Picks the best audio-only URL from InnerTube `adaptiveFormats`.
  static String? pickInnerTubeAudioUrl(List<dynamic> formats) {
    final entries = <({String type, int bitrate, String url})>[];
    for (final format in formats) {
      if (format is! Map) continue;
      final mime = (format['mimeType'] ?? '').toString();
      final url = (format['url'] ?? '').toString().trim();
      if (!mime.startsWith('audio/') || !_isHttpUrl(url)) continue;
      entries.add((
        type: mime,
        bitrate: int.tryParse((format['bitrate'] ?? '').toString()) ?? 0,
        url: url,
      ));
    }
    return _chooseAudio(entries);
  }

  /// Picks the best audio-only URL from Invidious `adaptiveFormats`.
  static String? pickInvidiousAudioUrl(List<dynamic> formats, String base) {
    final entries = <({String type, int bitrate, String url})>[];
    for (final format in formats) {
      if (format is! Map) continue;
      final type = (format['type'] ?? '').toString();
      var url = (format['url'] ?? '').toString().trim();
      if (!type.startsWith('audio/') || url.isEmpty) continue;
      if (url.startsWith('/')) url = '$base$url';
      if (!_isHttpUrl(url)) continue;
      entries.add((
        type: type,
        bitrate: int.tryParse((format['bitrate'] ?? '').toString()) ?? 0,
        url: url,
      ));
    }
    return _chooseAudio(entries);
  }

  static String? _chooseAudio(List<({String type, int bitrate, String url})> entries) {
    if (entries.isEmpty) return null;
    // AAC/MP4 plays everywhere (Android, Chrome, Firefox, Safari); use the
    // highest-bitrate MP4 audio when present, otherwise the best of the rest.
    final mp4 = entries.where((entry) => entry.type.startsWith('audio/mp4')).toList();
    final pool = mp4.isNotEmpty ? mp4 : entries;
    pool.sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return pool.first.url;
  }

  /// Parses `m:ss` or `h:mm:ss` into a duration.
  static Duration? parseLengthText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !trimmed.contains(':')) return null;
    final parts = trimmed.split(':').map((part) => int.tryParse(part.trim())).toList();
    if (parts.any((part) => part == null || part < 0)) return null;
    var seconds = 0;
    for (final part in parts) {
      seconds = seconds * 60 + part!;
    }
    return seconds > 0 ? Duration(seconds: seconds) : null;
  }

  /// Chooses the search result that best matches a wanted recording: title
  /// words in common, artist names present, duration close to the original and
  /// penalties for karaoke/cover/reaction style videos.
  static YouTubeVideo? bestMatch({
    required String title,
    String artist = '',
    Duration? duration,
    required List<YouTubeVideo> candidates,
  }) {
    if (candidates.isEmpty) return null;
    final wantedTitle = _tokens(title);
    if (wantedTitle.isEmpty) return null;
    final wantedArtist = _tokens(artist);
    final wantedLower = title.toLowerCase();

    YouTubeVideo? best;
    var bestScore = 0.0;
    for (final candidate in candidates) {
      final candidateTitle = _tokens(candidate.title);
      if (candidateTitle.isEmpty) continue;
      final overlap = wantedTitle.where(candidateTitle.contains).length / wantedTitle.length;
      if (overlap < 0.6) continue;

      var score = overlap * 4.0;
      if (wantedArtist.isNotEmpty) {
        final pool = _tokens('${candidate.title} ${candidate.author}');
        final artistHits = wantedArtist.where(pool.contains).length / wantedArtist.length;
        score += artistHits * 2.0;
      }
      if (duration != null && duration > Duration.zero && candidate.duration != null) {
        final diff = (duration.inSeconds - candidate.duration!.inSeconds).abs();
        if (diff <= 5) {
          score += 2.0;
        } else if (diff <= 15) {
          score += 1.0;
        } else if (diff > 75) {
          score -= 1.5;
        }
      }
      final lower = candidate.title.toLowerCase();
      for (final word in const [
        'karaoke',
        'cover',
        'reaction',
        'teaser',
        'trailer',
        'interview',
        'shorts',
        'making of',
        'behind the scenes',
        'slowed',
        'reverb',
        '8d',
      ]) {
        if (lower.contains(word) && !wantedLower.contains(word)) score -= 1.5;
      }
      if (score > bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    return bestScore >= 3.2 ? best : null;
  }

  static const Set<String> _stopWords = {
    'the',
    'and',
    'with',
    'from',
    'feat',
    'ft',
    'official',
    'video',
    'audio',
    'lyrics',
    'lyric',
    'full',
    'song',
    'hd',
    '4k',
    'mv',
  };

  static Set<String> _tokens(String input) {
    final cleaned = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u00c0-\u024f]+'), ' ');
    return cleaned
        .split(' ')
        .where((token) => token.length > 1 && !_stopWords.contains(token))
        .toSet();
  }

  static String _runsText(dynamic value) {
    if (value is Map) {
      final simple = value['simpleText'];
      if (simple is String) return simple.trim();
      final runs = value['runs'];
      if (runs is List) {
        return runs
            .whereType<Map>()
            .map((run) => (run['text'] ?? '').toString())
            .join()
            .trim();
      }
    }
    if (value is String) return value.trim();
    return '';
  }

  static String _simpleText(dynamic value) {
    if (value is Map && value['simpleText'] is String) return (value['simpleText'] as String).trim();
    return _runsText(value);
  }

  static bool _isHttpUrl(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  /// First one or two artist names, used to keep the YouTube query focused.
  static String _primaryArtist(String artist) {
    final parts = artist
        .split(RegExp(r',|&|;| feat\.? | ft\.? | featuring ', caseSensitive: false))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    return parts.join(' ');
  }

  void dispose() {
    _client.close();
  }
}
