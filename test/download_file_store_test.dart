import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/data/downloads/download_exception.dart';
import 'package:lyr/data/downloads/download_file_store.dart';

/// Integration tests for the real on-device download store, streaming from a
/// local HTTP server on the host machine.
void main() {
  late HttpServer server;
  late Directory tempDir;
  late DownloadFileStore store;

  final payload = List<int>.generate(96 * 1024, (i) => (i * 31 + 7) % 256);

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('lyr_download_test_');
    store = DownloadFileStore(directoryProvider: () async => tempDir);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      final response = request.response;
      if (path == '/episode.mp3') {
        response.headers.contentType = ContentType('audio', 'mpeg');
        response.contentLength = payload.length;
        // Send in chunks so progress is reported more than once.
        const chunk = 16 * 1024;
        for (var offset = 0; offset < payload.length; offset += chunk) {
          response.add(payload.sublist(offset, offset + chunk > payload.length ? payload.length : offset + chunk));
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await response.close();
      } else if (path == '/streamed-without-length.m4a') {
        // Chunked response with no Content-Length header.
        response.add(payload);
        await response.close();
      } else if (path == '/no-extension') {
        response.contentLength = payload.length;
        response.add(payload);
        await response.close();
      } else if (path == '/empty.mp3') {
        response.contentLength = 0;
        await response.close();
      } else if (path == '/interrupted.mp3') {
        // Promise more bytes than are sent, then abort the connection.
        final socket = await response.detachSocket(writeHeaders: false);
        socket.write(
          'HTTP/1.1 200 OK\r\n'
          'Content-Type: audio/mpeg\r\n'
          'Content-Length: ${payload.length * 2}\r\n'
          'Connection: close\r\n\r\n',
        );
        socket.add(payload.sublist(0, 4096));
        await socket.flush();
        socket.destroy();
      } else {
        response.statusCode = HttpStatus.notFound;
        response.write('not found');
        await response.close();
      }
    });
  });

  tearDown(() async {
    store.dispose();
    await server.close(force: true);
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Uri url(String path) => Uri.parse('http://${server.address.address}:${server.port}$path');

  test('streams an episode to disk with progress and no leftover .part file', () async {
    final progress = <double>[];
    final saved = await store.save(
      trackId: 'podcast:itunes:1:abc123',
      source: url('/episode.mp3'),
      onProgress: progress.add,
    );

    expect(saved.sizeBytes, payload.length);
    expect(saved.fileUri, startsWith('file://'));
    final file = File.fromUri(Uri.parse(saved.fileUri));
    expect(file.parent.path, endsWith('${Platform.pathSeparator}downloads'));
    expect(file.path, endsWith('podcast_itunes_1_abc123.mp3'));
    expect(await file.exists(), isTrue);
    expect(await file.length(), payload.length);
    expect(await file.readAsBytes(), payload);
    expect(File('${file.path}.part').existsSync(), isFalse);

    // Progress is monotonic, within 0..1 and reaches 1.0.
    expect(progress, isNotEmpty);
    for (var i = 0; i < progress.length; i++) {
      expect(progress[i], inInclusiveRange(0.0, 1.0));
      if (i > 0) expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
    expect(progress.last, 1.0);

    // The store and the download controller agree that the file exists.
    expect(await store.exists(saved.fileUri), isTrue);
    expect(await store.exists(saved.fileUri.replaceFirst('file:', 'bogus:')), isFalse);
    expect(await store.exists('not a uri'), isFalse);

    // Re-downloading the same track replaces the old file cleanly.
    final again = await store.save(trackId: 'podcast:itunes:1:abc123', source: url('/episode.mp3'), onProgress: (_) {});
    expect(again.fileUri, saved.fileUri);
    expect(await file.length(), payload.length);
  });

  test('handles chunked responses without Content-Length and picks the URL extension', () async {
    final saved = await store.save(
      trackId: 'podcast:show:ep2',
      source: url('/streamed-without-length.m4a'),
      onProgress: (_) {},
    );
    final file = File.fromUri(Uri.parse(saved.fileUri));
    expect(file.path, endsWith('.m4a'));
    expect(saved.sizeBytes, payload.length);
    expect(await file.readAsBytes(), payload);
  });

  test('uses mp3 as the extension when the URL has none', () async {
    final saved = await store.save(trackId: 'ep3', source: url('/no-extension?token=abc'), onProgress: (_) {});
    expect(saved.fileUri, endsWith('ep3.mp3'));
    final file = File.fromUri(Uri.parse(saved.fileUri));
    expect(await file.length(), payload.length);
  });

  test('throws and leaves nothing behind for HTTP errors', () async {
    await expectLater(
      store.save(trackId: 'ep404', source: url('/missing.mp3'), onProgress: (_) {}),
      throwsA(isA<DownloadException>().having((e) => e.message, 'message', contains('404'))),
    );
    final downloads = Directory('${tempDir.path}${Platform.pathSeparator}downloads');
    final leftovers = downloads.existsSync() ? downloads.listSync() : const <FileSystemEntity>[];
    expect(leftovers, isEmpty);
  });

  test('throws and cleans up for empty files', () async {
    await expectLater(
      store.save(trackId: 'ep-empty', source: url('/empty.mp3'), onProgress: (_) {}),
      throwsA(isA<DownloadException>().having((e) => e.message, 'message', contains('empty'))),
    );
    final downloads = Directory('${tempDir.path}${Platform.pathSeparator}downloads');
    final leftovers = downloads.existsSync() ? downloads.listSync() : const <FileSystemEntity>[];
    expect(leftovers, isEmpty);
  });

  test('detects a truncated download and removes the partial file', () async {
    await expectLater(
      store.save(trackId: 'ep-cut', source: url('/interrupted.mp3'), onProgress: (_) {}),
      throwsA(isA<DownloadException>()),
    );
    final downloads = Directory('${tempDir.path}${Platform.pathSeparator}downloads');
    final leftovers = downloads.existsSync() ? downloads.listSync() : const <FileSystemEntity>[];
    expect(leftovers, isEmpty);
  });

  test('delete removes the file and tolerates missing or non-file URIs', () async {
    final saved = await store.save(trackId: 'ep-del', source: url('/episode.mp3'), onProgress: (_) {});
    final file = File.fromUri(Uri.parse(saved.fileUri));
    expect(await file.exists(), isTrue);

    await store.delete(saved.fileUri);
    expect(await file.exists(), isFalse);
    expect(await store.exists(saved.fileUri), isFalse);

    // Deleting again, or deleting a non-file / malformed URI, does not throw.
    await store.delete(saved.fileUri);
    await store.delete('');
    await store.delete('https://example.com/a.mp3');
    await store.delete('not a uri');
  });
}
