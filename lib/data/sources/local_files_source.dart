import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../models/track.dart';
import 'content_source.dart';
import 'local_file_store.dart';

/// Audio files the user added from this device. Tracks are persisted by the
/// library; this source exposes them to Home and Search and handles picking.
class LocalFilesSource extends ContentSource {
  LocalFilesSource(this._tracksProvider);

  final List<Track> Function() _tracksProvider;

  @override
  String get id => 'local';

  @override
  String get name => 'On this device';

  @override
  String get description => 'Audio files you added from this device';

  @override
  IconData get icon => Icons.folder_rounded;

  @override
  bool get isAvailable => true;

  @override
  Future<List<HomeSection>> homeSections() async {
    final tracks = _tracksProvider();
    if (tracks.isEmpty) return const [];
    return [
      HomeSection(title: 'On this device', tracks: tracks.take(20).toList()),
    ];
  }

  @override
  Future<List<SearchGroup>> search(String query) async {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final tracks = _tracksProvider()
        .where((track) =>
            track.title.toLowerCase().contains(needle) || track.artist.toLowerCase().contains(needle))
        .take(30)
        .toList();
    return [
      if (tracks.isNotEmpty) SearchGroup(title: 'On this device', tracks: tracks),
    ];
  }

  /// Opens the system file picker and returns the chosen files as tracks
  /// ready to be added to the library. Returns an empty list if cancelled.
  Future<List<Track>> pickAudioFiles() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choose audio files',
      type: FileType.audio,
    );
    final tracks = <Track>[];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final guess = guessTrackFromFileName(file.name);
      final id = 'local:${DateTime.now().microsecondsSinceEpoch}:$i';
      try {
        final uri = await persistPickedAudio(file, id);
        if (uri.isEmpty) continue;
        tracks.add(Track(
          id: id,
          title: guess.title,
          artist: guess.artist.isEmpty ? 'Unknown artist' : guess.artist,
          uri: uri,
          sourceId: 'local',
          extra: {'fileName': file.name},
        ));
      } catch (_) {
        // Skip files that could not be read (for example, removed mid-copy).
      }
    }
    return tracks;
  }
}
