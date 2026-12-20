import 'package:audio_service/audio_service.dart';

/// What a [Track] represents. Radio stations never end and have no seek bar;
/// episodes remember where you stopped.
enum TrackKind { song, radio, episode }

/// The single playable item type used across the app. Radio stations and
/// podcast episodes are both [Track]s so one queue and one player can handle
/// everything.
class Track {
  const Track({
    required this.id,
    required this.title,
    this.artist = '',
    this.album,
    this.artworkUrl,
    required this.uri,
    required this.sourceId,
    this.duration,
    this.isLive = false,
    this.kind = TrackKind.song,
    this.description,
    this.extra = const {},
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final String? artworkUrl;

  /// The URL (or file URI) the player loads. For sources with expiring links
  /// [ContentSource.resolve] refreshes it before playback.
  final String uri;
  final String sourceId;
  final Duration? duration;
  final bool isLive;
  final TrackKind kind;
  final String? description;
  final Map<String, dynamic> extra;

  bool get isPlayable => uri.trim().isNotEmpty;
  bool get isEpisode => kind == TrackKind.episode;
  bool get isRadio => kind == TrackKind.radio;

  /// A short one-line description used under the title in lists.
  String get subtitle {
    if (artist.isNotEmpty && album != null && album!.isNotEmpty && album != artist) {
      return '$artist · $album';
    }
    if (artist.isNotEmpty) return artist;
    if (album != null && album!.isNotEmpty) return album!;
    return kind == TrackKind.radio ? 'Live radio' : 'Unknown artist';
  }

  Track copyWith({
    String? title,
    String? artist,
    String? album,
    String? artworkUrl,
    String? uri,
    Duration? duration,
    String? description,
    Map<String, dynamic>? extra,
  }) {
    return Track(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      uri: uri ?? this.uri,
      sourceId: sourceId,
      duration: duration ?? this.duration,
      isLive: isLive,
      kind: kind,
      description: description ?? this.description,
      extra: extra ?? this.extra,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'artworkUrl': artworkUrl,
        'uri': uri,
        'sourceId': sourceId,
        'durationMs': duration?.inMilliseconds,
        'isLive': isLive,
        'kind': kind.name,
        'description': description,
        'extra': extra,
      };

  factory Track.fromJson(Map<String, dynamic> json) {
    final rawDuration = json['durationMs'];
    final kindName = json['kind'] as String?;
    return Track(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Unknown title',
      artist: json['artist'] as String? ?? '',
      album: json['album'] as String?,
      artworkUrl: json['artworkUrl'] as String?,
      uri: json['uri'] as String? ?? '',
      sourceId: json['sourceId'] as String? ?? '',
      duration: rawDuration is num ? Duration(milliseconds: rawDuration.toInt()) : null,
      isLive: json['isLive'] == true,
      kind: TrackKind.values.firstWhere(
        (value) => value.name == kindName,
        orElse: () => TrackKind.song,
      ),
      description: json['description'] as String?,
      extra: json['extra'] is Map
          ? Map<String, dynamic>.from(json['extra'] as Map)
          : const <String, dynamic>{},
    );
  }

  /// Converts to the platform-facing media item shown in notifications,
  /// lock screens and the browser's media session.
  MediaItem toMediaItem() {
    final art = artworkUrl;
    return MediaItem(
      id: id,
      title: title,
      artist: artist.isEmpty ? null : artist,
      album: album,
      artUri: (art != null && art.isNotEmpty) ? Uri.tryParse(art) : null,
      duration: isLive ? null : duration,
      isLive: isLive,
      extras: {
        'sourceId': sourceId,
        'kind': kind.name,
      },
    );
  }

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
