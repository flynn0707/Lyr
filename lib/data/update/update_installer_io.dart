import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../models/update_info.dart';
import 'update_service.dart';

class InstallPermissionException implements Exception {
  const InstallPermissionException();
}

/// Downloads the APK update, verifies its SHA-256 and asks the native
/// `MainActivity` to hand it to Android's package installer.
class UpdateInstaller {
  static const MethodChannel _channel = MethodChannel('app.lyr/updater');

  final http.Client _client = http.Client();

  bool get isSupported => Platform.isAndroid;

  Future<List<String>> deviceAbis() async {
    if (!isSupported) return const [];
    try {
      final abis = await _channel.invokeListMethod<String>('getSupportedAbis');
      return abis ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// Streams [asset] to app-specific storage and returns the local path of a
  /// file whose SHA-256 matches the manifest (otherwise throws).
  Future<String> downloadApk(
    UpdateAsset asset, {
    required void Function(double progress) onProgress,
    String versionName = '',
  }) async {
    if (!isSupported) {
      throw const UpdateException('Updates are only available in the Android app.');
    }
    final baseDir = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
    final directory = Directory('${baseDir.path}${Platform.pathSeparator}updates');
    await directory.create(recursive: true);
    final label = versionName.isEmpty ? 'update' : versionName;
    final finalFile = File('${directory.path}${Platform.pathSeparator}lyr-$label-${asset.abi}.apk');
    final partFile = File('${finalFile.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final sink = partFile.openWrite();
    var closed = false;
    var received = 0;
    try {
      final response = await _client
          .send(http.Request('GET', Uri.parse(asset.url)))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw UpdateException('The download failed (${response.statusCode}).');
      }
      final total = asset.size > 0 ? asset.size : (response.contentLength ?? 0);
      await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
      }
      await sink.flush();
      await sink.close();
      closed = true;
    } on UpdateException {
      rethrow;
    } catch (_) {
      throw const UpdateException('The download was interrupted. Check your connection and try again.');
    } finally {
      if (!closed) {
        try {
          await sink.close();
        } catch (_) {
          // Ignore: the original error is reported below.
        }
      }
    }

    final digest = await sha256.bind(partFile.openRead()).first;
    if (digest.toString() != asset.sha256) {
      if (await partFile.exists()) await partFile.delete();
      throw const UpdateException('The downloaded update failed its checksum and was discarded.');
    }
    if (await finalFile.exists()) await finalFile.delete();
    await partFile.rename(finalFile.path);
    onProgress(1.0);
    return finalFile.path;
  }

  Future<void> installApk(String path) async {
    try {
      await _channel.invokeMethod<void>('installApk', {'path': path});
    } on PlatformException catch (error) {
      if (error.code == 'PERMISSION_REQUIRED') {
        throw const InstallPermissionException();
      }
      throw UpdateException(error.message ?? 'Android could not open the installer.');
    } on MissingPluginException {
      throw const UpdateException('Installing updates is only available in the Android app.');
    }
  }

  Future<void> openInstallPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } on PlatformException {
      // Ignore: the user can grant the permission from system settings.
    } on MissingPluginException {
      // Ignore.
    }
  }

  void dispose() => _client.close();
}
