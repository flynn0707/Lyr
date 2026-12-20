import '../../models/track.dart';
import 'content_source.dart';

/// Holds every registered [ContentSource]. Built-in sources and third-party
/// plugins are all registered here.
class SourceRegistry {
  final List<ContentSource> _sources = [];

  void register(ContentSource source) {
    if (_sources.any((existing) => existing.id == source.id)) {
      throw ArgumentError('A source with id "${source.id}" is already registered');
    }
    _sources.add(source);
  }

  List<ContentSource> get all => List.unmodifiable(_sources);

  /// Sources that are available right now (for example Subsonic only after
  /// it has been configured).
  List<ContentSource> get available =>
      _sources.where((source) => source.isAvailable).toList(growable: false);

  ContentSource? byId(String id) {
    for (final source in _sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  /// Lets the owning source refresh a track's stream URL before playback.
  Future<Track> resolveTrack(Track track) {
    final source = byId(track.sourceId);
    if (source == null) return Future.value(track);
    return source.resolve(track);
  }

  void disposeAll() {
    for (final source in _sources) {
      source.dispose();
    }
  }
}
