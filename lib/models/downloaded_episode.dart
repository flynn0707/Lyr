import 'track.dart';

/// A track (currently podcast episodes) saved on the device for offline
/// listening. The [track] snapshot keeps its metadata; [fileUri] points at the
/// downloaded audio file in app storage.
class DownloadedEpisode {
  const DownloadedEpisode({
    required this.track,
    required this.fileUri,
    required this.sizeBytes,
    required this.downloadedAt,
  });

  final Track track;
  final String fileUri;
  final int sizeBytes;
  final DateTime downloadedAt;

  Map<String, dynamic> toJson() => {
        'track': track.toJson(),
        'fileUri': fileUri,
        'sizeBytes': sizeBytes,
        'downloadedAt': downloadedAt.toIso8601String(),
      };

  factory DownloadedEpisode.fromJson(Map<String, dynamic> json) {
    final rawTrack = json['track'];
    if (rawTrack is! Map) {
      throw const FormatException('Downloaded episode has no track');
    }
    return DownloadedEpisode(
      track: Track.fromJson(Map<String, dynamic>.from(rawTrack)),
      fileUri: json['fileUri'] as String? ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      downloadedAt: DateTime.tryParse(json['downloadedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
