import 'download_exception.dart';

/// Offline downloads write files into app storage, which the web build does
/// not have; on the web this store reports the feature as unsupported.
class DownloadFileStore {
  /// [directoryProvider] exists only so tests and platform implementations
  /// share the same constructor; the web store never writes files.
  DownloadFileStore({Future<Object?> Function()? directoryProvider});

  bool get isSupported => false;

  Future<({String fileUri, int sizeBytes})> save({
    required String trackId,
    required Uri source,
    required void Function(double progress) onProgress,
  }) async {
    throw const DownloadException('Offline downloads are available in the Android app.');
  }

  Future<void> delete(String fileUri) async {}

  Future<bool> exists(String fileUri) async => false;

  void dispose() {}
}
