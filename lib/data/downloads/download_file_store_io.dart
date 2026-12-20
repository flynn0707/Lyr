import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'download_exception.dart';

/// Streams episode audio into app-private `downloads/` storage. Files are
/// written to a `.part` file first and only renamed into place once complete,
/// so a partial download is never treated as finished.
class DownloadFileStore {
  DownloadFileStore({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _directoryProvider;
  final http.Client _client = http.Client();

  bool get isSupported => true;

  Future<({String fileUri, int sizeBytes})> save({
    required String trackId,
    required Uri source,
    required void Function(double progress) onProgress,
  }) async {
    final documents = await _directoryProvider();
    final directory = Directory('${documents.path}${Platform.pathSeparator}downloads');
    await directory.create(recursive: true);
    final safeId = trackId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final finalFile = File('${directory.path}${Platform.pathSeparator}$safeId.${_extensionFor(source)}');
    final partFile = File('${finalFile.path}.part');
    if (await partFile.exists()) await partFile.delete();

    final sink = partFile.openWrite();
    var closed = false;
    var success = false;
    var received = 0;
    try {
      final response = await _client
          .send(http.Request('GET', source))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw DownloadException('The server returned ${response.statusCode}.');
      }
      final total = response.contentLength ?? 0;
      await for (final chunk in response.stream.timeout(const Duration(seconds: 45))) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
      }
      if (total > 0 && received < total) {
        throw const DownloadException('The download was interrupted. Check your connection and try again.');
      }
      await sink.flush();
      await sink.close();
      closed = true;
      success = true;
    } on DownloadException {
      rethrow;
    } catch (_) {
      throw const DownloadException('The download was interrupted. Check your connection and try again.');
    } finally {
      if (!closed) {
        try {
          await sink.close();
        } catch (_) {
          // Ignore: the original error is reported above.
        }
      }
      if (!success) {
        try {
          if (await partFile.exists()) await partFile.delete();
        } catch (_) {
          // A leftover .part file is harmless; it is replaced next time.
        }
      }
    }

    if (received == 0) {
      try {
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {
        // Ignore cleanup failures.
      }
      throw const DownloadException('The server sent an empty file.');
    }
    if (await finalFile.exists()) await finalFile.delete();
    await partFile.rename(finalFile.path);
    onProgress(1.0);
    return (fileUri: finalFile.uri.toString(), sizeBytes: received);
  }

  Future<void> delete(String fileUri) async {
    final uri = Uri.tryParse(fileUri);
    if (uri == null || uri.scheme != 'file') return;
    final file = File.fromUri(uri);
    if (await file.exists()) await file.delete();
  }

  Future<bool> exists(String fileUri) async {
    try {
      final uri = Uri.tryParse(fileUri);
      if (uri == null || uri.scheme != 'file') return false;
      return await File.fromUri(uri).exists();
    } catch (_) {
      return false;
    }
  }

  void dispose() => _client.close();

  static String _extensionFor(Uri source) {
    final segments = source.pathSegments;
    if (segments.isEmpty) return 'mp3';
    final last = segments.last;
    final dot = last.lastIndexOf('.');
    if (dot < 0 || dot == last.length - 1) return 'mp3';
    final extension = last.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{2,5}$').hasMatch(extension) ? extension : 'mp3';
  }
}
