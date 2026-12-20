import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:lyr/data/downloads/download_file_store.dart';
import 'package:lyr/models/track.dart';
import 'package:lyr/state/download_controller.dart';
import 'package:lyr/state/library_controller.dart';

/// Full download chain on the host: real DownloadFileStore (streaming to
/// disk), real DownloadController and real LibraryController, fed by a local
/// HTTP server. Only path_provider and Android playback are outside this test.
void main() {
  test('download -> saved file -> local URI for offline playback -> persisted -> removed', () async {
    final tempDir = await Directory.systemTemp.createTemp('lyr_e2e_');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final audio = List<int>.generate(40 * 1024, (i) => i % 251);
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/episode.mp3') {
        response.headers.contentType = ContentType('audio', 'mpeg');
        response.contentLength = audio.length;
        response.add(audio);
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    });

    try {
      final db = await databaseFactoryMemory
          .openDatabase('e2e_${DateTime.now().microsecondsSinceEpoch}.db');
      final library = LibraryController(db);
      await library.load();
      final store = DownloadFileStore(directoryProvider: () async => tempDir);
      final downloads = DownloadController(library: library, store: store);

      final episode = Track(
        id: 'podcast:itunes:9:hash123',
        title: 'Episode One',
        artist: 'Test Show',
        uri: 'http://${server.address.address}:${server.port}/episode.mp3',
        sourceId: 'podcasts',
        kind: TrackKind.episode,
        duration: const Duration(minutes: 5),
      );

      var notifications = 0;
      downloads.addListener(() => notifications++);

      expect(downloads.isSupported, isTrue);
      expect(await downloads.download(episode), isTrue);
      expect(notifications, greaterThan(0));
      expect(downloads.isDownloaded(episode.id), isTrue);
      expect(downloads.isDownloading(episode.id), isFalse);
      expect(downloads.errorFor(episode.id), isNull);

      // Library record.
      final entry = library.downloads.single;
      expect(entry.track.id, episode.id);
      expect(entry.track.title, 'Episode One');
      expect(entry.sizeBytes, audio.length);

      // Downloaded file on disk, byte-identical, no .part file left.
      final localUri = await downloads.localUriFor(episode.id);
      expect(localUri, isNotNull);
      expect(localUri, entry.fileUri);
      final file = File.fromUri(Uri.parse(localUri!));
      expect(file.path, endsWith('downloads${Platform.pathSeparator}podcast_itunes_9_hash123.mp3'));
      expect(await file.exists(), isTrue);
      expect(await file.readAsBytes(), audio);
      expect(File('${file.path}.part').existsSync(), isFalse);

      // A fresh controller reading the same database (like an app restart)
      // still sees the download and can resolve the local URI.
      final restartedLibrary = LibraryController(db);
      await restartedLibrary.load();
      final restartedDownloads = DownloadController(library: restartedLibrary, store: store);
      expect(restartedDownloads.isDownloaded(episode.id), isTrue);
      expect(await restartedDownloads.localUriFor(episode.id), entry.fileUri);

      // Removing the download deletes the record and the file.
      await downloads.removeDownload(episode.id);
      expect(downloads.isDownloaded(episode.id), isFalse);
      expect(library.downloads, isEmpty);
      expect(await file.exists(), isFalse);
      expect(await downloads.localUriFor(episode.id), isNull);

      await server.close(force: true);
      await tempDir.delete(recursive: true);
    } finally {
      await server.close(force: true);
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    }
  });
}
