/// A show from a podcast directory or an RSS feed. Episodes are loaded on
/// demand from [feedUrl].
class PodcastShow {
  const PodcastShow({
    required this.id,
    required this.title,
    this.publisher = '',
    this.artworkUrl,
    required this.feedUrl,
    this.genre = '',
    this.episodeCount,
  });

  final String id;
  final String title;
  final String publisher;
  final String? artworkUrl;
  final String feedUrl;
  final String genre;
  final int? episodeCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'publisher': publisher,
        'artworkUrl': artworkUrl,
        'feedUrl': feedUrl,
        'genre': genre,
        'episodeCount': episodeCount,
      };

  factory PodcastShow.fromJson(Map<String, dynamic> json) {
    return PodcastShow(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Untitled show',
      publisher: json['publisher'] as String? ?? '',
      artworkUrl: json['artworkUrl'] as String?,
      feedUrl: json['feedUrl'] as String? ?? '',
      genre: json['genre'] as String? ?? '',
      episodeCount: (json['episodeCount'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) => other is PodcastShow && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
