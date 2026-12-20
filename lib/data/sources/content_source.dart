import 'package:flutter/material.dart';

import '../../models/music_collection.dart';
import '../../models/podcast_show.dart';
import '../../models/track.dart';

/// A titled group of content shown on Home.
class HomeSection {
  const HomeSection({
    required this.title,
    this.tracks = const [],
    this.shows = const [],
    this.collections = const [],
  });

  final String title;
  final List<Track> tracks;
  final List<PodcastShow> shows;

  /// Albums and playlists opened through [ContentSource.collectionTracks].
  final List<MusicCollection> collections;

  bool get isEmpty => tracks.isEmpty && shows.isEmpty && collections.isEmpty;
}

/// A titled group of search results.
class SearchGroup {
  const SearchGroup({
    required this.title,
    this.tracks = const [],
    this.shows = const [],
    this.collections = const [],
  });

  final String title;
  final List<Track> tracks;
  final List<PodcastShow> shows;
  final List<MusicCollection> collections;

  bool get isEmpty => tracks.isEmpty && shows.isEmpty && collections.isEmpty;
}

/// Thrown by a source when a request fails; the message is shown to the user.
class SourceException implements Exception {
  const SourceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// **Plugin API** — implement this class to plug a new catalogue into Lyr.
///
/// Return [Track]s whose [Track.uri] is a direct audio URL (or file URI) the
/// player can open, set [Track.sourceId] to your [id], and register an
/// instance in `bootstrap()` (see `lib/bootstrap.dart`). Home and Search pick
/// it up automatically. See `docs/PLUGIN_API.md` for a full walkthrough.
abstract class ContentSource {
  /// Stable, unique identifier, e.g. `'radio'`. Stored in favourites and
  /// playlists, so never change it after release.
  String get id;

  /// Name shown in the UI.
  String get name;

  /// One-line description for docs and settings.
  String get description;

  /// Icon shown next to content from this source.
  IconData get icon;

  /// Whether the source can currently be used (configured, enabled, ...).
  bool get isAvailable;

  /// Shelves shown on the Home page. Called on refresh; may hit the network.
  Future<List<HomeSection>> homeSections();

  /// Searches the source. Return an empty list when nothing matches.
  Future<List<SearchGroup>> search(String query);

  /// Called right before playback. Override to refresh expiring stream URLs.
  Future<Track> resolve(Track track) async => track;

  /// Loads every track of an album or playlist returned in [homeSections] or
  /// [search]. The default returns nothing for sources without collections.
  Future<List<Track>> collectionTracks(MusicCollection collection) async => const [];

  /// Release any resources (HTTP clients, caches).
  void dispose() {}
}
