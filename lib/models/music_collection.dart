enum CollectionKind { album, playlist }

/// An album or playlist shown as a card on Home or in Search. Its tracks are
/// loaded on demand through `ContentSource.collectionTracks`.
class MusicCollection {
  const MusicCollection({
    required this.id,
    required this.sourceId,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.artworkUrl,
    this.year,
    this.trackCount,
  });

  /// The source's own identifier for this album or playlist.
  final String id;

  /// The `ContentSource.id` that can load this collection's tracks.
  final String sourceId;
  final CollectionKind kind;
  final String title;

  /// Artist line for albums, or a short description for playlists.
  final String subtitle;
  final String? artworkUrl;
  final String? year;
  final int? trackCount;

  String get kindLabel => kind == CollectionKind.album ? 'Album' : 'Playlist';

  /// Globally unique key (`source:kind:id`).
  String get key => '$sourceId:${kind.name}:$id';

  @override
  bool operator ==(Object other) => other is MusicCollection && other.key == key;

  @override
  int get hashCode => key.hashCode;
}
